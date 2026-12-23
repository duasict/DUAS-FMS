import 'package:sqflite_sqlcipher/sqflite.dart';

import '../database/database_opener.dart';
import 'legacy_schema.dart';

/// Read access to the pre-split database, shared by every module's import.
///
/// The file is never deleted. Apart from schema upgrades it is never written.
class LegacyDatabase {
  LegacyDatabase(this._opener);

  final DatabaseOpener _opener;
  Future<Database>? _opening;

  Future<bool> exists() async =>
      _opener.exists(await _opener.pathFor(legacyFileName));

  Future<Database> open() => _opening ??= _open().onError((error, stack) {
        _opening = null;
        return Future.error(error!, stack);
      });

  Future<Database> _open() async {
    final path = await _opener.pathFor(legacyFileName);
    Future<Database> attempt({required bool encrypted}) => _opener.open(
          path,
          version: legacySchemaVersion,
          onUpgrade: upgradeLegacySchema,
          encrypted: encrypted,
        );
    try {
      return await attempt(encrypted: true);
    } catch (_) {
      // Early versions wrote the file without encryption.
      try {
        return await attempt(encrypted: false);
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening != null) await (await opening).close();
  }
}
