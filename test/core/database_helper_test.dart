import 'package:duas_fms_mobile/database/database_helper.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_opener.dart';

void main() {
  test('a database that cannot be read is kept, not deleted', () async {
    final opener = await TestOpener.create();
    addTearDown(opener.dispose);
    final file = opener.file('uas_fms.db');
    await file.writeAsString('not a database, but the only copy we have');

    await expectLater(DatabaseHelper.withOpener(opener).database, throwsA(anything));

    expect(await file.readAsString(), startsWith('not a database'));
    expect(opener.writableOpens, isEmpty,
        reason: 'opening a damaged file for writing erases it on Android');
  });
}
