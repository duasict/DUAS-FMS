import 'dart:io';

import 'package:duas_fms_mobile/core/database/database_opener.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens plain SQLite files in a temporary folder on the host machine.
class TestOpener extends DatabaseOpener {
  TestOpener(this.dir);

  static Future<TestOpener> create() async {
    sqfliteFfiInit();
    return TestOpener(await Directory.systemTemp.createTemp('fms_test_'));
  }

  final Directory dir;

  /// File names that refuse to open, to simulate a broken module.
  final Set<String> broken = {};

  /// Every file opened for writing, in order.
  final List<String> writableOpens = [];

  Future<void> dispose() => dir.delete(recursive: true);

  File file(String name) => File(p.join(dir.path, name));

  @override
  Future<String> directory() async => dir.path;

  void _failIfBroken(String path) {
    if (broken.contains(p.basename(path))) {
      throw const FileSystemException('simulated failure');
    }
  }

  @override
  Future<Database> openReadOnly(String path, {bool encrypted = true}) async {
    _failIfBroken(path);
    return databaseFactoryFfiNoIsolate.openDatabase(path,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false));
  }

  @override
  Future<Database> openReadWrite(
    String path, {
    required int version,
    OnCreate? onCreate,
    OnUpgrade? onUpgrade,
    bool encrypted = true,
  }) async {
    _failIfBroken(path);
    writableOpens.add(p.basename(path));
    return databaseFactoryFfiNoIsolate.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version,
        onCreate: onCreate,
        onUpgrade: onUpgrade,
        singleInstance: false,
      ),
    );
  }
}
