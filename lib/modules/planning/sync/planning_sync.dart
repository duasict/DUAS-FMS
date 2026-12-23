import '../../../core/sync/cloud_api.dart';
import '../../../core/sync/mission_payload.dart';
import '../data/planning_repository.dart';

class PlanningSync {
  PlanningSync(this._repo, this._cloud);

  final PlanningRepository _repo;
  final CloudApi _cloud;

  Future<bool> run(SyncAccount account) async {
    final missions = await uploadEach(await _repo.missions.unsyncedIds(),
        (id) => _uploadMission(id, account));
    final documents = await uploadEach(await _repo.unsyncedDocuments(),
        (row) => _uploadDocument(row, account));
    return missions && documents;
  }

  Future<void> _uploadMission(int id, SyncAccount account) async {
    await _repo.missions.beginUpload(id);
    final mission = (await _repo.getMission(id))!;
    final organization = {'organization_id': account.organizationId};
    final cloudId = await _cloud.upsert(
      'missions',
      planPayload(mission, account,
          aircraftCloudId(await _repo.aircraftCopy.all(), mission.aircraftId)),
      onConflict: 'mission_ref,organization_id',
    );

    // Empty lists are not sent: after starting fresh, this device may know
    // less than the cloud does.
    if (mission.crew.isNotEmpty) {
      await _cloud.replaceForMission('mission_crew', cloudId,
          crewPayload(mission.crew, cloudId, account));
    }
    final hira = await _repo.getHiraRows(id);
    if (hira.isNotEmpty) {
      await _cloud.replaceForMission('hira_rows', cloudId, [
        for (final r in hira)
          {
            'mission_id': cloudId,
            'hazard': r.hazard,
            'likelihood': r.likelihood,
            'impact': r.impact,
            'mitigation': r.mitigation,
            'residual_risk': r.residualRisk,
            ...organization,
          },
      ]);
    }
    final plan = await _repo.getFlightPlan(id);
    if (plan != null) {
      final area = plan.coverageAreaGeoJson ?? '';
      await _cloud.upsert('flight_plans', onConflict: 'mission_id', {
        'mission_id': cloudId,
        'area_of_operation': plan.areaOfOperation,
        if (plan.windSpeed != null) 'wind_speed': plan.windSpeed,
        if (plan.visibility != null) 'visibility': plan.visibility,
        if (plan.weatherForecast.isNotEmpty)
          'weather_forecast': plan.weatherForecast,
        'airspace_class': plan.airspaceClass,
        'notams': plan.notams,
        if (plan.airspaceRestrictions.isNotEmpty)
          'airspace_restrictions': plan.airspaceRestrictions,
        if (plan.missionObjectives.isNotEmpty)
          'mission_objectives': plan.missionObjectives,
        'contingency_plan': plan.contingencyPlan,
        if (area.isNotEmpty) 'coverage_area_geojson': area,
        ...organization,
      });
    }
    await _repo.missions.finishUpload(id);
  }

  Future<void> _uploadDocument(
      Map<String, dynamic> row, SyncAccount account) async {
    final path = row['file_path'] as String? ?? '';
    final mission = await _repo.getMission(row['mission_id'] as int);
    if (path.isEmpty || mission == null) return;
    final stored = await _cloud.uploadMissionDocument(
        account.organizationId, mission.missionId, path);
    if (stored == null) {
      throw const UploadPostponed('a document did not upload');
    }
    await _repo.updateMissionDocumentUrl(row['id'] as int, stored);
  }
}
