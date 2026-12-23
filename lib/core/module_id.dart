/// The parts of the app that can fail without taking the others with them.
enum ModuleId {
  core('Profile and alerts'),
  planning('Flight Planning'),
  flight('Flight'),
  maintenance('Maintenance');

  const ModuleId(this.label);
  final String label;
}

enum ModuleStatus { unopened, ready, unavailable }

class ModuleUnavailableException implements Exception {
  const ModuleUnavailableException(this.module, [this.cause]);
  final ModuleId module;
  final Object? cause;

  @override
  String toString() => '${module.label} is unavailable: $cause';
}
