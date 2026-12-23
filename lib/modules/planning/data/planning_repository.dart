import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../core/data/fleet_copy.dart';
import '../../../core/data/mission_table.dart';
import '../../../core/database/database_opener.dart';
import '../../../core/database/fleet_tables.dart';
import '../../../core/database/module_database.dart';
import '../../../core/legacy/legacy_database.dart';
import '../../../core/module_id.dart';
import '../../../models/aircraft.dart';
import '../../../models/crew_member.dart';
import '../../../models/flight_plan.dart';
import '../../../models/hira_row.dart';
import '../../../models/mission.dart';
import '../../../services/org_settings_service.dart';

/// Missions and everything decided about them before anyone flies: crew,
/// documents, the flight plan, HIRA and CRP approval.
class PlanningRepository {
  static late PlanningRepository instance;

  PlanningRepository({
    required DatabaseOpener opener,
    required LegacyDatabase legacy,
  }) : db = ModuleDatabase(
          id: ModuleId.planning,
          fileName: 'fms_planning.db',
          schema: _schema,
          legacyTables: const {
            ...MissionTable.legacyTables,
            'mission_documents': 'mission_documents',
            'flight_plans': 'flight_plans',
            'hira_rows': 'hira_rows',
            FleetTables.aircraftCopy: 'aircraft',
          },
          opener: opener,
          legacy: legacy,
        ) {
    missions = MissionTable(db, owned: MissionTable.planColumns);
    aircraftCopy = FleetCopy(db, FleetTables.aircraftCopy);
  }

  final ModuleDatabase db;
  late final MissionTable missions;
  late final FleetCopy aircraftCopy;

  /// Runs after a mission changes, so that Flight's copy can be refreshed.
  Future<void> Function(int missionId)? onMissionChanged;

  // ── Missions ──────────────────────────────────────────────────────────────

  Future<Mission?> getMission(int id) => missions.getMission(id);

  /// Creates a mission together with its crew.
  Future<int> createMission(Mission mission, List<CrewMember> crew) async {
    final id = await (await db.database).transaction((txn) async {
      final id = await txn.insert('missions',
          {...mission.toMap(), 'is_synced': 0, 'copy_pending': 1});
      for (final member in crew) {
        await txn.insert(
            'crew_members', {...member.toMap(), 'mission_id': id});
      }
      return id;
    });
    await onMissionChanged?.call(id);
    return id;
  }

  /// Saves the planning side of [mission] and its status.
  Future<void> savePlan(Mission mission) async {
    await missions.saveOwned(mission);
    await onMissionChanged?.call(mission.id!);
  }

  /// Records the CRP's decision and nothing else.
  Future<void> setConcurrence(int missionId, String status) async {
    await (await db.database).update(
        'missions',
        {'crp_concurrence_status': status, 'is_synced': 0, 'copy_pending': 1},
        where: 'id = ?',
        whereArgs: [missionId]);
    await onMissionChanged?.call(missionId);
  }

  Future<String> nextMissionId() async {
    final org = await OrgSettingsService.load();
    return nextMissionIdFor(org.missionPrefix, DateTime.now().year);
  }

  Future<String> nextMissionIdFor(String orgPrefix, int year) async {
    final prefix = '$orgPrefix-$year-';
    final rows = await (await db.database).rawQuery(
        'SELECT COUNT(*) AS c FROM missions WHERE mission_id LIKE ?',
        ['$prefix%']);
    final next = (rows.first['c'] as int) + 1;
    return '$prefix${next.toString().padLeft(3, '0')}';
  }

  Future<List<Aircraft>> getAircraft() async =>
      (await aircraftCopy.all()).map(Aircraft.fromMap).toList();

  // ── Documents ─────────────────────────────────────────────────────────────

  Future<int> insertMissionDocument(Map<String, dynamic> data) async =>
      (await db.database).insert('mission_documents', data);

  Future<void> deleteMissionDocument(int id) async => (await db.database)
      .delete('mission_documents', where: 'id = ?', whereArgs: [id]);

  Future<List<Map<String, dynamic>>> getMissionDocuments(
          int missionId) async =>
      (await db.database).query('mission_documents',
          where: 'mission_id = ?',
          whereArgs: [missionId],
          orderBy: 'document_type ASC');

  Future<void> updateMissionDocumentUrl(int id, String url) async =>
      (await db.database).update(
          'mission_documents', {'file_url': url, 'is_synced': 1},
          where: 'id = ?', whereArgs: [id]);

  Future<List<Map<String, dynamic>>> unsyncedDocuments() async =>
      (await db.database).query('mission_documents', where: 'is_synced = 0');

  // ── Flight plan and HIRA ──────────────────────────────────────────────────

  Future<FlightPlan?> getFlightPlan(int missionId) async {
    final rows = await (await db.database).query('flight_plans',
        where: 'mission_id = ?', whereArgs: [missionId]);
    return rows.isEmpty ? null : FlightPlan.fromMap(rows.first);
  }

  Future<void> saveFlightPlan(FlightPlan plan) async {
    await (await db.database).insert('flight_plans', plan.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
    await missions.touch(plan.missionId);
  }

  Future<List<HiraRow>> getHiraRows(int missionId) async {
    final rows = await (await db.database).query('hira_rows',
        where: 'mission_id = ?', whereArgs: [missionId]);
    return rows.map(HiraRow.fromMap).toList();
  }

  Future<void> saveHiraRows(int missionId, List<HiraRow> rows) async {
    await (await db.database).transaction((txn) async {
      await txn.delete('hira_rows',
          where: 'mission_id = ?', whereArgs: [missionId]);
      for (final row in rows) {
        await txn.insert('hira_rows', row.toMap());
      }
    });
    await missions.touch(missionId);
  }

  static final _schema = [
    ...MissionTable.schema,
    FleetTables.aircraft(FleetTables.aircraftCopy),
    '''
    CREATE TABLE flight_plans (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id INTEGER NOT NULL UNIQUE,
    area_of_operation TEXT NOT NULL,
    wind_speed REAL,
    visibility REAL,
    weather_forecast TEXT,
    airspace_class TEXT,
    notams TEXT,
    airspace_restrictions TEXT,
    mission_objectives TEXT,
    contingency_plan TEXT,
    coverage_area_geojson TEXT,
    created_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE hira_rows (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id INTEGER NOT NULL,
    hazard TEXT NOT NULL,
    likelihood INTEGER NOT NULL DEFAULT 1,
    impact INTEGER NOT NULL DEFAULT 1,
    mitigation TEXT DEFAULT '',
    residual_risk INTEGER NOT NULL DEFAULT 1
    )
    ''',
    '''
    CREATE TABLE mission_documents (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id INTEGER NOT NULL,
    document_type TEXT NOT NULL,
    permission_type TEXT NOT NULL DEFAULT '',
    file_path TEXT NOT NULL DEFAULT '',
    file_url TEXT NOT NULL DEFAULT '',
    notes TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    is_synced INTEGER DEFAULT 0
    )
    ''',
  ];
}
