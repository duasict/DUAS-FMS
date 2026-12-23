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

/// What [load] returns, or [fallback] when its module is unavailable. For
/// screens that combine several modules and can do without one of them.
Future<T> availableOr<T>(T fallback, Future<T> Function() load) async {
  try {
    return await load();
  } on ModuleUnavailableException {
    return fallback;
  }
}
