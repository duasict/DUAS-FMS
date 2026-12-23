import 'package:duas_fms_mobile/core/sync/cloud_api.dart';

/// Keeps rows in memory. Tables in [failing] reject every write.
class FakeCloud implements CloudApi {
  final Map<String, List<Map<String, dynamic>>> tables = {};
  final Set<String> failing = {};
  bool photosFail = false;

  /// Runs once, in the middle of the next upsert.
  Future<void> Function()? duringUpsert;

  int _nextId = 1;

  List<Map<String, dynamic>> rows(String table) => tables[table] ??= [];

  void _check(String table, Map<String, dynamic> values) {
    if (failing.contains(table)) throw StateError('$table rejected');
    // What Postgres does with text for a list column.
    for (final column in ['parts_replaced', 'incident_type']) {
      if (values[column] is String) throw StateError('malformed array literal');
    }
    for (final MapEntry(:key, :value) in values.entries) {
      if (key.endsWith('_id') && value is int) {
        throw StateError('$table.$key: a local id is not a uuid');
      }
    }
  }

  @override
  Future<String?> findId(String table, Map<String, Object> match) async {
    for (final row in rows(table)) {
      if (match.entries.every((e) => row[e.key] == e.value)) {
        return row['id'] as String;
      }
    }
    return null;
  }

  @override
  Future<String> insert(String table, Map<String, dynamic> values) async {
    _check(table, values);
    final id = '$table-${_nextId++}';
    rows(table).add({...values, 'id': id});
    return id;
  }

  @override
  Future<void> update(
      String table, String id, Map<String, dynamic> values) async {
    _check(table, values);
    rows(table).firstWhere((r) => r['id'] == id).addAll(values);
  }

  @override
  Future<String> upsert(String table, Map<String, dynamic> values,
      {required String onConflict}) async {
    final hook = duringUpsert;
    duringUpsert = null;
    await hook?.call();
    if (table == 'aircraft') {
      throw StateError('no unique constraint matching the ON CONFLICT');
    }
    final id = await findId(
        table, {for (final c in onConflict.split(',')) c: values[c] as Object});
    if (id == null) return insert(table, values);
    await update(table, id, values);
    return id;
  }

  @override
  Future<void> replaceForMission(
      String table, String missionId, List<Map<String, dynamic>> rows) async {
    if (failing.contains(table)) throw StateError('$table rejected');
    this.rows(table).removeWhere((r) => r['mission_id'] == missionId);
    for (final row in rows) {
      await insert(table, row);
    }
  }

  @override
  Future<String?> uploadPhoto(String localPath, String folder) async =>
      photosFail ? null : '$folder/photo.jpg';

  @override
  Future<String?> uploadMissionDocument(
          String organizationId, String missionRef, String localPath) async =>
      '$organizationId/$missionRef/doc.pdf';
}
