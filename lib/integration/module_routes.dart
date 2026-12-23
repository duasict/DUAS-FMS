import 'package:flutter/widgets.dart';

import '../core/module_id.dart';
import '../models/mission.dart';
import '../modules/maintenance/screens/aircraft_screen.dart';
import '../modules/maintenance/screens/battery_history_screen.dart';
import '../modules/flight/screens/inflight_checklist_screen.dart';
import '../modules/flight/screens/postflight_checklist_screen.dart';
import '../modules/flight/screens/preflight_checklist_screen.dart';
import '../modules/planning/screens/document_submission_screen.dart';
import '../modules/flight/screens/equipment_checklist_screen.dart';
import '../modules/maintenance/screens/equipment_locker_screen.dart';
import '../modules/flight/screens/fit_to_fly_screen.dart';
import '../modules/flight/screens/flight_log_screen.dart';
import '../modules/planning/screens/flight_planning_screen.dart';
import '../modules/planning/screens/hira_screen.dart';
import '../modules/flight/screens/incident_history_screen.dart';
import '../modules/maintenance/screens/maintenance_history_screen.dart';
import '../modules/planning/screens/mission_approval_screen.dart';
import '../screens/mission_details/mission_details_screen.dart';
import '../modules/planning/screens/mission_create_screen.dart';
import '../modules/planning/screens/mission_edit_screen.dart';
import 'module_gate.dart';

/// Every way into a module from outside it. Modules use this to reach each
/// other, so that none of them has to import another.
abstract final class ModuleRoutes {
  static Widget missionDetails(int missionId) =>
      MissionDetailsScreen(missionId: missionId);

  static Widget documents({required int missionId, required String missionTitle}) =>
      ModuleGate(module: ModuleId.planning, child: DocumentSubmissionScreen(missionId: missionId, missionTitle: missionTitle));

  static Widget flightPlan({required int missionId, required String missionTitle}) =>
      ModuleGate(module: ModuleId.planning, child: FlightPlanningScreen(missionId: missionId, missionTitle: missionTitle));

  static Widget hira({required int missionId, required String missionTitle}) =>
      ModuleGate(module: ModuleId.planning, child: HiraScreen(missionId: missionId, missionTitle: missionTitle));

  static Widget approval({required int missionId}) =>
      ModuleGate(module: ModuleId.planning, child: MissionApprovalScreen(missionId: missionId));

  static Widget createMission() =>
      ModuleGate(module: ModuleId.planning, child: const MissionCreateScreen());

  static Widget editMission({required Mission mission}) =>
      ModuleGate(module: ModuleId.planning, child: MissionEditScreen(mission: mission));

  static Widget equipmentChecklist({required int missionId, required String missionTitle}) =>
      ModuleGate(module: ModuleId.flight, child: EquipmentChecklistScreen(missionId: missionId, missionTitle: missionTitle));

  static Widget fitToFly({required int missionId, required String missionTitle}) =>
      ModuleGate(module: ModuleId.flight, child: FitToFlyScreen(missionId: missionId, missionTitle: missionTitle));

  static Widget preflight({required int missionId, required String missionTitle, int flightNum = 1}) =>
      ModuleGate(module: ModuleId.flight, child: PreflightChecklistScreen(missionId: missionId, missionTitle: missionTitle, flightNum: flightNum));

  static Widget inflight({required int missionId, required String missionTitle, int flightNum = 1}) =>
      ModuleGate(module: ModuleId.flight, child: InflightChecklistScreen(missionId: missionId, missionTitle: missionTitle, flightNum: flightNum));

  static Widget postflight({required int missionId, required String missionTitle, int flightNum = 1}) =>
      ModuleGate(module: ModuleId.flight, child: PostflightChecklistScreen(missionId: missionId, missionTitle: missionTitle, flightNum: flightNum));

  static Widget flightLog({required int missionId, required String missionTitle}) =>
      ModuleGate(module: ModuleId.flight, child: FlightLogScreen(missionId: missionId, missionTitle: missionTitle));

  static Widget incidents() =>
      ModuleGate(module: ModuleId.flight, child: const IncidentHistoryScreen());

  static Widget aircraft() =>
      ModuleGate(module: ModuleId.maintenance, child: const AircraftScreen());

  static Widget maintenanceLogs() =>
      ModuleGate(module: ModuleId.maintenance, child: const MaintenanceHistoryScreen());

  static Widget batteryLogs() =>
      ModuleGate(module: ModuleId.maintenance, child: const BatteryHistoryScreen());

  static Widget equipmentLocker() =>
      ModuleGate(module: ModuleId.maintenance, child: const EquipmentLockerScreen());
}
