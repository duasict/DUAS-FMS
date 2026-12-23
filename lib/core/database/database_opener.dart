import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

import '../../services/encryption_service.dart';

typedef OnCreate = Future<void> Function(cipher.Database db, int version);
typedef OnUpgrade = Future<void> Function(
    cipher.Database db, int oldVersion, int newVersion);

class DamagedDatabaseException implements Exception {
  const DamagedDatabaseException(this.fileName);
  final String fileName;

  @override
  String toString() => '$fileName is damaged and was left untouched';
}

/// Everything the app needs from the platform to work with database files.
///
/// Tests supply an implementation that runs on the host machine, where
/// SQLCipher is not available.
abstract class DatabaseOpener {
  Future<String> directory();

  Future<cipher.Database> openReadOnly(String path, {bool encrypted = true});

  Future<cipher.Database> openReadWrite(
    String path, {
    required int version,
    OnCreate? onCreate,
    OnUpgrade? onUpgrade,
    bool encrypted = true,
  });

  /// Opens [path], checking an existing file read-only first.
  ///
  /// On Android the plugin erases a corrupt file when it is opened for
  /// writing, but not when it is opened read-only. Checking first means a
  /// damaged file is reported instead of destroyed.
  Future<cipher.Database> open(
    String path, {
    required int version,
    OnCreate? onCreate,
    OnUpgrade? onUpgrade,
    bool encrypted = true,
  }) async {
    if (await exists(path)) {
      final probe = await openReadOnly(path, encrypted: encrypted);
      try {
        final result = await probe.rawQuery('PRAGMA quick_check(1)');
        if (result.isEmpty || result.first.values.first != 'ok') {
          throw DamagedDatabaseException(p.basename(path));
        }
      } finally {
        await probe.close();
      }
    }
    return openReadWrite(
      path,
      version: version,
      onCreate: onCreate,
      onUpgrade: onUpgrade,
      encrypted: encrypted,
    );
  }

  Future<bool> exists(String path) => File(path).exists();

  /// Moves a database and its journal files out of the way.
  Future<void> setAside(String path, String newPath) async {
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      final file = File('$path$suffix');
      if (await file.exists()) await file.rename('$newPath$suffix');
    }
  }

  Future<String> pathFor(String fileName) async =>
      p.join(await directory(), fileName);
}

class SqlCipherOpener extends DatabaseOpener {
  @override
  Future<String> directory() => cipher.getDatabasesPath();

  Future<String?> _password(bool encrypted) async =>
      encrypted ? await EncryptionService.getDatabaseKey() : null;

  @override
  Future<cipher.Database> openReadOnly(String path,
          {bool encrypted = true}) async =>
      cipher.openDatabase(
        path,
        password: await _password(encrypted),
        readOnly: true,
        singleInstance: false,
      );

  @override
  Future<cipher.Database> openReadWrite(
    String path, {
    required int version,
    OnCreate? onCreate,
    OnUpgrade? onUpgrade,
    bool encrypted = true,
  }) async =>
      cipher.openDatabase(
        path,
        version: version,
        password: await _password(encrypted),
        onCreate: onCreate,
        onUpgrade: onUpgrade,
      );
}
