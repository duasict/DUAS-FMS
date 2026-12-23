import '../database/module_database.dart';

/// A read-only copy of one of the Maintenance module's tables.
class FleetCopy {
  FleetCopy(this._db, this.table);

  final ModuleDatabase _db;
  final String table;

  Future<List<Map<String, dynamic>>> all({String? orderBy}) async =>
      (await _db.database).query(table, orderBy: orderBy);

  Future<void> replaceAll(List<Map<String, dynamic>> rows) async =>
      (await _db.database).transaction((txn) async {
        await txn.delete(table);
        for (final row in rows) {
          await txn.insert(table, row);
        }
      });
}
