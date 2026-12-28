import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a new database gets the same access rules as a migrated one', () {
    final schema = File('supabase/schema.sql').readAsStringSync();
    final migrations = [
      '20261223000000_lock_profile_access.sql',
      '20261228000000_lock_files_and_approvals.sql',
    ];
    for (final name in migrations) {
      final rules = File('supabase/migrations/$name').readAsStringSync();
      expect(schema, contains(rules), reason: name);
    }
  });
}
