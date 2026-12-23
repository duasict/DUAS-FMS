import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/mission.dart';
import '../models/aircraft.dart';
import '../models/alert_model.dart';
import '../core/data/core_repository.dart';
import '../core/module_id.dart';
import '../integration/app_modules.dart';
import '../services/notification_service.dart';
import '../services/supabase_service.dart';
import '../services/sync_service.dart';

class AppProvider extends ChangeNotifier {
  List<Mission> _missions = [];
  List<Aircraft> _aircraft = [];
  List<AlertModel> _alerts = [];
  Map<String, dynamic> _stats = {};

  bool _isLoading = false;
  bool _isSyncing = false;
  bool _isOnline = false;
  int _unsyncedCount = 0;

  // ── Pagination ──────────────────────────────────────────────────────────────
  static const _pageSize = 20;
  bool _hasMoreMissions = false;
  bool get hasMoreMissions => _hasMoreMissions;
  // Guard flag: prevents the scroll listener from firing concurrent DB reads
  // that would compute the same OFFSET and append duplicate mission rows.
  bool _isLoadingMore = false;

  StreamSubscription? _connectivitySub;

  List<Mission> get missions => _missions;
  List<Aircraft> get aircraft => _aircraft;
  List<AlertModel> get alerts => _alerts;
  Map<String, dynamic> get stats => _stats;
  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  bool get isOnline => _isOnline;
  int get unsyncedCount => _unsyncedCount;
  bool get hasUnsyncedData => _unsyncedCount > 0;

  List<Mission> get upcomingMissions => _missions
      .where((m) => m.status == 'planning' || m.status == 'in_progress')
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));

  List<Mission> get completedMissions =>
      _missions.where((m) => m.isCompleted || m.isCancelled).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  int get unreadAlertCount => _alerts.where((a) => !a.isRead).length;

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    try {
      _isOnline = await SyncService.isConnected();
      _connectivitySub =
          SyncService.connectivityStream.listen((online) async {
        final wasOnline = _isOnline;
        _isOnline = online;
        if (!wasOnline && _isOnline && _unsyncedCount > 0) {
          await syncData();
        }
        notifyListeners();
      });

      await _loadAll();
    } catch (e, st) {
      debugPrint('[AppProvider] initialize error: $e\n$st');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  AppModules get _app => AppModules.instance;
  CoreRepository get _core => CoreRepository.instance;

  /// Each part loads on its own, so an unavailable module only leaves its own
  /// part empty.
  Future<void> _loadAll() async {
    await _loadMissions(_pageSize);
    _alerts = await availableOr(_alerts, _core.getAlerts);
    await _loadTotals();
  }

  Future<List<Mission>> _fetchMissions(int limit, int offset) async {
    final profile = await _core.getUserProfile();
    return availableOr(
      [],
      () => _app.missions.getMissionsForUser(
        profile?.name ?? '',
        profile?.role == 'crp',
        userId: profile?.supabaseId ?? '',
        limit: limit,
        offset: offset,
      ),
    );
  }

  Future<void> _loadMissions(int limit) async {
    _missions = await _fetchMissions(limit, 0);
    _hasMoreMissions = _missions.length >= limit;
  }

  Future<void> _loadTotals() async {
    _aircraft = await availableOr(_aircraft, _app.fleet.getAircraft);
    final totals = await availableOr(null, _app.missions.totals);
    _stats = {
      'aircraft': _aircraft.length,
      'missions': totals?.missions ?? 0,
      'pendingConcurrences': totals?.pendingConcurrences ?? 0,
      'totalFlightHours': totals?.flightHours ?? 0,
    };
    _unsyncedCount = await SyncService.getUnsyncedCount();
  }

  Future<void> refresh() async {
    await _loadAll();
    notifyListeners();
  }

  Future<void> refreshAircraft() async {
    await _loadTotals();
    notifyListeners();
  }

  /// Reloads every page loaded so far, so that edits show up immediately.
  Future<void> refreshMissions() async {
    await _loadMissions(
        _missions.length < _pageSize ? _pageSize : _missions.length);
    await _loadTotals();
    notifyListeners();
  }

  Future<void> refreshAlerts() async {
    // CRP users: pull any newly-posted concurrence requests from Supabase and
    // create local alert records so they appear without a full sync cycle.
    if (_isOnline && SupabaseService.isSignedIn) {
      final profile = await _core.getUserProfile();
      if (profile != null && profile.role == 'crp' && profile.organizationId.isNotEmpty) {
        try {
          final pending = await SupabaseService.fetchPendingConcurrences(
              profile.organizationId);
          for (final row in pending) {
            final ref   = row['mission_ref'] as String? ?? '';
            final title = row['title']       as String? ?? '';
            if (ref.isEmpty) continue;
            final newId = await _core.upsertConcurrenceAlert(
              missionRef:   ref,
              missionTitle: title,
            );
            // Fire a local notification only for alerts that were just inserted
            if (newId != -1) {
              await NotificationService.showConcurrenceRequest(ref, title);
            }
          }
        } catch (_) {
          // Non-fatal — fall through to local alerts
        }
      }
    }

    _alerts = await availableOr(_alerts, _core.getAlerts);
    _unsyncedCount = await SyncService.getUnsyncedCount();
    notifyListeners();
  }

  Future<void> markAlertRead(int id) async {
    await _core.markAlertRead(id);
    await refreshAlerts();
  }

  /// Saves the planning side of a mission, after checking a status change.
  /// Returns a message for the user when it could not, otherwise null.
  Future<String?> updateMission(Mission mission) async {
    try {
      final current = await _app.missions.getMission(mission.id!);
      if (current != null &&
          current.status != mission.status &&
          !Mission.canTransition(current.status, mission.status)) {
        return 'Cannot change status from '
            '"${current.statusLabel}" to "${mission.statusLabel}".';
      }
      await _app.planning.savePlan(mission);
    } on ModuleUnavailableException catch (e) {
      return '${e.module.label} is grounded! Fix it from the dashboard, then '
          'try again.';
    }
    await refreshMissions();
    return null;
  }

  /// Saves the flight side of a mission: step flags, times and completion.
  Future<void> saveProgress(Mission mission) async {
    await _app.flight.saveProgress(mission);
    await refreshMissions();
  }

  /// Appends the next page of missions (DB LIMIT/OFFSET).
  /// No-op if [hasMoreMissions] is false or a load is already in flight
  /// (prevents the scroll listener from issuing concurrent reads at the same
  /// OFFSET, which would append duplicate rows).
  Future<void> loadMoreMissions() async {
    if (!_hasMoreMissions || _isLoadingMore) return;
    _isLoadingMore = true;
    try {
      final more = await _fetchMissions(_pageSize, _missions.length);
      if (more.isEmpty) {
        _hasMoreMissions = false;
        notifyListeners();
        return;
      }
      _missions = [..._missions, ...more];
      _hasMoreMissions = more.length >= _pageSize;
      notifyListeners();
    } finally {
      _isLoadingMore = false;
    }
  }

  Future<void> syncData() async {
    if (_isSyncing) return;
    _isSyncing = true;
    notifyListeners();

    await SyncService.syncToCloud();
    // Always reload after any sync attempt — missions and log tables are marked
    // is_synced=1 individually as they succeed, so the unsynced count must be
    // recalculated from the DB regardless of whether the overall call returned
    // success or failed partway through.
    await _loadAll();

    _isSyncing = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }
}
