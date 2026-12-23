/// Aircraft and equipment as the Maintenance module stores them. The other
/// modules keep read-only copies in tables of the same shape.
abstract final class FleetTables {
  static const aircraftCopy = 'aircraft_copy';
  static const equipmentCopy = 'equipment_copy';

  static String aircraft(String name) => '''
    CREATE TABLE $name (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    type TEXT NOT NULL,
    model TEXT NOT NULL,
    serial_number TEXT NOT NULL DEFAULT '',
    mtow REAL NOT NULL,
    status TEXT NOT NULL,
    photo_path TEXT DEFAULT '',
    batteries_needed INTEGER DEFAULT 1,
    organization_id TEXT NOT NULL DEFAULT '',
    is_synced INTEGER DEFAULT 0,
    created_at TEXT NOT NULL DEFAULT '',
    supabase_id TEXT DEFAULT NULL
    )
  ''';

  static String equipment(String name) => '''
    CREATE TABLE $name (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    equipment_code TEXT NOT NULL DEFAULT '',
    name TEXT NOT NULL DEFAULT '',
    type TEXT NOT NULL DEFAULT 'other',
    serial_number TEXT NOT NULL DEFAULT '',
    model TEXT NOT NULL DEFAULT '',
    manufacturer TEXT NOT NULL DEFAULT '',
    description TEXT NOT NULL DEFAULT '',
    battery_type TEXT NOT NULL DEFAULT '',
    capacity_mah INTEGER NOT NULL DEFAULT 0,
    condition TEXT NOT NULL DEFAULT 'serviceable',
    quantity INTEGER NOT NULL DEFAULT 1,
    storage_location TEXT NOT NULL DEFAULT '',
    purchase_date TEXT NOT NULL DEFAULT '',
    notes TEXT NOT NULL DEFAULT '',
    organization_id TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    is_synced INTEGER DEFAULT 0,
    supabase_id TEXT DEFAULT NULL
    )
  ''';
}
