import 'package:duas_fms_mobile/core/module_id.dart';
import 'package:duas_fms_mobile/integration/app_modules.dart';
import 'package:duas_fms_mobile/models/flight_log.dart';
import 'package:duas_fms_mobile/models/mission_flight.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';
import '../support/legacy_fixture.dart';
import '../support/test_opener.dart';

const planningFile = 'fms_planning.db';
const flightFile = 'fms_flight.db';
const maintenanceFile = 'fms_maintenance.db';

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

  /// Closes the app and starts it again with [broken] files failing to open.
  Future<void> restart({Set<String> broken = const {}}) async {
    await app.close();
    opener.broken
      ..clear()
      ..addAll(broken);
    app = buildModules(opener);
    await app.open();
  }

  /// Overwrites a closed database with rubbish and starts the app again.
  Future<void> restartDamaged(String file) async {
    await app.close();
    await opener.file(file).writeAsString('damaged');
    app = buildModules(opener);
    await app.open();
  }

  Future<int> createMission([String ref = 'UAS-2026-001']) =>
      app.planning.createMission(mission(ref: ref), [crew('Ana')]);

  FlightLog log(int missionId) => FlightLog(
        missionId: missionId,
        dateTime: '2026-01-10T08:00',
        location: 'Davao',
        platformType: 'multi-rotor',
        model: 'M350',
        missionType: 'Survey',
        rpic: 'Ana',
        vo: '',
        tech: '',
      );

  test('a mission planned in one module can be flown in the other', () async {
    final id = await createMission();
    final copy = (await app.flight.getMission(id))!;
    expect(copy.title, 'Survey UAS-2026-001');
    expect(copy.crew.single.name, 'Ana');
  });

  test('progress shows up in the planning list', () async {
    final id = await createMission();
    final m = (await app.flight.getMission(id))!..hasPreflightComplete = true;
    await app.flight.saveProgress(m);
    expect((await app.planning.getMission(id))!.hasPreflightComplete, isTrue);
  });

  test('a stale object cannot undo the other module\'s work', () async {
    final id = await createMission();
    final stale = (await app.missions.getMission(id))!;
    await app.planning.savePlan(
        (await app.planning.getMission(id))!..hasHiraComplete = true);

    await app.flight.saveProgress(stale..hasEquipmentComplete = true);

    final m = (await app.missions.getMission(id))!;
    expect(m.hasHiraComplete, isTrue);
    expect(m.hasEquipmentComplete, isTrue);
  });

  group('Flight Planning down', () {
    test('crews still see, fly and log the mission; planning catches up',
        () async {
      final id = await createMission();
      await restart(broken: {planningFile});
      expect(app.unavailable, [ModuleId.planning]);

      expect((await app.missions.getMissionsForUser('Ana', false)).single.id,
          id);
      await app.flight.insertMissionFlight(MissionFlight(
          missionId: id, flightNum: 1, takeoffTime: '08:00'));
      await app.flight.insertFlightLog(log(id));
      final m = (await app.missions.getMission(id))!
        ..hasFlightlogComplete = true
        ..status = 'completed'
        ..duration = 42;
      await app.flight.saveProgress(m);

      opener.broken.clear();
      expect(await app.retry(ModuleId.planning), isTrue);

      final caughtUp = (await app.planning.getMission(id))!;
      expect(caughtUp.status, 'completed');
      expect(caughtUp.duration, 42);
      expect(caughtUp.hasFlightlogComplete, isTrue);
      expect(await app.flight.missions.pendingCopies(), isEmpty);
    });

    test('progress survives a restart before planning returns', () async {
      final id = await createMission();
      await restart(broken: {planningFile});
      await app.flight.saveProgress(
          (await app.flight.getMission(id))!..hasFitToFlyComplete = true);

      await restart();

      expect((await app.planning.getMission(id))!.hasFitToFlyComplete, isTrue);
    });

    test('starting fresh brings the missions back, with new ids kept apart',
        () async {
      final id = await createMission();
      await restartDamaged(planningFile);

      expect(await app.startFresh(ModuleId.planning), isTrue);

      final restored = (await app.planning.getMission(id))!;
      expect(restored.title, 'Survey UAS-2026-001');
      expect(restored.crew.single.name, 'Ana');
      expect(await createMission('UAS-2026-002'), greaterThan(1700000000));
    });
  });

  group('Flight down', () {
    test('planning carries on and Flight catches up', () async {
      final first = await createMission();
      await restart(broken: {flightFile});

      final second = await createMission('UAS-2026-002');
      await app.planning.savePlan(
          (await app.planning.getMission(first))!..title = 'Renamed');
      expect((await app.missions.getMission(first))!.title, 'Renamed');

      opener.broken.clear();
      await app.retry(ModuleId.flight);

      expect((await app.flight.getMission(first))!.title, 'Renamed');
      expect((await app.flight.getMission(second))!.crew.single.name, 'Ana');
    });
  });

  group('Maintenance down', () {
    late int aircraftId;
    late int batteryId;
    setUp(() async {
      aircraftId = await app.maintenance.insertAircraft(aircraft());
      batteryId = await app.maintenance.insertEquipment(battery('BAT-001'));
    });

    test('planning and flying still have the fleet', () async {
      final id = await createMission();
      await restart(broken: {maintenanceFile});

      expect((await app.fleet.getAircraft()).single.name, 'M350');
      expect((await app.planning.getAircraft()).single.id, aircraftId);
      expect((await app.flight.getAircraft(aircraftId))!.batteriesNeeded, 2);
      await app.flight.saveMissionEquipment(id, [
        {'equipment_id': batteryId}
      ]);
      expect(
          (await app.flight.getMissionEquipment(id)).single['equipment_code'],
          'BAT-001');
    });

    test('an emptied database is refilled, not copied over the others',
        () async {
      await restartDamaged(maintenanceFile);
      expect(await app.startFresh(ModuleId.maintenance), isTrue);

      expect((await app.maintenance.getAircraft()).single.id, aircraftId);
      expect((await app.maintenance.getEquipment()).single['id'], batteryId);
      expect(await app.flight.getEquipment(), hasLength(1));
    });

    test('refilling waits for Flight when both are down', () async {
      await app.close();
      await opener.file(maintenanceFile).writeAsString('damaged');
      opener.broken.add(flightFile);
      app = buildModules(opener);
      await app.open();
      await app.startFresh(ModuleId.maintenance);
      await app.maintenance.insertAircraft(aircraft(name: 'New', serial: 'N'));

      opener.broken.clear();
      await app.retry(ModuleId.flight);

      expect((await app.maintenance.getAircraft()).map((a) => a.name),
          unorderedEquals(['M350', 'New']));
      expect(await app.planning.getAircraft(), hasLength(2));
    });

    test('a deleted aircraft disappears from the copies', () async {
      await app.maintenance.deleteAircraft(aircraftId);
      expect(await app.planning.getAircraft(), isEmpty);
      expect(await app.flight.getAircraft(aircraftId), isNull);
    });
  });

  test('cancelled on one side and completed on the other settles', () async {
    final id = await createMission();
    await restart(broken: {flightFile});
    await app.planning.savePlan(
        (await app.planning.getMission(id))!..status = 'cancelled');
    await restart(broken: {planningFile});
    await app.flight.saveProgress(
        (await app.flight.getMission(id))!..status = 'completed');

    await restart();

    expect((await app.planning.getMission(id))!.status, 'completed');
    expect((await app.flight.getMission(id))!.status, 'completed');
  });

  test('asking for a mission with everything down is an error, not "none"',
      () async {
    await restart(broken: {planningFile, flightFile});
    await expectLater(app.missions.getMission(1),
        throwsA(isA<ModuleUnavailableException>()));
  });

  group('upgrading from the single database', () {
    setUp(() async {
      await app.close();
      for (final f in [planningFile, flightFile, maintenanceFile, 'fms_core.db']) {
        await opener.file(f).delete();
      }
      await writeLegacyDatabase(opener);
    });

    test('every record arrives in its module under the same id', () async {
      app = buildModules(opener);
      await app.open();

      expect(app.unavailable, isEmpty);
      final m = (await app.missions.getMission(7))!;
      expect(m.missionId, 'UAS-2025-007');
      expect(m.status, 'in_progress');
      expect(m.hasHiraComplete, isTrue);
      expect(m.hasPreflightComplete, isTrue);
      expect(m.crew.single.name, 'Reyes');
      expect((await app.planning.getHiraRows(7)).single.hazard, 'Wires');
      expect((await app.planning.getFlightPlan(7))!.areaOfOperation, 'NLEX');
      expect(await app.flight.getChecklistItems(7, 'preflight'), hasLength(1));
      expect(await app.flight.getMissionIncidents(7), hasLength(1));
      expect((await app.maintenance.getAircraft()).single.id, 3);
      expect(await app.maintenance.getMaintenanceLogs(), hasLength(1));
      expect(await app.maintenance.getBatteryLogs(), hasLength(1));
      expect(opener.file('uas_fms.db').existsSync(), isTrue);
    });

    test('ids of deleted records are not handed out again', () async {
      app = buildModules(opener);
      await app.open();
      expect(await app.maintenance.insertAircraft(aircraft()), 10);
    });

    test('one module failing to import does not stop the others', () async {
      opener.broken.add(maintenanceFile);
      app = buildModules(opener);
      await app.open();
      expect(app.unavailable, [ModuleId.maintenance]);
      expect(await app.missions.getMissions(), hasLength(1));

      opener.broken.clear();
      await app.retry(ModuleId.maintenance);
      expect((await app.maintenance.getAircraft()).single.id, 3);
    });

    test('an unreadable old database can be skipped and stays on the device',
        () async {
      await opener.file('uas_fms.db').writeAsString('damaged');
      app = buildModules(opener);
      await app.open();
      expect(app.unavailable, ModuleId.values);

      for (final id in ModuleId.values) {
        expect(await app.startFresh(id), isTrue);
      }
      await restart();
      expect(app.unavailable, isEmpty);
      expect(opener.file('uas_fms.db').readAsStringSync(), 'damaged');
    });
  });
}
