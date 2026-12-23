import 'package:flutter/foundation.dart';

import '../../models/alert_model.dart';
import '../../models/user_profile.dart';
import '../database/database_opener.dart';
import '../database/module_database.dart';
import '../legacy/legacy_database.dart';
import '../module_id.dart';
import 'profile_mirror.dart';

/// The signed-in profile and the alerts: the only data every module shares.
class CoreRepository {
  static late CoreRepository instance;

  CoreRepository({
    required DatabaseOpener opener,
    required LegacyDatabase legacy,
    required ProfileMirror mirror,
  })  : _mirror = mirror,
        db = ModuleDatabase(
          id: ModuleId.core,
          fileName: 'fms_core.db',
          schema: _schema,
          legacyTables: const {
            'user_profile': 'user_profile',
            'alerts': 'alerts',
          },
          opener: opener,
          legacy: legacy,
        );

  final ModuleDatabase db;
  final ProfileMirror _mirror;

  /// Set when a profile could only be saved to the mirror.
  static const _pending = 'pending';

  // ── Profile ───────────────────────────────────────────────────────────────

  Future<UserProfile?> getUserProfile() async {
    final mirrored = await _readMirror();
    try {
      final database = await db.database;
      if (mirrored != null &&
          (mirrored[_pending] == true || await db.needsRestore())) {
        await _saveToDatabase(UserProfile.fromMap(mirrored));
        await _writeMirror(UserProfile.fromMap(mirrored));
        await db.markRestored();
      }
      final rows = await database.query('user_profile', limit: 1);
      if (rows.isEmpty) return null;
      final profile = UserProfile.fromMap(rows.first);
      if (mirrored == null) await _writeMirror(profile);
      return profile;
    } on ModuleUnavailableException {
      return mirrored == null ? null : UserProfile.fromMap(mirrored);
    }
  }

  Future<void> saveUserProfile(UserProfile profile) async {
    try {
      await _saveToDatabase(profile);
      await _writeMirror(profile);
    } on ModuleUnavailableException {
      if (!await _writeMirror(profile, pending: true)) rethrow;
    }
  }

  /// Profiles on this device that may act as RPIC: a verified licence that has
  /// not expired.
  Future<List<UserProfile>> getEligiblePilots() async {
    final profile = await getUserProfile();
    if (profile == null ||
        !profile.licenseVerified ||
        !{'pic', 'crp'}.contains(profile.role)) {
      return [];
    }
    return profile.isLicenseExpired ? [] : [profile];
  }

  Future<void> _saveToDatabase(UserProfile profile) async {
    final database = await db.database;
    final existing = await database.query('user_profile', limit: 1);
    final values = profile.toMap()..remove('id');
    if (existing.isEmpty) {
      await database.insert('user_profile', values);
    } else {
      await database.update('user_profile', values,
          where: 'id = ?', whereArgs: [existing.first['id']]);
    }
  }

  Future<Map<String, dynamic>?> _readMirror() async {
    try {
      return await _mirror.read();
    } catch (e) {
      debugPrint('[core] profile mirror could not be read: $e');
      return null;
    }
  }

  Future<bool> _writeMirror(UserProfile profile, {bool pending = false}) async {
    try {
      await _mirror.write({...profile.toMap(), _pending: pending});
      return true;
    } catch (e) {
      debugPrint('[core] profile mirror could not be written: $e');
      return false;
    }
  }

  // ── Alerts ────────────────────────────────────────────────────────────────

  Future<List<AlertModel>> getAlerts() async {
    final rows = await (await db.database)
        .query('alerts', orderBy: 'is_read ASC, created_at DESC');
    return rows.map(AlertModel.fromMap).toList();
  }

  Future<void> markAlertRead(int id) async => (await db.database)
      .update('alerts', {'is_read': 1}, where: 'id = ?', whereArgs: [id]);

  Future<void> updateAlertStatus(int id, String status) async =>
      (await db.database).update('alerts', {'status': status, 'is_read': 1},
          where: 'id = ?', whereArgs: [id]);

  Future<int> insertAlert(AlertModel alert) async =>
      (await db.database).insert('alerts', alert.toMap());

  /// Adds a pending concurrence alert for [missionRef], or returns -1 if one
  /// is already waiting.
  Future<int> upsertConcurrenceAlert({
    required String missionRef,
    required String missionTitle,
    int? missionLocalId,
  }) async {
    final existing = await (await db.database).query(
      'alerts',
      where: 'type = ? AND mission_ref = ? AND status = ?',
      whereArgs: ['concurrence', missionRef, 'pending'],
      limit: 1,
    );
    if (existing.isNotEmpty) return -1;
    return insertAlert(AlertModel(
      type: 'concurrence',
      title: 'Concurrence Required — $missionRef',
      message:
          'Mission "$missionTitle" requires your approval before operations can begin.',
      status: 'pending',
      missionId: missionLocalId,
      missionTitle: missionTitle,
      missionRef: missionRef,
      createdAt: DateTime.now().toIso8601String(),
      isSynced: true,
    ));
  }

  static const _schema = [
    '''
    CREATE TABLE user_profile (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      supabase_id TEXT NOT NULL DEFAULT '',
      name TEXT NOT NULL DEFAULT '',
      role TEXT NOT NULL DEFAULT 'vo',
      email TEXT NOT NULL DEFAULT '',
      unit TEXT NOT NULL DEFAULT '',
      license_number TEXT NOT NULL DEFAULT '',
      license_expiry_date TEXT NOT NULL DEFAULT '',
      license_verified INTEGER NOT NULL DEFAULT 0,
      face_verified INTEGER NOT NULL DEFAULT 0,
      rank TEXT NOT NULL DEFAULT '',
      phone TEXT NOT NULL DEFAULT '',
      photo_path TEXT DEFAULT '',
      organization_id TEXT NOT NULL DEFAULT '',
      account_type TEXT NOT NULL DEFAULT 'organizational'
    )
    ''',
    '''
    CREATE TABLE alerts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      type TEXT NOT NULL,
      title TEXT NOT NULL,
      message TEXT NOT NULL,
      status TEXT NOT NULL,
      mission_id INTEGER,
      mission_title TEXT,
      mission_ref TEXT,
      is_read INTEGER DEFAULT 0,
      created_at TEXT NOT NULL,
      is_synced INTEGER DEFAULT 0
    )
    ''',
  ];
}
