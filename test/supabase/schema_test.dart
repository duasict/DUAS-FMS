import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a new database gets the same access rules as a migrated one', () {
    final schema = File('supabase/schema.sql').readAsStringSync();
    final rules =
        File('supabase/migrations/20261223000000_lock_profile_access.sql')
            .readAsStringSync();
    expect(schema, contains(rules));
  });
}
