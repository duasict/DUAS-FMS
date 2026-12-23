import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../core/data/fleet_copy.dart';
import '../../../core/data/mission_table.dart';
import '../../../core/database/database_opener.dart';
import '../../../core/database/fleet_tables.dart';
import '../../../core/database/module_database.dart';
import '../../../core/legacy/legacy_database.dart';
import '../../../core/module_id.dart';
import '../../../models/aircraft.dart';
import '../../../models/checklist_item.dart';
import '../../../models/flight_log.dart';
import '../../../models/mission.dart';
import '../../../models/mission_flight.dart';

/// Everything recorded on the day: checklists, Fit-to-Fly, flight legs, the
/// flight log and incidents.
///
/// Missions, crew, aircraft and equipment are copies, so a crew can fly and
/// log with the other modules down.
class FlightRepository {
  static late FlightRepository instance;

  FlightRepository({
    required DatabaseOpener opener,
    required LegacyDatabase legacy,
  }) : db = ModuleDatabase(
          id: ModuleId.flight,
          fileName: 'fms_flight.db',
          schema: _schema,
          legacyTables: const {
            ...MissionTable.legacyTables,
            FleetTables.aircraftCopy: 'aircraft',
            FleetTables.equipmentCopy: 'equipment',
            'checklist_items': 'checklist_items',
            'checklist_timestamps': 'checklist_timestamps',
            'mission_equipment': 'mission_equipment',
            'fit_to_fly_records': 'fit_to_fly_records',
            'fit_to_fly_batteries': 'fit_to_fly_batteries',
            'mission_flights': 'mission_flights',
            'flight_logs': 'flight_logs',
            'incident_reports': 'incident_reports',
          },
          opener: opener,
          legacy: legacy,
        ) {
    missions = MissionTable(db, owned: MissionTable.progressColumns);
    aircraftCopy = FleetCopy(db, FleetTables.aircraftCopy);
    equipmentCopy = FleetCopy(db, FleetTables.equipmentCopy);
  }

  final ModuleDatabase db;
  late final MissionTable missions;
  late final FleetCopy aircraftCopy;
  late final FleetCopy equipmentCopy;

  /// Runs after progress changes, so that Planning's copy can be refreshed.
  Future<void> Function(int missionId)? onMissionChanged;

  // ── Missions ──────────────────────────────────────────────────────────────

  Future<Mission?> getMission(int id) => missions.getMission(id);

  /// Saves the flight side of [mission] (step flags, times) and its status.
  Future<void> saveProgress(Mission mission) async {
    await missions.saveOwned(mission);
    await onMissionChanged?.call(mission.id!);
  }

  // ── Aircraft and equipment copies ─────────────────────────────────────────

  Future<Aircraft?> getAircraft(int id) async {
    final rows = await (await db.database).query(FleetTables.aircraftCopy,
        where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Aircraft.fromMap(rows.first);
  }

  Future<List<Map<String, dynamic>>> getEquipment() =>
      equipmentCopy.all(orderBy: 'type ASC, name ASC');

  Future<List<Map<String, dynamic>>> getEquipmentByType(String type) async =>
      (await db.database).query(FleetTables.equipmentCopy,
          where: 'type = ?', whereArgs: [type], orderBy: 'name ASC');

  // ── Checklists ────────────────────────────────────────────────────────────

  Future<List<ChecklistItem>> getChecklistItems(
      int missionId, String type) async {
    final rows = await (await db.database).query('checklist_items',
        where: 'mission_id = ? AND checklist_type = ?',
        whereArgs: [missionId, type],
        orderBy: 'item_index ASC');
    return rows.map(ChecklistItem.fromMap).toList();
  }

  Future<List<ChecklistItem>> getAllChecklistItems(int missionId) async {
    final rows = await (await db.database).query('checklist_items',
        where: 'mission_id = ?',
        whereArgs: [missionId],
        orderBy: 'checklist_type ASC, item_index ASC');
    return rows.map(ChecklistItem.fromMap).toList();
  }

  Future<void> saveChecklistItems(List<ChecklistItem> items) async {
    if (items.isEmpty) return;
    final batch = (await db.database).batch();
    for (final item in items) {
      if (item.id != null) {
        batch.update('checklist_items', item.toMap(),
            where: 'id = ?', whereArgs: [item.id]);
      } else {
        batch.insert('checklist_items', item.toMap());
      }
    }
    await batch.commit(noResult: true);
    await missions.touch(items.first.missionId);
  }

  /// Checklist type to number of unanswered items. Empty when all are done.
  Future<Map<String, int>> getUncheckedChecklistGaps(int missionId) async {
    final rows = await (await db.database).rawQuery('''
      SELECT checklist_type, COUNT(*) AS cnt
      FROM checklist_items
      WHERE mission_id = ? AND status = 0
      GROUP BY checklist_type
    ''', [missionId]);
    return {
      for (final r in rows) r['checklist_type'] as String: r['cnt'] as int,
    };
  }

  Future<void> saveChecklistTimestamp(int missionId, String type,
          {String timeStarted = '', String timeCompleted = ''}) async =>
      (await db.database).insert(
        'checklist_timestamps',
        {
          'mission_id': missionId,
          'checklist_type': type,
          'time_started': timeStarted,
          'time_completed': timeCompleted,
          'created_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<Map<String, dynamic>?> getChecklistTimestamp(
      int missionId, String type) async {
    final rows = await (await db.database).query('checklist_timestamps',
        where: 'mission_id = ? AND checklist_type = ?',
        whereArgs: [missionId, type],
        limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  // ── Mission equipment ─────────────────────────────────────────────────────

  Future<void> saveMissionEquipment(
          int missionId, List<Map<String, dynamic>> items) =>
      _replaceForMission('mission_equipment', missionId, items);

  Future<List<Map<String, dynamic>>> getMissionEquipment(
          int missionId) async =>
      (await db.database).rawQuery('''
        SELECT me.*, e.equipment_code, e.name, e.type, e.serial_number,
               e.model, e.battery_type, e.capacity_mah, e.condition
        FROM mission_equipment me
        JOIN ${FleetTables.equipmentCopy} e ON me.equipment_id = e.id
        WHERE me.mission_id = ?
        ORDER BY e.type ASC, e.name ASC
      ''', [missionId]);

  /// Rows for upload, each with the cloud id of its equipment when known.
  Future<List<Map<String, dynamic>>> equipmentWithCloudIds(
          String table, int missionId) async =>
      (await db.database).rawQuery('''
        SELECT t.*, e.supabase_id AS equipment_cloud_id
        FROM $table t
        LEFT JOIN ${FleetTables.equipmentCopy} e ON t.equipment_id = e.id
        WHERE t.mission_id = ?
        ORDER BY t.id ASC
      ''', [missionId]);

  // ── Fit-to-Fly ────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> getFitToFlyRecord(int missionId) async {
    final rows = await (await db.database).query('fit_to_fly_records',
        where: 'mission_id = ?', whereArgs: [missionId]);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> saveFitToFlyRecord(Map<String, dynamic> data) async {
    await (await db.database).insert('fit_to_fly_records', data,
        conflictAlgorithm: ConflictAlgorithm.replace);
    await missions.touch(data['mission_id'] as int);
  }

  Future<void> saveFitToFlyBatteries(
          int missionId, List<Map<String, dynamic>> slots) =>
      _replaceForMission('fit_to_fly_batteries', missionId, slots);

  Future<List<Map<String, dynamic>>> getFitToFlyBatteries(
          int missionId) async =>
      (await db.database).query('fit_to_fly_batteries',
          where: 'mission_id = ?',
          whereArgs: [missionId],
          orderBy: 'slot_index ASC');

  Future<void> _replaceForMission(
      String table, int missionId, List<Map<String, dynamic>> rows) async {
    final now = DateTime.now().toIso8601String();
    await (await db.database).transaction((txn) async {
      await txn.delete(table, where: 'mission_id = ?', whereArgs: [missionId]);
      for (final row in rows) {
        await txn.insert(
            table, {'created_at': now, 'mission_id': missionId, ...row});
      }
    });
    await missions.touch(missionId);
  }

  // ── Flight legs ───────────────────────────────────────────────────────────

  Future<int> insertMissionFlight(MissionFlight f) async {
    final id = await (await db.database).insert('mission_flights', f.toMap());
    await missions.touch(f.missionId);
    return id;
  }

  Future<void> updateMissionFlight(MissionFlight f) async {
    await (await db.database).update('mission_flights', f.toMap(),
        where: 'id = ?', whereArgs: [f.id]);
    await missions.touch(f.missionId);
  }

  Future<List<MissionFlight>> getMissionFlights(int missionId) async {
    final rows = await (await db.database).query('mission_flights',
        where: 'mission_id = ?',
        whereArgs: [missionId],
        orderBy: 'flight_num ASC');
    return rows.map(MissionFlight.fromMap).toList();
  }

  Future<MissionFlight?> getMissionFlightByNum(
      int missionId, int flightNum) async {
    final rows = await (await db.database).query('mission_flights',
        where: 'mission_id = ? AND flight_num = ?',
        whereArgs: [missionId, flightNum]);
    return rows.isEmpty ? null : MissionFlight.fromMap(rows.first);
  }

  Future<int> getMissionFlightCount(int missionId) async =>
      (await getMissionFlights(missionId)).length;

  // ── Flight log ────────────────────────────────────────────────────────────

  Future<FlightLog?> getFlightLog(int missionId) async {
    final rows = await (await db.database).query('flight_logs',
        where: 'mission_id = ?', whereArgs: [missionId]);
    return rows.isEmpty ? null : FlightLog.fromMap(rows.first);
  }

  Future<int> insertFlightLog(FlightLog log) async {
    final id = await (await db.database).insert('flight_logs', log.toMap());
    await missions.touch(log.missionId);
    return id;
  }

  // ── Incidents ─────────────────────────────────────────────────────────────

  Future<int> insertIncidentReport(Map<String, dynamic> data) async =>
      (await db.database).insert('incident_reports', data);

  Future<List<Map<String, dynamic>>> getIncidentReports() async =>
      (await db.database)
          .query('incident_reports', orderBy: 'incident_date DESC');

  Future<List<Map<String, dynamic>>> getMissionIncidents(
          int missionId) async =>
      (await db.database).query('incident_reports',
          where: 'mission_id = ?',
          whereArgs: [missionId],
          orderBy: 'incident_date DESC');

  // ── Cloud sync ────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> unsyncedIncidents() async =>
      (await db.database).query('incident_reports', where: 'is_synced = 0');

  Future<void> markIncidentSynced(int id) async =>
      (await db.database).update('incident_reports', {'is_synced': 1},
          where: 'id = ?', whereArgs: [id]);

  Future<void> markMissionSynced(int missionId) async {
    await missions.markSynced(missionId);
    await (await db.database).update('flight_logs', {'is_synced': 1},
        where: 'mission_id = ?', whereArgs: [missionId]);
  }

  static final _schema = [
    ...MissionTable.schema,
    FleetTables.aircraft(FleetTables.aircraftCopy),
    FleetTables.equipment(FleetTables.equipmentCopy),
    '''
    CREATE TABLE checklist_items (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id INTEGER NOT NULL,
    checklist_type TEXT NOT NULL,
    item_type TEXT NOT NULL DEFAULT 'standard',
    section TEXT NOT NULL,
    item_index INTEGER NOT NULL,
    item_text TEXT NOT NULL,
    status INTEGER DEFAULT 0,
    remark TEXT DEFAULT ''
    )
    ''',
    '''
    CREATE TABLE checklist_timestamps (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id INTEGER NOT NULL,
    checklist_type TEXT NOT NULL,
    time_started TEXT NOT NULL DEFAULT '',
    time_completed TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    UNIQUE(mission_id, checklist_type)
    )
    ''',
    '''
    CREATE TABLE mission_equipment (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id INTEGER NOT NULL,
    equipment_id INTEGER NOT NULL,
    purpose TEXT NOT NULL DEFAULT '',
    notes TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE fit_to_fly_records (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id INTEGER NOT NULL UNIQUE,
    record_date TEXT,
    record_time TEXT,
    location TEXT,
    mission_type TEXT,
    rpa_model TEXT,
    serial_number TEXT,
    payload TEXT,
    pic TEXT
    )
    ''',
    '''
    CREATE TABLE fit_to_fly_batteries (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id INTEGER NOT NULL,
    slot_index INTEGER NOT NULL,
    equipment_id INTEGER,
    battery_label TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    UNIQUE(mission_id, slot_index)
    )
    ''',
    '''
    CREATE TABLE mission_flights (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id INTEGER NOT NULL,
    flight_num INTEGER NOT NULL,
    takeoff_time TEXT NOT NULL DEFAULT '',
    landing_time TEXT NOT NULL DEFAULT '',
    takeoff_lat REAL,
    takeoff_lon REAL,
    landing_lat REAL,
    landing_lon REAL
    )
    ''',
    '''
    CREATE TABLE flight_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id INTEGER NOT NULL,
    date_time TEXT NOT NULL,
    location TEXT NOT NULL,
    latitude REAL,
    longitude REAL,
    altitude_agl REAL,
    highest_point REAL,
    landing_zone TEXT,
    platform_type TEXT NOT NULL,
    model TEXT NOT NULL,
    mtow REAL,
    payload TEXT,
    mission_type TEXT NOT NULL,
    rpic TEXT NOT NULL,
    vo TEXT NOT NULL,
    tech TEXT NOT NULL,
    flights TEXT,
    weather_wind REAL,
    weather_visibility REAL,
    weather_cloud TEXT,
    notams TEXT,
    anomalies TEXT,
    data_geotiff TEXT,
    data_photos TEXT,
    data_video TEXT,
    data_lidar INTEGER DEFAULT 0,
    photo_paths TEXT DEFAULT '',
    next_maintenance TEXT,
    is_synced INTEGER DEFAULT 0
    )
    ''',
    '''
    CREATE TABLE incident_reports (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id INTEGER,
    aircraft_id INTEGER,
    reporter_id INTEGER,
    incident_date TEXT NOT NULL,
    incident_time TEXT,
    location TEXT NOT NULL DEFAULT '',
    incident_type TEXT NOT NULL DEFAULT '',
    severity TEXT NOT NULL DEFAULT 'minor',
    description TEXT NOT NULL DEFAULT '',
    immediate_actions TEXT NOT NULL DEFAULT '',
    five_whys TEXT NOT NULL DEFAULT '',
    corrective_actions TEXT NOT NULL DEFAULT '',
    reported_to_caap INTEGER NOT NULL DEFAULT 0,
    caap_reference TEXT,
    organization_id TEXT NOT NULL DEFAULT '',
    photo_paths TEXT DEFAULT '',
    created_at TEXT NOT NULL,
    is_synced INTEGER DEFAULT 0
    )
    ''',
    'CREATE INDEX idx_checklist_mission ON checklist_items(mission_id, checklist_type)',
  ];
}
