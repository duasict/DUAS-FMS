import '../../../core/sync/cloud_api.dart';
import '../data/maintenance_repository.dart';

/// Uploads the fleet first, then the logs that refer to it.
class MaintenanceSync {
  MaintenanceSync(this._repo, this._cloud);

  final MaintenanceRepository _repo;
  final CloudApi _cloud;

  Future<bool> run(SyncAccount account) async {
    final fleet = [
      await uploadEach(await _repo.unsyncedAircraft(),
          (row) => _uploadAircraft(row, account)),
      await uploadEach(await _repo.unsyncedEquipment(),
          (row) => _uploadEquipment(row, account)),
    ];
    final aircraft = {
      for (final row in await _repo.aircraftRows()) row['id']: row,
    };
    final equipment = {
      for (final row in await _repo.getEquipment()) row['id']: row,
    };

    final logs = [
      await uploadEach(await _repo.unsyncedLogs('maintenance_logs'),
          (row) async {
        final photos = await uploadPhotoList(
            _cloud, row['photo_paths'], account.photoFolder('maintenance'));
        await _cloud.insert('maintenance_logs', {
          ...cloudLogRow(row, account,
              {'aircraft_id': _aircraftLink(aircraft[row['aircraft_id']])}),
          'parts_replaced': asCloudList(row['parts_replaced']),
          'photo_paths': photos,
        });
        await _repo.markLogSynced('maintenance_logs', row['id'] as int);
      }),
      await uploadEach(await _repo.unsyncedLogs('battery_logs'), (row) async {
        await _cloud.insert(
            'battery_logs',
            cloudLogRow(row, account, {
              'aircraft_id': _aircraftLink(aircraft[row['aircraft_id']]),
              'equipment_id': _cloudId(equipment[row['equipment_id']]),
            }));
        await _repo.markLogSynced('battery_logs', row['id'] as int);
      }),
    ];
    return [...fleet, ...logs].every((ok) => ok);
  }

  Future<void> _uploadAircraft(
      Map<String, dynamic> row, SyncAccount account) async {
    final values = _fleetRow(row, account)..remove('photo_path');
    final match = {
      'serial_number': row['serial_number'] as String,
      'organization_id': account.organizationId,
    };
    // The cloud's unique index on serial numbers is partial, which rules out
    // an upsert.
    var id = await _cloud.findId('aircraft', match);
    if (id == null) {
      id = await _cloud.insert('aircraft', values);
    } else {
      await _cloud.update('aircraft', id, values);
    }
    await _repo.saveCloudIds('aircraft', {row['id'] as int: id});
  }

  Future<void> _uploadEquipment(
      Map<String, dynamic> row, SyncAccount account) async {
    final id = await _cloud.upsert('equipment', _fleetRow(row, account),
        onConflict: 'equipment_code,organization_id');
    await _repo.saveCloudIds('equipment', {row['id'] as int: id});
  }

  static Map<String, dynamic> _fleetRow(
          Map<String, dynamic> row, SyncAccount account) =>
      {
        for (final MapEntry(:key, :value) in row.entries)
          if (!const {'id', 'is_synced', 'supabase_id'}.contains(key) &&
              // Let the cloud fill in a missing date.
              !(key == 'created_at' && (value as String? ?? '').isEmpty))
            key: value,
        'organization_id': account.organizationId,
      };

  /// Aircraft without a serial number are never uploaded, so a log for one
  /// goes without a link. Otherwise the log waits for its aircraft.
  static String? _aircraftLink(Map<String, dynamic>? aircraft) {
    final id = _cloudId(aircraft);
    if (id == null && (aircraft?['serial_number'] as String? ?? '') != '') {
      throw const UploadPostponed('the aircraft is not in the cloud yet');
    }
    return id;
  }

  static String? _cloudId(Map<String, dynamic>? row) {
    final id = row?['supabase_id'] as String? ?? '';
    return id.isEmpty ? null : id;
  }
}
