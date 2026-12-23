import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../core/data/core_repository.dart';
import '../core/module_id.dart';
import '../core/sync/cloud_api.dart';
import '../integration/app_modules.dart';
import '../modules/flight/sync/flight_sync.dart';
import '../modules/maintenance/sync/maintenance_sync.dart';
import '../modules/planning/sync/planning_sync.dart';
import 'supabase_service.dart';

/// Why a sync did not start, or which modules still have records to send.
class SyncResult {
  const SyncResult({this.started = true, this.incomplete = const []});
  static const notStarted = SyncResult(started: false);

  final bool started;
  final List<ModuleId> incomplete;

  bool get isComplete => started && incomplete.isEmpty;
}

/// Runs each module's upload. One module failing never stops the others.
class SyncService {
  static Future<SyncResult>? _running;

  static Future<bool> isConnected() async =>
      _hasNetwork(await Connectivity().checkConnectivity());

  static Stream<bool> get connectivityStream =>
      Connectivity().onConnectivityChanged.map(_hasNetwork);

  static bool _hasNetwork(List<ConnectivityResult> results) => results.any(
      (r) => r == ConnectivityResult.wifi || r == ConnectivityResult.mobile);

  static Future<int> getUnsyncedCount() => unsyncedCount(AppModules.instance);

  /// Pushes everything not yet uploaded. Calls made while a sync is running
  /// share its result, so that nothing is sent twice.
  static Future<SyncResult> syncToCloud() =>
      _running ??= _sync().whenComplete(() => _running = null);

  static Future<SyncResult> _sync() async {
    try {
      if (!await isConnected() || !SupabaseService.isSignedIn) {
        return SyncResult.notStarted;
      }
      final profile = await CoreRepository.instance.getUserProfile();
      if (profile == null ||
          profile.supabaseId.isEmpty ||
          profile.organizationId.isEmpty) {
        return SyncResult.notStarted;
      }
      return await syncModules(
        AppModules.instance,
        const SupabaseCloud(),
        SyncAccount(
          organizationId: profile.organizationId,
          userId: profile.supabaseId,
        ),
      );
    } catch (e, st) {
      debugPrint('[sync] could not start: $e\n$st');
      return SyncResult.notStarted;
    }
  }

  /// Maintenance goes first because the others link to its aircraft and
  /// equipment, and Planning before Flight because it creates the missions.
  @visibleForTesting
  static Future<SyncResult> syncModules(
      AppModules app, CloudApi cloud, SyncAccount account) async {
    final modules = {
      ModuleId.maintenance: MaintenanceSync(app.maintenance, cloud).run,
      ModuleId.planning: PlanningSync(app.planning, cloud).run,
      ModuleId.flight: FlightSync(app.flight, cloud).run,
    };
    final incomplete = <ModuleId>[];
    for (final MapEntry(key: id, value: run) in modules.entries) {
      try {
        if (!await run(account)) incomplete.add(id);
      } catch (e) {
        debugPrint('[sync] ${id.name}: $e');
        incomplete.add(id);
      }
    }
    return SyncResult(incomplete: incomplete);
  }

  @visibleForTesting
  static Future<int> unsyncedCount(AppModules app) async {
    var total = await app.missions.unsyncedCount();
    for (final count in [
      app.maintenance.unsyncedCount,
      () async => (await app.planning.unsyncedDocuments()).length,
      () async => (await app.flight.unsyncedIncidents()).length,
    ]) {
      try {
        total += await count();
      } on ModuleUnavailableException {
        // Counted again once the module is back.
      }
    }
    return total;
  }
}
