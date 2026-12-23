import 'package:duas_fms_mobile/integration/app_modules.dart';
import 'package:duas_fms_mobile/models/aircraft.dart';
import 'package:duas_fms_mobile/models/crew_member.dart';
import 'package:duas_fms_mobile/models/mission.dart';

import 'memory_mirror.dart';
import 'test_opener.dart';

AppModules buildModules(TestOpener opener, [MemoryProfileMirror? mirror]) =>
    AppModules(opener: opener, mirror: mirror ?? MemoryProfileMirror());

Mission mission({String ref = 'UAS-2026-001', String date = '2026-01-10'}) =>
    Mission(
      missionId: ref,
      title: 'Survey $ref',
      status: 'planning',
      date: date,
      timeStr: '07:00',
      location: 'Davao',
      environment: 'Rural',
      objective: 'Map',
      aircraftId: 1,
      aircraftName: 'M350',
      aircraftType: 'multi-rotor',
      createdAt: '2026-01-01T00:00:00',
    );

CrewMember crew(String name, {String role = 'rpic', String? userId}) =>
    CrewMember(name: name, role: role, userId: userId);

Aircraft aircraft({String name = 'M350', String serial = 'SN-1'}) => Aircraft(
      name: name,
      type: 'multi-rotor',
      model: name,
      serialNumber: serial,
      mtow: 6.5,
      status: 'serviceable',
      batteriesNeeded: 2,
    );

Map<String, dynamic> battery(String code) => {
      'equipment_code': code,
      'name': 'TB65',
      'type': 'battery',
      'created_at': '2026-01-01',
      'is_synced': 0,
    };
