import 'dart:convert';

import '../../../core/sync/cloud_api.dart';
import '../../../core/sync/mission_payload.dart';
import '../../../models/flight_log.dart';
import '../../../models/mission.dart';
import '../data/flight_repository.dart';

class FlightSync {
  FlightSync(this._repo, this._cloud);

  final FlightRepository _repo;
  final CloudApi _cloud;

  Future<bool> run(SyncAccount account) async {
    final missions = await uploadEach(await _repo.missions.unsyncedIds(),
        (id) => _uploadMission(id, account));
    final incidents = await uploadEach(await _repo.unsyncedIncidents(),
        (row) => _uploadIncident(row, account));
    return missions && incidents;
  }

  /// Finds the mission in the cloud, or adds it from Flight's copy when
  /// Flight Planning has not been able to upload it.
  Future<String> _missionCloudId(Mission mission, SyncAccount account) async {
    final existing = await _cloud.findId('missions', {
      'mission_ref': mission.missionId,
      'organization_id': account.organizationId,
    });
    if (existing != null) return existing;
    final id = await _cloud.insert('missions', {
      ...planPayload(mission, account,
          aircraftCloudId(await _repo.aircraftCopy.all(), mission.aircraftId)),
      ...progressPayload(mission),
    });
    await _cloud.replaceForMission(
        'mission_crew', id, crewPayload(mission.crew, id, account));
    return id;
  }

  Future<void> _uploadMission(int id, SyncAccount account) async {
    await _repo.missions.beginUpload(id);
    final mission = (await _repo.getMission(id))!;
    final cloudId = await _missionCloudId(mission, account);
    final shared = {
      'mission_id': cloudId,
      'organization_id': account.organizationId,
    };
    await _cloud.update('missions', cloudId, progressPayload(mission));

    Future<void> replace(String table, List<Map<String, dynamic>> rows) async {
      // Empty lists are not sent: after starting fresh, this device may know
      // less than the cloud does.
      if (rows.isEmpty) return;
      await _cloud.replaceForMission(
          table, cloudId, [for (final row in rows) {...shared, ...row}]);
    }

    await replace('checklist_items', [
      for (final i in await _repo.getAllChecklistItems(id))
        {
          'checklist_type': i.checklistType,
          'item_type': 'standard',
          'section': i.section,
          'item_index': i.itemIndex,
          'item_text': i.itemText,
          'status': i.status,
          'remark': i.remark,
        },
    ]);
    await replace('mission_flights', [
      for (final f in await _repo.getMissionFlights(id))
        {
          'flight_num': f.flightNum,
          'takeoff_time': f.takeoffTime,
          'landing_time': f.landingTime,
          'takeoff_lat': f.takeoffLat,
          'takeoff_lon': f.takeoffLon,
          'landing_lat': f.landingLat,
          'landing_lon': f.landingLon,
        },
    ]);
    await replace('mission_equipment', [
      for (final row
          in await _repo.equipmentWithCloudIds('mission_equipment', id))
        {
          'equipment_id': _nullIfEmpty(row['equipment_cloud_id']),
          'purpose': row['purpose'] ?? '',
          'notes': row['notes'] ?? '',
        },
    ]);
    await replace('fit_to_fly_batteries', [
      for (final row
          in await _repo.equipmentWithCloudIds('fit_to_fly_batteries', id))
        {
          'slot_index': row['slot_index'],
          'equipment_id': _nullIfEmpty(row['equipment_cloud_id']),
          'battery_label': row['battery_label'] ?? '',
        },
    ]);

    final fitToFly = await _repo.getFitToFlyRecord(id);
    if (fitToFly != null) {
      await _cloud.upsert('fit_to_fly_records', onConflict: 'mission_id', {
        ...shared,
        'record_date': fitToFly['record_date'],
        'record_time': fitToFly['record_time'],
        for (final column in const [
          'location', 'mission_type', 'rpa_model', 'serial_number', 'pic',
        ])
          column: fitToFly[column] ?? '',
      });
    }
    final log = await _repo.getFlightLog(id);
    if (log != null) {
      await _cloud.upsert('flight_logs', onConflict: 'mission_id',
          {...shared, ...await _flightLogPayload(log, account)});
    }
    await _repo.missions.finishUpload(id);
  }

  Future<Map<String, dynamic>> _flightLogPayload(
          FlightLog log, SyncAccount account) async => {
        'date_time': log.dateTime,
        'location': log.location,
        if (log.latitude != null) 'latitude': log.latitude,
        if (log.longitude != null) 'longitude': log.longitude,
        if (log.altitudeAgl != null) 'altitude_agl': log.altitudeAgl,
        if (log.highestPoint != null) 'highest_point': log.highestPoint,
        'landing_zone': log.landingZone,
        'platform_type': log.platformType,
        'model': log.model,
        if (log.mtow != null) 'mtow': log.mtow,
        'payload': log.payload,
        'mission_type': log.missionType,
        'rpic': log.rpic,
        'vo': log.vo,
        'tech': log.tech,
        'flights': jsonEncode([for (final f in log.flights) f.toMap()]),
        if (log.weatherWind != null) 'weather_wind': log.weatherWind,
        if (log.weatherVisibility != null)
          'weather_visibility': log.weatherVisibility,
        'weather_cloud': log.weatherCloud,
        'notams': log.notams,
        'anomalies': log.anomalies,
        if (log.dataCapturedGeotiff != null)
          'data_geotiff': log.dataCapturedGeotiff,
        if (log.dataCapturedPhotos != null)
          'data_photos': log.dataCapturedPhotos,
        if (log.dataCapturedVideo != null) 'data_video': log.dataCapturedVideo,
        'data_lidar': log.dataCapturedLidar,
        'photo_paths': jsonEncode(await uploadPhotos(
            _cloud, log.photoPaths, account.photoFolder('flight-logs'))),
        'next_maintenance': log.nextMaintenance,
      };

  Future<void> _uploadIncident(
      Map<String, dynamic> row, SyncAccount account) async {
    final missionId = row['mission_id'] as int?;
    final mission =
        missionId == null ? null : await _repo.getMission(missionId);
    final photos = await uploadPhotoList(
        _cloud, row['photo_paths'], account.photoFolder('incidents'));
    await _cloud.insert('incident_reports', {
      ...cloudLogRow(row, account, {
        if (mission != null)
          'mission_id': await _missionCloudId(mission, account),
        'aircraft_id': aircraftCloudId(
            await _repo.aircraftCopy.all(), row['aircraft_id'] as int?),
      }),
      'incident_type': asCloudList(row['incident_type']),
      'reported_to_caap': row['reported_to_caap'] == 1,
      'photo_paths': photos,
    });
    await _repo.markIncidentSynced(row['id'] as int);
  }

  static String? _nullIfEmpty(Object? id) =>
      (id as String? ?? '').isEmpty ? null : id as String;
}
