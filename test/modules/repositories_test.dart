import 'package:duas_fms_mobile/integration/app_modules.dart';
import 'package:duas_fms_mobile/models/checklist_item.dart';
import 'package:duas_fms_mobile/models/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';
import '../support/test_opener.dart';

void main() {
  late TestOpener opener;
  late AppModules app;

  setUp(() async {
    opener = await TestOpener.create();
    app = buildModules(opener);
    await app.open();
  });
  tearDown(() async {
    await app.close();
    await opener.dispose();
  });

  group('maintenance', () {
    test('equipment codes continue per type', () async {
      await app.maintenance.insertEquipment(battery('BAT-007'));
      expect(await app.maintenance.generateEquipmentCode('battery'), 'BAT-008');
      expect(await app.maintenance.generateEquipmentCode('charger'), 'CHG-001');
    });

    test('new aircraft join the signed-in organization', () async {
      await app.core
          .saveUserProfile(const UserProfile(name: 'A', organizationId: 'org'));
      await app.maintenance.insertAircraft(aircraft());
      expect((await app.maintenance.getAircraft()).single.organizationId, 'org');
    });

    test('battery logs: cycle count and latest entry', () async {
      for (final day in ['2026-01-02', '2026-01-05', '2026-01-03']) {
        await app.maintenance.insertBatteryLog({
          'battery_id': 'BAT-001', 'aircraft_id': 1, 'log_date': day,
          'created_at': day,
        });
      }
      expect(await app.maintenance.getBatteryLogCycleCount('BAT-001'), 3);
      expect((await app.maintenance.getLatestBatteryLog(1))!['log_date'],
          '2026-01-05');
      expect(await app.maintenance.getLatestBatteryLog(2), isNull);
    });
  });

  group('planning', () {
    test('missions are numbered per prefix and year', () async {
      await app.planning.createMission(mission(ref: 'UAS-2026-001'), []);
      expect(await app.planning.nextMissionIdFor('UAS', 2026), 'UAS-2026-002');
      expect(await app.planning.nextMissionIdFor('UAS', 2027), 'UAS-2027-001');
    });

    test('crew see their own missions, active ones first, in pages', () async {
      final done = await app.planning.createMission(
          mission(ref: 'A', date: '2026-01-01'), [crew('Ana')]);
      final next = await app.planning.createMission(
          mission(ref: 'B', date: '2026-02-01'),
          [crew('ANA CRUZ', userId: 'u1'), crew('Ana')]);
      await app.planning.createMission(mission(ref: 'C'), [crew('Ben')]);
      await app.planning.savePlan(
          (await app.planning.getMission(done))!..status = 'cancelled');

      final mine =
          await app.missions.getMissionsForUser('Ana', false, userId: 'u1');
      expect(mine.map((m) => m.id), [next, done]);
      expect(await app.missions.getMissionsForUser('Ana', true), hasLength(3));
      expect(
          (await app.missions
                  .getMissionsForUser('Ana', false, limit: 1, offset: 1))
              .single
              .id,
          done);
    });

    test('editing a synced mission queues it for upload again', () async {
      final id = await app.planning.createMission(mission(), []);
      for (final table in [app.planning.missions, app.flight.missions]) {
        await table.beginUpload(id);
        await table.finishUpload(id);
      }
      expect(await app.missions.unsyncedCount(), 0);

      await app.planning
          .savePlan((await app.planning.getMission(id))!..title = 'New');
      expect(await app.missions.unsyncedCount(), 1);
    });
  });

  group('flight', () {
    test('equipment and battery slots are saved the way the screens send them',
        () async {
      final id = await app.planning.createMission(mission(), []);
      final item = await app.maintenance.insertEquipment(battery('BAT-001'));
      await app.flight.saveMissionEquipment(id, [
        {'equipment_id': item}
      ]);
      await app.flight.saveFitToFlyBatteries(id, [
        {'slot_index': 0, 'equipment_id': item, 'battery_label': ''},
        {'slot_index': 1, 'equipment_id': null, 'battery_label': ''},
      ]);
      expect(await app.flight.getMissionEquipment(id), hasLength(1));
      expect(await app.flight.getFitToFlyBatteries(id), hasLength(2));
    });

    test('unanswered checklist items are counted per checklist', () async {
      ChecklistItem item(String type, int status) => ChecklistItem(
          missionId: 1, checklistType: type, section: 'A', itemIndex: 0,
          itemText: 'x', status: status);
      await app.flight.saveChecklistItems(
          [item('preflight', 0), item('preflight', 1), item('inflight', 1)]);
      expect(await app.flight.getUncheckedChecklistGaps(1), {'preflight': 1});
    });
  });
}
