import 'package:duas_fms_mobile/core/module_id.dart';
import 'package:duas_fms_mobile/core/sync/cloud_api.dart';
import 'package:duas_fms_mobile/integration/app_modules.dart';
import 'package:duas_fms_mobile/models/aircraft.dart';
import 'package:duas_fms_mobile/models/checklist_item.dart';
import 'package:duas_fms_mobile/models/flight_log.dart';
import 'package:duas_fms_mobile/models/hira_row.dart';
import 'package:duas_fms_mobile/services/sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_cloud.dart';
import '../support/fixtures.dart';
import '../support/test_opener.dart';

void main() {
  late TestOpener opener;
  late AppModules app;
  late FakeCloud cloud;

  setUp(() async {
    opener = await TestOpener.create();
    app = buildModules(opener);
    await app.open();
    cloud = FakeCloud();
  });
  tearDown(() async {
    await app.close();
    await opener.dispose();
  });

  Future<SyncResult> sync() => SyncService.syncModules(app, cloud,
      const SyncAccount(organizationId: 'org', userId: 'user'));

  Future<void> restart({Set<String> broken = const {}}) async {
    await app.close();
    opener.broken
      ..clear()
      ..addAll(broken);
    app = buildModules(opener);
    await app.open();
  }

  Future<int> createMission() =>
      app.planning.createMission(mission(), [crew('Ana')]);

  Map<String, dynamic> maintenanceLog(int aircraftId) => {
        'aircraft_id': aircraftId,
        'maintenance_date': '2026-01-01',
        'parts_replaced': 'Two props',
        'photo_paths': '["/data/a.jpg"]',
        'created_at': '2026-01-01',
        'is_synced': 0,
      };

  test('uploads everything once, linked to the right aircraft', () async {
    final craft = await app.maintenance.insertAircraft(aircraft());
    final pack = await app.maintenance.insertEquipment(battery('BAT-001'));
    await app.maintenance.insertMaintenanceLog(maintenanceLog(craft));
    await app.maintenance.insertBatteryLog({
      'battery_id': 'BAT-001', 'aircraft_id': craft, 'equipment_id': pack,
      'log_date': '2026-01-01', 'created_at': '2026-01-01', 'is_synced': 0,
    });
    final id = await createMission();
    await app.flight.saveMissionEquipment(id, [
      {'equipment_id': pack}
    ]);
    await app.flight.insertIncidentReport({
      'mission_id': id, 'aircraft_id': craft, 'incident_date': '2026-01-01',
      'incident_type': 'Fly-Away', 'reported_to_caap': 1,
      'photo_paths': '["/data/b.jpg"]',
      'created_at': '2026-01-01', 'is_synced': 0,
    });
    expect(await SyncService.unsyncedCount(app), 6);

    expect((await sync()).isComplete, isTrue);
    expect(await SyncService.unsyncedCount(app), 0);

    final craftId = cloud.rows('aircraft').single['id'];
    final packId = cloud.rows('equipment').single['id'];
    final missionId = cloud.rows('missions').single['id'];
    final log = cloud.rows('maintenance_logs').single;
    expect(log['aircraft_id'], craftId);
    expect(log['parts_replaced'], ['Two props']);
    expect(log['photo_paths'], '["org/maintenance/photo.jpg"]');
    expect(cloud.rows('battery_logs').single['aircraft_id'], craftId);
    expect(cloud.rows('battery_logs').single['equipment_id'], packId);
    expect(cloud.rows('mission_equipment').single['equipment_id'], packId);
    final incident = cloud.rows('incident_reports').single;
    expect(incident['mission_id'], missionId);
    expect(incident['aircraft_id'], craftId);
    expect(incident['incident_type'], ['Fly-Away']);
    expect(incident['photo_paths'], '["org/incidents/photo.jpg"]');

    await sync();
    expect(cloud.rows('maintenance_logs'), hasLength(1));
    expect(cloud.rows('missions'), hasLength(1));
  });

  test('an edited aircraft updates its cloud row', () async {
    await app.maintenance.insertAircraft(aircraft());
    await sync();
    final a = (await app.maintenance.getAircraft()).single;
    await app.maintenance.updateAircraft(Aircraft.fromMap({...a.toMap(), 'name': 'Renamed'}));
    expect((await sync()).isComplete, isTrue);
    expect(cloud.rows('aircraft').single['name'], 'Renamed');
  });

  test('one module failing does not stop the others', () async {
    await app.maintenance.insertAircraft(aircraft());
    await createMission();
    cloud.failing.add('aircraft');
    final result = await sync();
    expect(result.incomplete, [ModuleId.maintenance]);
    expect(cloud.rows('missions'), hasLength(1));
  });

  test('a log waits until its aircraft is in the cloud', () async {
    final craft = await app.maintenance.insertAircraft(aircraft());
    await app.maintenance.insertMaintenanceLog(maintenanceLog(craft));
    cloud.failing.add('aircraft');
    await sync();
    expect(cloud.rows('maintenance_logs'), isEmpty);
    cloud.failing.clear();
    await sync();
    expect(cloud.rows('maintenance_logs').single['aircraft_id'], isNotNull);
  });

  test('a log for an aircraft without a serial number goes unlinked', () async {
    final craft = await app.maintenance.insertAircraft(aircraft(serial: ''));
    await app.maintenance.insertMaintenanceLog(maintenanceLog(craft));
    await sync();
    expect(cloud.rows('maintenance_logs').single['aircraft_id'], isNull);
  });

  test("flight log photos go in the organization's own folder", () async {
    final id = await createMission();
    await app.flight.insertFlightLog(FlightLog(
      missionId: id,
      dateTime: '2026-01-10T08:00',
      location: 'Davao',
      platformType: 'multi-rotor',
      model: 'M350',
      missionType: 'Survey',
      rpic: 'Ana',
      vo: '',
      tech: '',
      photoPaths: ['/data/c.jpg'],
    ));
    expect((await sync()).isComplete, isTrue);
    expect(cloud.rows('flight_logs').single['photo_paths'],
        '["org/flight-logs/photo.jpg"]');
  });

  test('a log is kept back until its photos upload', () async {
    final craft = await app.maintenance.insertAircraft(aircraft());
    await app.maintenance.insertMaintenanceLog(maintenanceLog(craft));
    cloud.photosFail = true;
    expect((await sync()).incomplete, [ModuleId.maintenance]);
    expect(cloud.rows('maintenance_logs'), isEmpty);
  });

  test('flight uploads a mission planning cannot, and planning fits in later',
      () async {
    final id = await createMission();
    await restart(broken: {'fms_planning.db'});
    await app.flight.saveProgress((await app.flight.getMission(id))!
      ..status = 'completed'
      ..duration = 30);
    expect((await sync()).incomplete, [ModuleId.planning]);
    expect(cloud.rows('missions').single['status'], 'completed');
    expect(cloud.rows('missions').single['title'], 'Survey UAS-2026-001');
    expect(cloud.rows('mission_crew'), hasLength(1));

    await restart();
    expect((await sync()).isComplete, isTrue);
    final row = cloud.rows('missions').single;
    expect(row['status'], 'completed');
    expect(row['duration'], 30);
  });

  test('replanning keeps the flight progress and the CRP decision', () async {
    final id = await createMission();
    await app.flight.saveProgress(
        (await app.flight.getMission(id))!..hasPreflightComplete = true);
    await sync();
    cloud.rows('missions').single['crp_concurrence_status'] = 'approved';

    await app.planning
        .savePlan((await app.planning.getMission(id))!..title = 'New title');
    await sync();

    final row = cloud.rows('missions').single;
    expect(row['title'], 'New title');
    expect(row['has_preflight_complete'], isTrue);
    expect(row['crp_concurrence_status'], 'approved');
  });

  test('an edit made during an upload is sent the next time', () async {
    final id = await createMission();
    cloud.duringUpsert = () async => app.planning
        .savePlan((await app.planning.getMission(id))!..title = 'Changed');
    await sync();
    expect(await app.missions.unsyncedCount(), 1);
    await sync();
    expect(cloud.rows('missions').single['title'], 'Changed');
    expect(await app.missions.unsyncedCount(), 0);
  });

  test('starting a module fresh never erases its records in the cloud',
      () async {
    final id = await createMission();
    await app.planning
        .saveHiraRows(id, [
      HiraRow(missionId: id, hazard: 'Wires', likelihood: 2, impact: 3,
          mitigation: 'Spotter', residualRisk: 2),
    ]);
    await app.flight.saveChecklistItems([
      ChecklistItem(missionId: id, checklistType: 'preflight', section: 'A',
          itemIndex: 0, itemText: 'Props', status: 1),
    ]);
    await sync();
    await app.close();
    for (final file in ['fms_planning.db', 'fms_flight.db']) {
      await opener.file(file).writeAsString('damaged');
      app = buildModules(opener);
      await app.open();
      await app.startFresh(app.unavailable.single);
      await app.planning
          .savePlan((await app.planning.getMission(id))!..title = file);
      await app.flight.saveProgress((await app.flight.getMission(id))!);
      expect((await sync()).isComplete, isTrue);
      await app.close();
    }
    app = buildModules(opener);
    await app.open();
    expect(cloud.rows('missions').single['title'], 'fms_flight.db');
    expect(cloud.rows('hira_rows'), hasLength(1));
    expect(cloud.rows('checklist_items'), hasLength(1));
  });
}
