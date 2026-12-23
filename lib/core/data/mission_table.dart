import '../../models/crew_member.dart';
import '../../models/mission.dart';
import '../database/module_database.dart';

/// The `missions` and `crew_members` tables.
///
/// Flight Planning and Flight each keep one of these. Both hold every column,
/// but each only writes the ones it owns; the rest is a copy of the other
/// module's data, delivered by `lib/integration/`.
class MissionTable {
  MissionTable(this._db, {required this.owned});

  final ModuleDatabase _db;

  /// The columns this module is the authority for. `status` is shared.
  final Set<String> owned;

  static const planColumns = {
    'mission_id', 'title', 'date', 'time_str', 'location', 'latitude',
    'longitude', 'environment', 'objective', 'aircraft_id', 'aircraft_name',
    'aircraft_type', 'crp_advisory_notes', 'crp_concurrence_required',
    'crp_concurrence_status', 'organization_id', 'created_by',
    'has_documents_complete', 'has_flight_plan_complete', 'has_hira_complete',
    'created_at',
  };

  static const progressColumns = {
    'has_equipment_complete', 'has_fit_to_fly_complete',
    'has_preflight_complete', 'has_inflight_complete',
    'has_postflight_complete', 'has_flightlog_complete', 'takeoff_time',
    'landing_time', 'duration',
  };

  static const legacyTables = {
    'missions': 'missions',
    'crew_members': 'crew_members',
  };

  /// Active missions first, so that they are always on the first page.
  static const _order =
      "CASE WHEN m.status IN ('planning','in_progress') THEN 0 ELSE 1 END, "
      'm.date ASC';

  /// The status both modules settle on when their copies differ. A mission
  /// never moves backwards, and one that was flown counts as completed.
  static String mergeStatus(String a, String b) {
    const order = ['planning', 'in_progress', 'cancelled', 'completed'];
    return order.indexOf(a) >= order.indexOf(b) ? a : b;
  }

  // ── Reading ───────────────────────────────────────────────────────────────

  Future<Mission?> getMission(int id) async {
    final row = await getRow(id);
    if (row == null) return null;
    return Mission.fromMap(row)..crew = await getCrew(id);
  }

  Future<Map<String, dynamic>?> getRow(int id) async {
    final rows = await (await _db.database)
        .query('missions', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<CrewMember>> getCrew(int missionId) async {
    final rows = await (await _db.database).query('crew_members',
        where: 'mission_id = ?', whereArgs: [missionId], orderBy: 'id ASC');
    return rows.map(CrewMember.fromMap).toList();
  }

  Future<List<Mission>> getMissions() async => _withCrew(
      await (await _db.database).query('missions', orderBy: 'date ASC'));

  /// Missions [userName] or [userId] is crew on. A CRP, or a user without a
  /// name yet, sees every mission.
  Future<List<Mission>> getMissionsForUser(
    String userName,
    bool isCrp, {
    String userId = '',
    int limit = -1,
    int offset = 0,
  }) async {
    final db = await _db.database;
    if (isCrp || userName.trim().isEmpty) {
      return _withCrew(await db.rawQuery(
          'SELECT m.* FROM missions m ORDER BY $_order LIMIT ? OFFSET ?',
          [limit, offset]));
    }
    return _withCrew(await db.rawQuery('''
      SELECT m.* FROM missions m
      WHERE EXISTS (
        SELECT 1 FROM crew_members c
        WHERE c.mission_id = m.id
          AND (c.name = ?
            OR (c.user_id IS NOT NULL AND c.user_id != '' AND c.user_id = ?))
      )
      ORDER BY $_order LIMIT ? OFFSET ?
    ''', [userName.trim(), userId, limit, offset]));
  }

  Future<List<Mission>> _withCrew(List<Map<String, dynamic>> rows) async {
    final missions = rows.map(Mission.fromMap).toList();
    for (final m in missions) {
      m.crew = await getCrew(m.id!);
    }
    return missions;
  }

  // ── Writing what this module owns ─────────────────────────────────────────

  /// Saves the owned columns and the status, ignoring everything else in
  /// [mission] so that a stale object cannot undo the other module's work.
  Future<void> saveOwned(Mission mission) async {
    final values = mission.toMap();
    final current = (await getRow(mission.id!))?['status'] as String?;
    await (await _db.database).update(
      'missions',
      {
        for (final column in owned) column: values[column],
        'status': mergeStatus(current ?? mission.status, mission.status),
        'is_synced': 0,
        'copy_pending': 1,
      },
      where: 'id = ?',
      whereArgs: [mission.id],
    );
  }

  /// Marks a mission for upload after a record that belongs to it changed.
  Future<void> touch(int missionId) async => (await _db.database).update(
      'missions', {'is_synced': 0},
      where: 'id = ?', whereArgs: [missionId]);

  // ── Exchanging copies ─────────────────────────────────────────────────────

  Future<Set<int>> ids() async => {
        for (final r
            in await (await _db.database).query('missions', columns: ['id']))
          r['id'] as int,
      };

  /// Missions changed here that the other module has not been told about.
  Future<List<Map<String, dynamic>>> pendingCopies() async =>
      (await _db.database).query('missions', where: 'copy_pending = 1');

  Future<void> markCopied(int id) async => (await _db.database).update(
      'missions', {'copy_pending': 0},
      where: 'id = ?', whereArgs: [id]);

  /// Stores the other module's version of a mission: everything if it is new
  /// here, otherwise only the columns that module owns.
  Future<void> applyCopy(
      Map<String, dynamic> row, List<CrewMember> crew) async {
    final db = await _db.database;
    final id = row['id'] as int;
    final existing = await getRow(id);
    await db.transaction((txn) async {
      if (existing == null) {
        await txn.insert('missions', {...row, 'copy_pending': 0});
      } else {
        await txn.update(
          'missions',
          {
            for (final MapEntry(:key, :value) in row.entries)
              if (!owned.contains(key) && !_local.contains(key)) key: value,
            'status': mergeStatus(
                existing['status'] as String, row['status'] as String),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      final ownsCrew = owned.contains('mission_id');
      if (existing == null || !ownsCrew) {
        await txn.delete('crew_members',
            where: 'mission_id = ?', whereArgs: [id]);
        for (final member in crew) {
          await txn.insert('crew_members', member.toMap()..remove('id'));
        }
      }
    });
  }

  static const _local = {'id', 'status', 'is_synced', 'copy_pending'};

  // ── Cloud sync ────────────────────────────────────────────────────────────

  /// `is_synced` is 0 when a mission has changes, [_uploading] while they are
  /// being sent, and 1 once they arrived. A change made during an upload sets
  /// it back to 0, so that change is sent the next time.
  static const _uploading = 2;

  Future<List<int>> unsyncedIds() async => [
        for (final r in await (await _db.database).query('missions',
            columns: ['id'],
            where: 'is_synced != 1',
            orderBy: 'created_at ASC'))
          r['id'] as int,
      ];

  Future<void> beginUpload(int id) async => (await _db.database).update(
      'missions', {'is_synced': _uploading},
      where: 'id = ?', whereArgs: [id]);

  Future<void> finishUpload(int id) async => (await _db.database).update(
      'missions', {'is_synced': 1},
      where: 'id = ? AND is_synced = ?', whereArgs: [id, _uploading]);

  static const schema = [
    '''
    CREATE TABLE missions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id TEXT NOT NULL,
    title TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'planning',
    date TEXT NOT NULL,
    time_str TEXT NOT NULL,
    location TEXT NOT NULL,
    latitude REAL,
    longitude REAL,
    environment TEXT NOT NULL,
    objective TEXT NOT NULL,
    aircraft_id INTEGER,
    aircraft_name TEXT NOT NULL,
    aircraft_type TEXT NOT NULL,
    duration INTEGER,
    crp_advisory_notes TEXT NOT NULL DEFAULT '',
    crp_concurrence_required INTEGER NOT NULL DEFAULT 0,
    crp_concurrence_status TEXT NOT NULL DEFAULT '',
    organization_id TEXT NOT NULL DEFAULT '',
    created_by TEXT,
    has_documents_complete INTEGER DEFAULT 0,
    has_flight_plan_complete INTEGER DEFAULT 0,
    has_hira_complete INTEGER DEFAULT 0,
    has_equipment_complete INTEGER DEFAULT 0,
    has_fit_to_fly_complete INTEGER DEFAULT 0,
    has_preflight_complete INTEGER DEFAULT 0,
    has_inflight_complete INTEGER DEFAULT 0,
    has_postflight_complete INTEGER DEFAULT 0,
    has_flightlog_complete INTEGER DEFAULT 0,
    takeoff_time TEXT NOT NULL DEFAULT '',
    landing_time TEXT NOT NULL DEFAULT '',
    is_synced INTEGER DEFAULT 0,
      copy_pending INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE crew_members (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    mission_id INTEGER NOT NULL,
    name TEXT NOT NULL,
    role TEXT NOT NULL,
    user_id TEXT
    )
    ''',
    'CREATE INDEX idx_crew_mission ON crew_members(mission_id)',
  ];
}
