import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/supabase_service.dart';

/// Who is uploading, and for which organization.
class SyncAccount {
  const SyncAccount({required this.organizationId, required this.userId});
  final String organizationId;
  final String userId;

  /// Where photos of this kind go. The cloud only accepts files under the
  /// organization's own folder.
  String photoFolder(String kind) => '$organizationId/$kind';
}

/// The few cloud operations that syncing needs. Tests replace this.
abstract class CloudApi {
  /// The id of the row whose columns equal [match], or null.
  Future<String?> findId(String table, Map<String, Object> match);

  Future<String> insert(String table, Map<String, dynamic> values);

  Future<void> update(String table, String id, Map<String, dynamic> values);

  /// [onConflict] must name the columns of a full unique constraint. Postgres
  /// does not accept a partial index here.
  Future<String> upsert(String table, Map<String, dynamic> values,
      {required String onConflict});

  Future<void> replaceForMission(
      String table, String missionId, List<Map<String, dynamic>> rows);

  /// Both return the storage path, or null when the upload failed.
  Future<String?> uploadPhoto(String localPath, String folder);
  Future<String?> uploadMissionDocument(
      String organizationId, String missionRef, String localPath);
}

class SupabaseCloud implements CloudApi {
  const SupabaseCloud();

  SupabaseClient get _client => SupabaseService.client;

  @override
  Future<String?> findId(String table, Map<String, Object> match) async =>
      (await _client.from(table).select('id').match(match).maybeSingle())?['id']
          as String?;

  @override
  Future<String> insert(String table, Map<String, dynamic> values) async =>
      (await _client.from(table).insert(values).select('id').single())['id']
          as String;

  @override
  Future<void> update(
          String table, String id, Map<String, dynamic> values) =>
      _client.from(table).update(values).eq('id', id);

  @override
  Future<String> upsert(String table, Map<String, dynamic> values,
          {required String onConflict}) async =>
      (await _client
          .from(table)
          .upsert(values, onConflict: onConflict)
          .select('id')
          .single())['id'] as String;

  @override
  Future<void> replaceForMission(
      String table, String missionId, List<Map<String, dynamic>> rows) async {
    await _client.from(table).delete().eq('mission_id', missionId);
    if (rows.isNotEmpty) await _client.from(table).insert(rows);
  }

  @override
  Future<String?> uploadPhoto(String localPath, String folder) async {
    try {
      final file = File(localPath);
      if (!await file.exists()) return null;
      final ext = localPath.split('.').last.toLowerCase();
      final name = '$folder/${DateTime.now().millisecondsSinceEpoch}'
          '_${localPath.hashCode.abs()}.$ext';
      await _client.storage.from('uas-photos').upload(name, file);
      return name;
    } catch (e) {
      debugPrint('[sync] photo upload failed: $e');
      return null;
    }
  }

  @override
  Future<String?> uploadMissionDocument(
          String organizationId, String missionRef, String localPath) =>
      SupabaseService.uploadMissionDocument(
          organizationId, missionRef, localPath);
}

/// Thrown when a record has to wait for something else to be uploaded first.
class UploadPostponed implements Exception {
  const UploadPostponed(this.reason);
  final String reason;

  @override
  String toString() => 'Upload postponed: $reason';
}

/// Runs [upload] for each record. A failure is logged and leaves that record
/// for the next sync without holding up the rest. Returns whether all worked.
Future<bool> uploadEach<T>(
    Iterable<T> records, Future<void> Function(T record) upload) async {
  var ok = true;
  for (final record in records) {
    try {
      await upload(record);
    } catch (e, st) {
      debugPrint('[sync] $e\n$st');
      ok = false;
    }
  }
  return ok;
}

/// Uploads the photos listed in a log row's `photo_paths` and returns the
/// list with cloud paths in it. Throws if any photo did not make it.
Future<String> uploadPhotoList(
    CloudApi cloud, Object? photoPaths, String folder) async {
  final raw = photoPaths as String? ?? '';
  if (raw.isEmpty) return raw;
  final paths = List<String>.from(jsonDecode(raw) as List);
  return jsonEncode(await uploadPhotos(cloud, paths, folder));
}

Future<List<String>> uploadPhotos(
    CloudApi cloud, List<String> paths, String folder) async {
  final uploaded = <String>[];
  for (final path in paths) {
    if (!_isLocalPath(path)) {
      uploaded.add(path);
      continue;
    }
    final stored = await cloud.uploadPhoto(path, folder);
    if (stored == null) throw const UploadPostponed('a photo did not upload');
    uploaded.add(stored);
  }
  return uploaded;
}

bool _isLocalPath(String path) =>
    path.startsWith('/') || (path.length > 2 && path[1] == ':');

/// Free text for a cloud column that holds a list.
List<String>? asCloudList(Object? text) {
  final value = (text as String? ?? '').trim();
  return value.isEmpty ? null : [value];
}

/// Turns a local log row into a cloud row. Local ids only mean something on
/// this device, so they are replaced by [links] or left empty.
Map<String, dynamic> cloudLogRow(Map<String, dynamic> row, SyncAccount account,
    Map<String, dynamic> links) {
  const localIds = {
    'aircraft_id', 'mission_id', 'equipment_id', 'reporter_id', 'technician_id',
  };
  return {
    for (final MapEntry(:key, :value) in row.entries)
      if (key != 'id' && key != 'is_synced')
        key: localIds.contains(key) ? links[key] : value,
    'organization_id': account.organizationId,
  };
}
