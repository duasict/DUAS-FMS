import 'package:flutter/foundation.dart';

import '../core/data/mission_table.dart';
import '../core/module_id.dart';
import '../models/mission.dart';
import '../modules/flight/data/flight_repository.dart';
import '../modules/planning/data/planning_repository.dart';

/// Missions as the whole app sees them.
///
/// Reads combine Flight Planning's side of a mission with Flight's, or make do
/// with whichever is available. Writes always go to the owning module; this
/// class then passes the result on to the other one.
class MissionStore {
  MissionStore(this._planning, this._flight) {
    _planning.onMissionChanged = _sharePlan;
    _flight.onMissionChanged = _shareProgress;
  }

  final PlanningRepository _planning;
  final FlightRepository _flight;

  // ── Reading ───────────────────────────────────────────────────────────────

  Future<Mission?> getMission(int id) async {
    final plan = await _orNull(() => _planning.missions.getRow(id));
    final progress = await _orNull(() => _flight.missions.getRow(id));
    if (plan == null && progress == null) {
      // Tell "no such mission" apart from "cannot look".
      await _any((table) => table.ids());
      return null;
    }
    final row = {...?progress, ...?plan};
    if (plan != null && progress != null) {
      for (final column in MissionTable.progressColumns) {
        row[column] = progress[column];
      }
      row['status'] = MissionTable.mergeStatus(
          plan['status'] as String, progress['status'] as String);
    }
    return Mission.fromMap(row)
      ..crew = await (plan != null ? _planning.missions : _flight.missions)
          .getCrew(id);
  }

  Future<List<Mission>> getMissions() => _any((table) => table.getMissions());

  Future<List<Mission>> getMissionsForUser(
    String userName,
    bool isCrp, {
    String userId = '',
    int limit = -1,
    int offset = 0,
  }) =>
      _any((table) => table.getMissionsForUser(userName, isCrp,
          userId: userId, limit: limit, offset: offset));

  /// Flight Planning's answer, or Flight's when Planning is unavailable.
  Future<T> _any<T>(Future<T> Function(MissionTable table) read) async {
    try {
      return await read(_planning.missions);
    } on ModuleUnavailableException {
      return read(_flight.missions);
    }
  }

  static Future<T?> _orNull<T>(Future<T?> Function() read) async {
    try {
      return await read();
    } on ModuleUnavailableException {
      return null;
    }
  }

  // ── Passing changes on ────────────────────────────────────────────────────

  Future<void> _sharePlan(int id) =>
      _share(_planning.missions, _flight.missions, id);

  Future<void> _shareProgress(int id) =>
      _share(_flight.missions, _planning.missions, id);

  /// Copies one mission across. If the other module is down the mission stays
  /// marked, and [reconcile] delivers it later.
  Future<void> _share(MissionTable from, MissionTable to, int id) async {
    try {
      final row = await from.getRow(id);
      if (row == null) return;
      await to.applyCopy(row, await from.getCrew(id));
      await from.markCopied(id);
    } catch (e) {
      debugPrint('[missions] mission $id will be copied later: $e');
    }
  }

  /// Delivers everything that could not be copied at the time, including whole
  /// missions one side is missing because it was started fresh.
  Future<void> reconcile() async {
    try {
      final plans = _planning.missions;
      final progress = _flight.missions;
      final planIds = await plans.ids();
      final progressIds = await progress.ids();

      for (final id in {
        for (final row in await plans.pendingCopies()) row['id'] as int,
        ...planIds.difference(progressIds),
      }) {
        await _share(plans, progress, id);
      }
      for (final id in {
        for (final row in await progress.pendingCopies()) row['id'] as int,
        ...progressIds.difference(planIds),
      }) {
        await _share(progress, plans, id);
      }
    } on ModuleUnavailableException {
      // Nothing can be exchanged until both are up. The marks are kept.
    }
  }

  // ── Totals ────────────────────────────────────────────────────────────────

  Future<({int missions, int pendingConcurrences, double flightHours})>
      totals() async {
    final all = await getMissions();
    final minutes = all
        .where((m) => m.isCompleted)
        .fold<int>(0, (sum, m) => sum + (m.duration ?? 0));
    return (
      missions: all.length,
      pendingConcurrences: all
          .where((m) =>
              m.crpConcurrenceRequired && m.crpConcurrenceStatus.isEmpty)
          .length,
      flightHours: double.parse((minutes / 60).toStringAsFixed(1)),
    );
  }

  /// Missions with changes waiting for the cloud, counted once each.
  Future<int> unsyncedCount() async {
    final ids = <int>{};
    for (final table in [_planning.missions, _flight.missions]) {
      final waiting = await _orNull(table.unsynced);
      ids.addAll([...?waiting?.map((m) => m.id!)]);
    }
    return ids.length;
  }
}
