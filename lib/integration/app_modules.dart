import '../core/data/core_repository.dart';
import '../core/data/profile_mirror.dart';
import '../core/database/database_opener.dart';
import '../core/database/module_database.dart';
import '../core/legacy/legacy_database.dart';
import '../core/module_id.dart';
import '../modules/flight/data/flight_repository.dart';
import '../modules/maintenance/data/maintenance_repository.dart';
import '../modules/planning/data/planning_repository.dart';
import 'fleet_store.dart';
import 'mission_store.dart';

/// Builds the modules and connects them.
///
/// `lib/integration/` is the only place that may see more than one module.
class AppModules {
  factory AppModules({DatabaseOpener? opener, ProfileMirror? mirror}) {
    final files = opener ?? SqlCipherOpener();
    final legacy = LegacyDatabase(files);
    final core = CoreRepository(
      opener: files,
      legacy: legacy,
      mirror: mirror ?? SecureProfileMirror(),
    );
    return AppModules._(
      legacy,
      core,
      PlanningRepository(opener: files, legacy: legacy),
      FlightRepository(opener: files, legacy: legacy),
      MaintenanceRepository(core: core, opener: files, legacy: legacy),
    );
  }

  AppModules._(
      this._legacy, this.core, this.planning, this.flight, this.maintenance)
      : missions = MissionStore(planning, flight),
        fleet = FleetStore(planning, flight, maintenance);

  static late AppModules instance;

  final LegacyDatabase _legacy;
  final CoreRepository core;
  final PlanningRepository planning;
  final FlightRepository flight;
  final MaintenanceRepository maintenance;
  final MissionStore missions;
  final FleetStore fleet;

  Future<bool> hasLegacyData() => _legacy.exists();

  List<ModuleDatabase> get databases =>
      [core.db, planning.db, flight.db, maintenance.db];

  ModuleDatabase database(ModuleId id) =>
      databases.firstWhere((db) => db.id == id);

  List<ModuleId> get unavailable =>
      [for (final db in databases) if (db.isUnavailable) db.id];

  /// Makes these the repositories the rest of the app uses.
  void install() {
    instance = this;
    CoreRepository.instance = core;
    PlanningRepository.instance = planning;
    FlightRepository.instance = flight;
    MaintenanceRepository.instance = maintenance;
  }

  /// Opens every module. One that fails is marked unavailable; this never
  /// throws.
  Future<void> open() async {
    for (final db in databases) {
      await db.tryOpen();
    }
    await _exchange();
    if (unavailable.isEmpty) await _legacy.close();
  }

  Future<bool> retry(ModuleId id) => _recover(database(id).retry());

  Future<bool> startFresh(ModuleId id) => _recover(database(id).startFresh());

  Future<bool> _recover(Future<bool> attempt) async {
    final ok = await attempt;
    if (ok) await _exchange();
    return ok;
  }

  Future<void> _exchange() async {
    await missions.reconcile();
    await fleet.reconcile();
  }

  Future<void> close() async {
    for (final db in databases) {
      await db.close();
    }
    await _legacy.close();
  }
}
