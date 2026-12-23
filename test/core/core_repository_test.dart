import 'dart:io';

import 'package:duas_fms_mobile/core/data/core_repository.dart';
import 'package:duas_fms_mobile/core/legacy/legacy_database.dart';
import 'package:duas_fms_mobile/core/module_id.dart';
import 'package:duas_fms_mobile/models/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/legacy_fixture.dart';
import '../support/memory_mirror.dart';
import '../support/test_opener.dart';

void main() {
  late TestOpener opener;
  late MemoryProfileMirror mirror;

  setUp(() async {
    opener = await TestOpener.create();
    mirror = MemoryProfileMirror();
  });
  tearDown(() => opener.dispose());

  CoreRepository build() => CoreRepository(
      opener: opener, legacy: LegacyDatabase(opener), mirror: mirror);

  test('imports the profile and alerts from the old database', () async {
    await writeLegacyDatabase(opener);
    final core = build();

    expect((await core.getUserProfile())!.name, 'Reyes');
    expect((await core.getAlerts()).single.title, 'T');
    expect(opener.file('uas_fms.db').existsSync(), isTrue);
  });

  test('imports once: later starts do not duplicate records', () async {
    await writeLegacyDatabase(opener);
    final first = build();
    await first.getAlerts();
    await first.db.close();

    expect(await build().getAlerts(), hasLength(1));
  });

  test('an old database that will not open can be retried later', () async {
    await writeLegacyDatabase(opener);
    opener.broken.add('uas_fms.db');
    final core = build();

    expect(await core.db.tryOpen(), isFalse);
    expect(core.db.status.value, ModuleStatus.unavailable);
    await expectLater(
        core.getAlerts(), throwsA(isA<ModuleUnavailableException>()));

    opener.broken.clear();
    expect(await core.db.retry(), isTrue);
    expect(await core.getAlerts(), hasLength(1));
  });

  test('starting fresh keeps the damaged file', () async {
    final file = opener.file('fms_core.db');
    await file.writeAsString('damaged but precious');
    final core = build();
    expect(await core.db.tryOpen(), isFalse);

    expect(await core.db.startFresh(), isTrue);

    expect(await core.getAlerts(), isEmpty);
    final kept = opener.dir
        .listSync()
        .whereType<File>()
        .singleWhere((f) => f.path.contains('.damaged-'));
    expect(kept.readAsStringSync(), 'damaged but precious');
  });

  test('starting fresh never reuses ids', () async {
    await opener.file('fms_core.db').writeAsString('damaged');
    final core = build();
    await core.db.tryOpen();
    await core.db.startFresh();

    final id = await core.upsertConcurrenceAlert(
        missionRef: 'UAS-1', missionTitle: 'One');
    expect(id, greaterThan(1700000000));
  });

  group('the profile survives a broken core database', () {
    test('reads and saves use the mirror, then catch up', () async {
      final core = build();
      await core.saveUserProfile(const UserProfile(name: 'Ana', role: 'crp'));
      await core.db.close();

      opener.broken.add('fms_core.db');
      final broken = build();
      expect((await broken.getUserProfile())!.name, 'Ana');
      await broken.saveUserProfile(
          const UserProfile(name: 'Ana Cruz', role: 'crp'));

      opener.broken.clear();
      expect(await broken.db.retry(), isTrue);
      expect((await broken.getUserProfile())!.name, 'Ana Cruz');
      final rows = await (await broken.db.database).query('user_profile');
      expect(rows.single['name'], 'Ana Cruz');
    });

    test('is put back after starting fresh', () async {
      mirror.value = const UserProfile(name: 'Ana').toMap();
      await opener.file('fms_core.db').writeAsString('damaged');
      final core = build();
      await core.db.tryOpen();
      await core.db.startFresh();

      expect((await core.getUserProfile())!.name, 'Ana');
      expect(await core.db.needsRestore(), isFalse);
    });
  });

  test('a concurrence alert is only added once while pending', () async {
    final core = build();
    Future<int> add() => core.upsertConcurrenceAlert(
        missionRef: 'UAS-1', missionTitle: 'One');
    expect(await add(), isPositive);
    expect(await add(), -1);
  });

  test('only a verified, unexpired pilot is eligible', () async {
    final core = build();
    await core.saveUserProfile(const UserProfile(
        name: 'A', role: 'pic', licenseVerified: true,
        licenseExpiryDate: '2001-01-01'));
    expect(await core.getEligiblePilots(), isEmpty);
    await core.saveUserProfile(const UserProfile(
        name: 'A', role: 'pic', licenseVerified: true,
        licenseExpiryDate: '2999-01-01'));
    expect(await core.getEligiblePilots(), hasLength(1));
  });
}
