import 'package:sqflite_sqlcipher/sqflite.dart';

/// The single database the app used before it was split into modules.
const legacyFileName = 'uas_fms.db';
const legacySchemaVersion = 17;

/// Brings a pre-split database of any age up to [legacySchemaVersion].
Future<void> upgradeLegacySchema(Database db, int oldVersion, int newVersion) async {
  if (oldVersion < 2) {
    for (final col in [
      'has_flight_plan_complete INTEGER DEFAULT 0',
      'has_hira_complete INTEGER DEFAULT 0',
      'has_approval_complete INTEGER DEFAULT 0',
      'has_equipment_complete INTEGER DEFAULT 0',
      'has_fit_to_fly_complete INTEGER DEFAULT 0',
    ]) {
      await db.execute('ALTER TABLE missions ADD COLUMN $col');
    }
    await db.execute('''
      CREATE TABLE IF NOT EXISTS flight_plans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER NOT NULL UNIQUE,
        area_of_operation TEXT NOT NULL,
        wind_speed REAL,
        visibility REAL,
        weather_forecast TEXT,
        airspace_class TEXT,
        notams TEXT,
        airspace_restrictions TEXT,
        mission_objectives TEXT,
        contingency_plan TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS hira_rows (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER NOT NULL,
        hazard TEXT NOT NULL,
        likelihood INTEGER NOT NULL DEFAULT 1,
        impact INTEGER NOT NULL DEFAULT 1,
        mitigation TEXT DEFAULT '',
        residual_risk INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS fit_to_fly_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER NOT NULL UNIQUE,
        record_date TEXT,
        record_time TEXT,
        location TEXT,
        mission_type TEXT,
        rpa_model TEXT,
        serial_number TEXT,
        payload TEXT,
        pic TEXT
      )
    ''');
  }
  if (oldVersion < 3) {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_profile (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL DEFAULT '',
        rank TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        unit TEXT NOT NULL DEFAULT '',
        license_number TEXT NOT NULL DEFAULT '',
        phone TEXT NOT NULL DEFAULT '',
        photo_path TEXT DEFAULT ''
      )
    ''');
  }
  if (oldVersion < 4) {
    await db.execute(
        "ALTER TABLE aircraft ADD COLUMN serial_number TEXT NOT NULL DEFAULT ''");
  }
  if (oldVersion < 5) {
    // ── user_profile: add role, license_expiry_date, organization_id, supabase_id
    await db.execute(
        "ALTER TABLE user_profile ADD COLUMN role TEXT NOT NULL DEFAULT 'rpic'");
    await db.execute(
        "ALTER TABLE user_profile ADD COLUMN license_expiry_date TEXT NOT NULL DEFAULT ''");
    await db.execute(
        "ALTER TABLE user_profile ADD COLUMN organization_id TEXT NOT NULL DEFAULT ''");
    await db.execute(
        "ALTER TABLE user_profile ADD COLUMN supabase_id TEXT NOT NULL DEFAULT ''");

    // ── missions: add crp_advisory_notes, crp_concurrence_required, organization_id, created_by
    await db.execute(
        "ALTER TABLE missions ADD COLUMN crp_advisory_notes TEXT NOT NULL DEFAULT ''");
    await db.execute(
        "ALTER TABLE missions ADD COLUMN crp_concurrence_required INTEGER NOT NULL DEFAULT 0");
    await db.execute(
        "ALTER TABLE missions ADD COLUMN organization_id TEXT NOT NULL DEFAULT ''");
    await db.execute(
        "ALTER TABLE missions ADD COLUMN created_by TEXT");

    // Migrate legacy 'approved' status → 'planning'
    await db.execute(
        "UPDATE missions SET status = 'planning' WHERE status = 'approved'");

    // ── checklist_items: add item_type for contingency differentiation
    await db.execute(
        "ALTER TABLE checklist_items ADD COLUMN item_type TEXT NOT NULL DEFAULT 'standard'");

    // ── New tables: maintenance_logs, battery_logs, incident_reports
    await db.execute('''
      CREATE TABLE IF NOT EXISTS maintenance_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        aircraft_id INTEGER,
        mission_id INTEGER,
        technician_id INTEGER,
        maintenance_date TEXT NOT NULL,
        maintenance_type TEXT NOT NULL DEFAULT 'scheduled',
        description TEXT NOT NULL DEFAULT '',
        parts_replaced TEXT NOT NULL DEFAULT '',
        flight_hours REAL,
        cycle_count INTEGER,
        next_maintenance_date TEXT,
        next_maintenance_hours REAL,
        airworthiness_status TEXT NOT NULL DEFAULT 'serviceable',
        signed_by TEXT NOT NULL DEFAULT '',
        remarks TEXT NOT NULL DEFAULT '',
        organization_id TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        is_synced INTEGER DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS battery_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        aircraft_id INTEGER,
        mission_id INTEGER,
        battery_id TEXT NOT NULL,
        log_date TEXT NOT NULL,
        charge_cycles INTEGER,
        voltage_before REAL,
        voltage_after REAL,
        charge_time_min INTEGER,
        status TEXT NOT NULL DEFAULT 'good',
        remarks TEXT NOT NULL DEFAULT '',
        organization_id TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        is_synced INTEGER DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS incident_reports (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER,
        aircraft_id INTEGER,
        reporter_id INTEGER,
        incident_date TEXT NOT NULL,
        incident_time TEXT,
        location TEXT NOT NULL DEFAULT '',
        incident_type TEXT NOT NULL DEFAULT '',
        severity TEXT NOT NULL DEFAULT 'minor',
        description TEXT NOT NULL DEFAULT '',
        immediate_actions TEXT NOT NULL DEFAULT '',
        five_whys TEXT NOT NULL DEFAULT '',
        corrective_actions TEXT NOT NULL DEFAULT '',
        reported_to_caap INTEGER NOT NULL DEFAULT 0,
        caap_reference TEXT,
        organization_id TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        is_synced INTEGER DEFAULT 0
      )
    ''');
  }
  if (oldVersion < 6) {
    // ── user_profile: add license_verified and face_verified booleans
    await db.execute(
        "ALTER TABLE user_profile ADD COLUMN license_verified INTEGER NOT NULL DEFAULT 0");
    await db.execute(
        "ALTER TABLE user_profile ADD COLUMN face_verified INTEGER NOT NULL DEFAULT 0");
    // Migrate legacy 'rpic' profile roles → 'pic'
    await db.execute("UPDATE user_profile SET role = 'pic' WHERE role = 'rpic'");
  }
  if (oldVersion < 7) {
    // ── missions: add crp_concurrence_status for tracking CRP approval
    await db.execute(
        "ALTER TABLE missions ADD COLUMN crp_concurrence_status TEXT NOT NULL DEFAULT ''");
  }
  if (oldVersion < 8) {
    // ── crew_members: link crew slots to verified user accounts (Change 5)
    await db.execute(
        'ALTER TABLE crew_members ADD COLUMN user_id TEXT');
  }
  if (oldVersion < 9) {
    // ── alerts: add mission_ref for direct Supabase write-back by CRP
    await db.execute(
        'ALTER TABLE alerts ADD COLUMN mission_ref TEXT DEFAULT NULL');
  }
  if (oldVersion < 10) {
    // ── missions: drop the unused has_approval_complete column.
    // SQLite < 3.35.0 does not support DROP COLUMN; silently ignore on older
    // devices — the column is harmless and nothing reads or writes it.
    try {
      await db.execute(
          'ALTER TABLE missions DROP COLUMN has_approval_complete');
    } catch (_) {}
  }
  if (oldVersion < 11) {
    await db.execute(
        'ALTER TABLE flight_plans ADD COLUMN coverage_area_geojson TEXT');
  }
  if (oldVersion < 12) {
    await db.execute(
        "ALTER TABLE missions ADD COLUMN takeoff_time TEXT NOT NULL DEFAULT ''");
    await db.execute(
        "ALTER TABLE missions ADD COLUMN landing_time TEXT NOT NULL DEFAULT ''");
  }
  if (oldVersion < 13) {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS mission_flights (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER NOT NULL,
        flight_num INTEGER NOT NULL,
        takeoff_time TEXT NOT NULL DEFAULT '',
        landing_time TEXT NOT NULL DEFAULT '',
        takeoff_lat REAL,
        takeoff_lon REAL,
        landing_lat REAL,
        landing_lon REAL
      )
    ''');
  }
  if (oldVersion < 14) {
    await db.execute("ALTER TABLE aircraft ADD COLUMN photo_path TEXT DEFAULT ''");
    await db.execute("ALTER TABLE maintenance_logs ADD COLUMN photo_paths TEXT DEFAULT ''");
    await db.execute("ALTER TABLE incident_reports ADD COLUMN photo_paths TEXT DEFAULT ''");
    await db.execute("ALTER TABLE flight_logs ADD COLUMN photo_paths TEXT DEFAULT ''");
  }
  if (oldVersion < 15) {
    await db.execute("ALTER TABLE battery_logs ADD COLUMN battery_type TEXT DEFAULT ''");
    await db.execute("ALTER TABLE battery_logs ADD COLUMN cell_voltages TEXT DEFAULT ''");
  }
  if (oldVersion < 16) {
    // New columns on existing tables
    await db.execute("ALTER TABLE aircraft ADD COLUMN batteries_needed INTEGER DEFAULT 1");
    await db.execute("ALTER TABLE user_profile ADD COLUMN account_type TEXT DEFAULT 'organizational'");
    await db.execute("ALTER TABLE missions ADD COLUMN has_documents_complete INTEGER DEFAULT 0");
    await db.execute("ALTER TABLE battery_logs ADD COLUMN equipment_id INTEGER");
    // Equipment locker
    await db.execute('''
      CREATE TABLE IF NOT EXISTS equipment (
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
        is_synced INTEGER DEFAULT 0
      )
    ''');
    // Equipment selected for each mission (from Equipment Checklist + Fit-to-Fly)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS mission_equipment (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER NOT NULL,
        equipment_id INTEGER NOT NULL,
        purpose TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    // Mission support documents (travel order, site permission, property owner)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS mission_documents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER NOT NULL,
        document_type TEXT NOT NULL,
        permission_type TEXT NOT NULL DEFAULT '',
        file_path TEXT NOT NULL DEFAULT '',
        file_url TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        is_synced INTEGER DEFAULT 0
      )
    ''');
    // Time started / completed per checklist type per mission
    await db.execute('''
      CREATE TABLE IF NOT EXISTS checklist_timestamps (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER NOT NULL,
        checklist_type TEXT NOT NULL,
        time_started TEXT NOT NULL DEFAULT '',
        time_completed TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        UNIQUE(mission_id, checklist_type)
      )
    ''');
    // Battery selections per flight in Fit-to-Fly
    await db.execute('''
      CREATE TABLE IF NOT EXISTS fit_to_fly_batteries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER NOT NULL,
        slot_index INTEGER NOT NULL,
        equipment_id INTEGER,
        battery_label TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        UNIQUE(mission_id, slot_index)
      )
    ''');
  }
  if (oldVersion < 17) {
    // aircraft: add sync tracking + org binding + Supabase UUID cache
    await db.execute(
        "ALTER TABLE aircraft ADD COLUMN organization_id TEXT NOT NULL DEFAULT ''");
    await db.execute(
        'ALTER TABLE aircraft ADD COLUMN is_synced INTEGER DEFAULT 0');
    await db.execute(
        "ALTER TABLE aircraft ADD COLUMN created_at TEXT NOT NULL DEFAULT ''");
    await db.execute(
        'ALTER TABLE aircraft ADD COLUMN supabase_id TEXT DEFAULT NULL');
    // equipment: cache the Supabase UUID so junction tables can reference it
    await db.execute(
        'ALTER TABLE equipment ADD COLUMN supabase_id TEXT DEFAULT NULL');
  }
}
