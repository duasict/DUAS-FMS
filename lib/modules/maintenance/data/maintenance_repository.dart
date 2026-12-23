import '../../../core/data/core_repository.dart';
import '../../../core/database/database_opener.dart';
import '../../../core/database/fleet_tables.dart';
import '../../../core/database/module_database.dart';
import '../../../core/legacy/legacy_database.dart';
import '../../../core/module_id.dart';
import '../../../models/aircraft.dart';

/// Aircraft, the equipment locker, and their battery and maintenance logs.
class MaintenanceRepository {
  static late MaintenanceRepository instance;

  MaintenanceRepository({
    required CoreRepository core,
    required DatabaseOpener opener,
    required LegacyDatabase legacy,
  })  : _core = core,
        db = ModuleDatabase(
          id: ModuleId.maintenance,
          fileName: 'fms_maintenance.db',
          schema: _schema,
          legacyTables: const {
            'aircraft': 'aircraft',
            'equipment': 'equipment',
            'battery_logs': 'battery_logs',
            'maintenance_logs': 'maintenance_logs',
          },
          opener: opener,
          legacy: legacy,
        );

  final CoreRepository _core;
  final ModuleDatabase db;

  /// Runs after aircraft or equipment change, so the copies can be refreshed.
  Future<void> Function()? onFleetChanged;

  Future<void> _changed() async => onFleetChanged?.call();

  // ── Aircraft ──────────────────────────────────────────────────────────────

  Future<List<Aircraft>> getAircraft() async =>
      (await aircraftRows()).map(Aircraft.fromMap).toList();

  Future<List<Map<String, dynamic>>> aircraftRows() async =>
      (await db.database).query('aircraft');

  Future<int> insertAircraft(Aircraft a) async {
    final map = a.toMap();
    if ((map['organization_id'] as String).isEmpty) {
      map['organization_id'] =
          (await _core.getUserProfile())?.organizationId ?? '';
    }
    if ((map['created_at'] as String).isEmpty) {
      map['created_at'] = DateTime.now().toIso8601String();
    }
    map['is_synced'] = 0;
    final id = await (await db.database).insert('aircraft', map);
    await _changed();
    return id;
  }

  Future<void> updateAircraft(Aircraft a) async {
    await (await db.database).update('aircraft', a.toMap()..['is_synced'] = 0,
        where: 'id = ?', whereArgs: [a.id]);
    await _changed();
  }

  Future<void> deleteAircraft(int id) async {
    await (await db.database)
        .delete('aircraft', where: 'id = ?', whereArgs: [id]);
    await _changed();
  }

  /// Aircraft without a serial number cannot be matched in the cloud.
  Future<List<Map<String, dynamic>>> unsyncedAircraft() async =>
      (await db.database)
          .query('aircraft', where: "is_synced = 0 AND serial_number != ''");

  // ── Equipment locker ──────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getEquipment() async =>
      (await db.database).query('equipment', orderBy: 'type ASC, name ASC');

  Future<List<Map<String, dynamic>>> getEquipmentByType(String type) async =>
      (await db.database).query('equipment',
          where: 'type = ?', whereArgs: [type], orderBy: 'name ASC');

  Future<int> insertEquipment(Map<String, dynamic> data) async {
    final id = await (await db.database).insert('equipment', data);
    await _changed();
    return id;
  }

  Future<void> updateEquipment(Map<String, dynamic> data) async {
    await (await db.database)
        .update('equipment', data, where: 'id = ?', whereArgs: [data['id']]);
    await _changed();
  }

  Future<void> deleteEquipment(int id) async {
    await (await db.database)
        .delete('equipment', where: 'id = ?', whereArgs: [id]);
    await _changed();
  }

  Future<List<Map<String, dynamic>>> unsyncedEquipment() async =>
      (await db.database).query('equipment', where: 'is_synced = 0');

  /// The next free code for [type], such as `BAT-004`.
  Future<String> generateEquipmentCode(String type) async {
    final prefix = switch (type) {
      'battery' => 'BAT',
      'charger' => 'CHG',
      'ground_support' => 'GND',
      'ppe' => 'PPE',
      'tool' => 'TLS',
      _ => 'EQP',
    };
    final rows = await (await db.database).rawQuery(
        'SELECT MAX(CAST(SUBSTR(equipment_code, ?) AS INTEGER)) AS mx '
        'FROM equipment WHERE type = ?',
        [prefix.length + 2, type]);
    final next = ((rows.first['mx'] as int?) ?? 0) + 1;
    return '$prefix-${next.toString().padLeft(3, '0')}';
  }

  // ── Battery logs ──────────────────────────────────────────────────────────

  Future<int> insertBatteryLog(Map<String, dynamic> data) async =>
      (await db.database).insert('battery_logs', data);

  Future<List<Map<String, dynamic>>> getBatteryLogs() async =>
      (await db.database).query('battery_logs', orderBy: 'log_date DESC');

  Future<int> getBatteryLogCycleCount(String batteryId) async {
    final rows = await (await db.database).rawQuery(
        'SELECT COUNT(*) AS cnt FROM battery_logs WHERE battery_id = ?',
        [batteryId]);
    return rows.first['cnt'] as int;
  }

  Future<Map<String, dynamic>?> getLatestBatteryLog(int aircraftId) async {
    final rows = await (await db.database).query('battery_logs',
        where: 'aircraft_id = ?',
        whereArgs: [aircraftId],
        orderBy: 'log_date DESC',
        limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  // ── Maintenance logs ──────────────────────────────────────────────────────

  Future<int> insertMaintenanceLog(Map<String, dynamic> data) async =>
      (await db.database).insert('maintenance_logs', data);

  Future<List<Map<String, dynamic>>> getMaintenanceLogs() async =>
      (await db.database)
          .query('maintenance_logs', orderBy: 'maintenance_date DESC');

  // ── Cloud sync ────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> unsyncedLogs(String table) async =>
      (await db.database).query(table, where: 'is_synced = 0');

  Future<void> markLogSynced(String table, int id) async =>
      (await db.database).update(table, {'is_synced': 1},
          where: 'id = ?', whereArgs: [id]);

  /// Gives up on uploading logs. They stay on this device.
  Future<void> skipUnsyncedLogs() async {
    for (final table in ['maintenance_logs', 'battery_logs']) {
      await (await db.database)
          .update(table, {'is_synced': 1}, where: 'is_synced = 0');
    }
  }

  /// Records the cloud ids of [table] rows, keyed by local id.
  Future<void> saveCloudIds(String table, Map<int, String> cloudIds) async {
    final batch = (await db.database).batch();
    for (final MapEntry(key: id, value: cloudId) in cloudIds.entries) {
      batch.update(table, {'supabase_id': cloudId, 'is_synced': 1},
          where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
    await _changed();
  }

  Future<int> unsyncedCount() async {
    var total = 0;
    for (final table in _tables) {
      final rows = await (await db.database)
          .rawQuery('SELECT COUNT(*) AS c FROM $table WHERE is_synced = 0');
      total += rows.first['c'] as int;
    }
    return total;
  }

  Iterable<String> get _tables => db.legacyTables.keys;

  // ── Recovery ──────────────────────────────────────────────────────────────

  /// Refills an empty database from the copies the other modules hold.
  Future<void> restoreFleet({
    required List<Map<String, dynamic>> aircraft,
    required List<Map<String, dynamic>> equipment,
  }) async {
    await (await db.database).transaction((txn) async {
      for (final row in aircraft) {
        await txn.insert('aircraft', row);
      }
      for (final row in equipment) {
        await txn.insert('equipment', row);
      }
    });
    await db.markRestored();
  }

  static final _schema = [
    FleetTables.aircraft('aircraft'),
    FleetTables.equipment('equipment'),
    '''
    CREATE TABLE maintenance_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    aircraft_id INTEGER,
    mission_id INTEGER,
    technician_id INTEGER,
    maintenance_date TEXT NOT NULL,
    maintenance_type TEXT NOT NULL DEFAULT 'scheduled',
    description TEXT NOT NULL DEFAULT '',
    parts_replaced TEXT NOT NULL DEFAULT '',
    flight_hours REAL,
    cycle_count INTEGER,
    next_maintenance_date TEXT,
    next_maintenance_hours REAL,
    airworthiness_status TEXT NOT NULL DEFAULT 'serviceable',
    signed_by TEXT NOT NULL DEFAULT '',
    remarks TEXT NOT NULL DEFAULT '',
    organization_id TEXT NOT NULL DEFAULT '',
    photo_paths TEXT DEFAULT '',
    created_at TEXT NOT NULL,
    is_synced INTEGER DEFAULT 0
    )
    ''',
    '''
    CREATE TABLE battery_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    aircraft_id INTEGER,
    mission_id INTEGER,
    equipment_id INTEGER,
    battery_id TEXT NOT NULL,
    battery_type TEXT DEFAULT '',
    log_date TEXT NOT NULL,
    charge_cycles INTEGER,
    cell_voltages TEXT DEFAULT '',
    voltage_before REAL,
    voltage_after REAL,
    charge_time_min INTEGER,
    status TEXT NOT NULL DEFAULT 'good',
    remarks TEXT NOT NULL DEFAULT '',
    organization_id TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    is_synced INTEGER DEFAULT 0
    )
    ''',
  ];
}
