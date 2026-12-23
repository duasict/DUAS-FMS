import 'package:flutter/foundation.dart';

import '../core/data/fleet_copy.dart';
import '../core/module_id.dart';
import '../models/aircraft.dart';
import '../modules/flight/data/flight_repository.dart';
import '../modules/maintenance/data/maintenance_repository.dart';
import '../modules/planning/data/planning_repository.dart';

/// Keeps the other modules' copies of the aircraft and equipment up to date.
class FleetStore {
  FleetStore(this._planning, this._flight, this._maintenance) {
    _maintenance.onFleetChanged = shareFleet;
  }

  final PlanningRepository _planning;
  final FlightRepository _flight;
  final MaintenanceRepository _maintenance;

  /// The aircraft, from a copy when Maintenance is unavailable.
  Future<List<Aircraft>> getAircraft() async {
    try {
      return await _maintenance.getAircraft();
    } on ModuleUnavailableException {
      try {
        return await _planning.getAircraft();
      } on ModuleUnavailableException {
        return (await _flight.aircraftCopy.all())
            .map(Aircraft.fromMap)
            .toList();
      }
    }
  }

  /// Refreshes the copies. A module that is down catches up on [reconcile].
  Future<void> shareFleet() async {
    try {
      // An emptied Maintenance database must not wipe the copies that are
      // needed to refill it.
      if (await _maintenance.db.needsRestore()) return;
      final aircraft = await _maintenance.aircraftRows();
      final equipment = await _maintenance.getEquipment();
      await _replace(_planning.aircraftCopy, aircraft);
      await _replace(_flight.aircraftCopy, aircraft);
      await _replace(_flight.equipmentCopy, equipment);
    } on ModuleUnavailableException {
      // The copies stay as they are.
    }
  }

  static Future<void> _replace(
      FleetCopy copy, List<Map<String, dynamic>> rows) async {
    try {
      await copy.replaceAll(rows);
    } catch (e) {
      debugPrint('[fleet] ${copy.table} will be refreshed later: $e');
    }
  }

  Future<void> reconcile() async {
    try {
      if (await _maintenance.db.needsRestore()) {
        // Only Flight holds the equipment, so wait for it.
        final equipment = await _flight.equipmentCopy.all();
        var aircraft = await _flight.aircraftCopy.all();
        if (aircraft.isEmpty) aircraft = await _planning.aircraftCopy.all();
        await _maintenance.restoreFleet(
            aircraft: aircraft, equipment: equipment);
      }
    } on ModuleUnavailableException {
      return;
    }
    await shareFleet();
  }
}
