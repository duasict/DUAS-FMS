import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../legacy/legacy_database.dart';
import '../module_id.dart';
import 'database_opener.dart';

/// One module's private database.
///
/// A failure here is confined to this module: [status] becomes
/// [ModuleStatus.unavailable] and every access throws
/// [ModuleUnavailableException] until [retry] or [startFresh] succeeds.
class ModuleDatabase {
  ModuleDatabase({
    required this.id,
    required this.fileName,
    required this.schema,
    required this.legacyTables,
    required DatabaseOpener opener,
    required LegacyDatabase legacy,
  })  : _opener = opener,
        _legacy = legacy;

  static const _version = 1;
  static const _importKey = 'legacy_import';
  static const _restoreKey = 'needs_restore';

  final ModuleId id;
  final String fileName;

  /// CREATE statements for every table this module uses.
  final List<String> schema;

  /// This module's table name to its name in the pre-split database.
  final Map<String, String> legacyTables;

  final DatabaseOpener _opener;
  final LegacyDatabase _legacy;

  final ValueNotifier<ModuleStatus> status =
      ValueNotifier(ModuleStatus.unopened);

  /// Why the module is unavailable, or null.
  Object? get error => _error;
  Object? _error;

  Future<Database>? _opening;
  bool _importFailed = false;

  bool get isUnavailable => status.value == ModuleStatus.unavailable;

  Future<Database> get database {
    if (isUnavailable) {
      return Future.error(ModuleUnavailableException(id, _error));
    }
    return _opening ??= _guard(_open);
  }

  /// Opens the module if needed. Returns whether it is usable; never throws.
  Future<bool> tryOpen() async {
    try {
      await database;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> retry() async {
    if (!isUnavailable) return tryOpen();
    _opening = _guard(_open);
    try {
      await _opening;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Carries on with an empty database. The file that would not open is
  /// renamed, not deleted, and the pre-split database is left alone.
  Future<bool> startFresh() async {
    if (!isUnavailable) return tryOpen();
    _opening = _guard(_openFresh);
    try {
      await _opening;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// True after [startFresh], until the other modules' copies are put back.
  Future<bool> needsRestore() async =>
      await _readMeta(await database, _restoreKey) == '1';

  Future<void> markRestored() async =>
      _writeMeta(await database, _restoreKey, '0');

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    status.value = ModuleStatus.unopened;
    if (opening != null) {
      try {
        await (await opening).close();
      } catch (_) {}
    }
  }

  // ── Opening ───────────────────────────────────────────────────────────────

  Future<Database> _guard(Future<Database> Function() open) async {
    try {
      final db = await open();
      _error = null;
      status.value = ModuleStatus.ready;
      return db;
    } catch (e, st) {
      debugPrint('[${id.name}] unavailable: $e\n$st');
      _error = e;
      status.value = ModuleStatus.unavailable;
      throw ModuleUnavailableException(id, e);
    }
  }

  Future<Database> _open() async {
    _importFailed = false;
    final db = await _openFile();
    try {
      if (await _readMeta(db, _importKey) == null) {
        _importFailed = true;
        await _importLegacy(db);
        _importFailed = false;
      }
      return db;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<Database> _openFresh() async {
    if (!_importFailed) {
      final path = await _opener.pathFor(fileName);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await _opener.setAside(path, '$path.damaged-$stamp');
    }
    final db = await _openFile();
    await db.transaction((txn) async {
      await _writeMeta(txn, _importKey, 'skipped');
      await _writeMeta(txn, _restoreKey, '1');
      // Other modules still refer to the ids used before, so new records must
      // never be given one of those again.
      final firstId = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      for (final table in legacyTables.keys) {
        await _setSequence(txn, table, firstId);
      }
    });
    return db;
  }

  Future<Database> _openFile() async => _opener.open(
        await _opener.pathFor(fileName),
        version: _version,
        onCreate: (db, _) async {
          await db.execute(
              'CREATE TABLE module_meta (key TEXT PRIMARY KEY, value TEXT)');
          for (final statement in schema) {
            await db.execute(statement);
          }
        },
      );

  // ── Import from the pre-split database ────────────────────────────────────

  Future<void> _importLegacy(Database db) async {
    if (!await _legacy.exists()) {
      await _writeMeta(db, _importKey, 'none');
      return;
    }
    final source = await _legacy.open();
    await db.transaction((txn) async {
      for (final MapEntry(key: target, value: from) in legacyTables.entries) {
        await _importTable(txn, target, source, from);
      }
      await _writeMeta(txn, _importKey, 'done');
    });
  }

  Future<void> _importTable(
      Transaction txn, String target, Database source, String from) async {
    final columns = {
      for (final c in await txn.rawQuery('PRAGMA table_info($target)'))
        c['name'] as String,
    };
    final rows = await source.query(from);
    final batch = txn.batch();
    for (final row in rows) {
      batch.insert(target, {
        // Nulls are left out so that the column default applies.
        for (final MapEntry(:key, :value) in row.entries)
          if (value != null && columns.contains(key)) key: value,
      });
    }
    await batch.commit(noResult: true);

    final count = Sqflite.firstIntValue(
        await txn.rawQuery('SELECT COUNT(*) FROM $target'));
    if (count != rows.length) {
      throw StateError('$target: imported $count of ${rows.length} records');
    }

    // Keep ids of deleted records from being handed out again.
    final sequence = await source.query('sqlite_sequence',
        where: 'name = ?', whereArgs: [from]);
    if (sequence.isNotEmpty) {
      await _setSequence(txn, target, sequence.first['seq'] as int);
    }
  }

  // ── Small helpers ─────────────────────────────────────────────────────────

  static Future<void> _setSequence(
      DatabaseExecutor db, String table, int value) async {
    await db.delete('sqlite_sequence', where: 'name = ?', whereArgs: [table]);
    await db.insert('sqlite_sequence', {'name': table, 'seq': value});
  }

  static Future<String?> _readMeta(DatabaseExecutor db, String key) async {
    final rows =
        await db.query('module_meta', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  static Future<void> _writeMeta(
          DatabaseExecutor db, String key, String value) =>
      db.insert('module_meta', {'key': key, 'value': value},
          conflictAlgorithm: ConflictAlgorithm.replace);
}
