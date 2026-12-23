import 'package:duas_fms_mobile/core/legacy/legacy_schema.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'test_opener.dart';

/// Writes a pre-split database as the first published version (schema 7) did.
///
/// Mission 7 has a gap before it, as if earlier missions had been deleted.
Future<void> writeLegacyDatabase(TestOpener opener) async {
  final db = await databaseFactoryFfiNoIsolate.openDatabase(
    opener.file(legacyFileName).path,
    options: OpenDatabaseOptions(
      version: 7,
      singleInstance: false,
      onCreate: (db, _) async {
        for (final statement in _schemaV7) {
          await db.execute(statement);
        }
      },
    ),
  );
  await db.insert('aircraft', {
    'id': 3, 'name': 'M350', 'type': 'multi-rotor', 'model': 'M350 RTK',
    'serial_number': 'SN-3', 'mtow': 6.47, 'status': 'serviceable',
  });
  // Deleted since, but its id must not come back.
  await db.insert('aircraft', {
    'id': 9, 'name': 'Old', 'type': 'vtol', 'model': 'X',
    'serial_number': 'SN-9', 'mtow': 1.0, 'status': 'unserviceable',
  });
  await db.delete('aircraft', where: 'id = 9');
  await db.insert('missions', {
    'id': 7, 'mission_id': 'UAS-2025-007', 'title': 'Viaduct', 'status': 'in_progress',
    'date': '2025-05-10', 'time_str': '07:00', 'location': 'Bulacan',
    'environment': 'Urban', 'objective': 'Inspect', 'aircraft_id': 3,
    'aircraft_name': 'M350', 'aircraft_type': 'multi-rotor',
    'has_hira_complete': 1, 'has_preflight_complete': 1,
    'created_at': '2025-05-01T00:00:00',
  });
  await db.insert('crew_members',
      {'mission_id': 7, 'name': 'Reyes', 'role': 'rpic'});
  await db.insert('hira_rows', {'mission_id': 7, 'hazard': 'Wires'});
  await db.insert('flight_plans', {
    'mission_id': 7, 'area_of_operation': 'NLEX', 'created_at': '2025-05-01',
  });
  await db.insert('checklist_items', {
    'mission_id': 7, 'checklist_type': 'preflight', 'section': 'A',
    'item_index': 0, 'item_text': 'Props', 'status': 1,
  });
  await db.insert('maintenance_logs', {
    'aircraft_id': 3, 'maintenance_date': '2025-04-01', 'created_at': '2025-04-01',
  });
  await db.insert('battery_logs', {
    'battery_id': 'BAT-001', 'aircraft_id': 3, 'log_date': '2025-04-01',
    'created_at': '2025-04-01',
  });
  await db.insert('incident_reports',
      {'mission_id': 7, 'incident_date': '2025-05-10', 'created_at': '2025-05-10'});
  await db.insert('user_profile', {'name': 'Reyes', 'role': 'pic'});
  await db.insert('alerts', {
    'type': 'notification', 'title': 'T', 'message': 'M', 'status': 'info',
    'created_at': '2025-05-01',
  });
  await db.close();
}

const _schemaV7 = [
  '''
      CREATE TABLE missions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id TEXT NOT NULL,
        title TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'planning',
        date TEXT NOT NULL,
        time_str TEXT NOT NULL,
        location TEXT NOT NULL,
        latitude REAL,
        longitude REAL,
        environment TEXT NOT NULL,
        objective TEXT NOT NULL,
        aircraft_id INTEGER,
        aircraft_name TEXT NOT NULL,
        aircraft_type TEXT NOT NULL,
        duration INTEGER,
        crp_advisory_notes TEXT NOT NULL DEFAULT '',
        crp_concurrence_required INTEGER NOT NULL DEFAULT 0,
        crp_concurrence_status TEXT NOT NULL DEFAULT '',
        organization_id TEXT NOT NULL DEFAULT '',
        created_by TEXT,
        has_flight_plan_complete INTEGER DEFAULT 0,
        has_hira_complete INTEGER DEFAULT 0,
        has_equipment_complete INTEGER DEFAULT 0,
        has_fit_to_fly_complete INTEGER DEFAULT 0,
        has_preflight_complete INTEGER DEFAULT 0,
        has_inflight_complete INTEGER DEFAULT 0,
        has_postflight_complete INTEGER DEFAULT 0,
        has_flightlog_complete INTEGER DEFAULT 0,
        is_synced INTEGER DEFAULT 0,
        created_at TEXT NOT NULL
      )
  ''',
  '''
      CREATE TABLE crew_members (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        role TEXT NOT NULL
      )
  ''',
  '''
      CREATE TABLE aircraft (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        model TEXT NOT NULL,
        serial_number TEXT NOT NULL DEFAULT '',
        mtow REAL NOT NULL,
        status TEXT NOT NULL
      )
  ''',
  '''
      CREATE TABLE alerts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        title TEXT NOT NULL,
        message TEXT NOT NULL,
        status TEXT NOT NULL,
        mission_id INTEGER,
        mission_title TEXT,
        is_read INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        is_synced INTEGER DEFAULT 0
      )
  ''',
  '''
      CREATE TABLE checklist_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER NOT NULL,
        checklist_type TEXT NOT NULL,
        item_type TEXT NOT NULL DEFAULT 'standard',
        section TEXT NOT NULL,
        item_index INTEGER NOT NULL,
        item_text TEXT NOT NULL,
        status INTEGER DEFAULT 0,
        remark TEXT DEFAULT ''
      )
  ''',
  '''
      CREATE TABLE flight_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER NOT NULL,
        date_time TEXT NOT NULL,
        location TEXT NOT NULL,
        latitude REAL,
        longitude REAL,
        altitude_agl REAL,
        highest_point REAL,
        landing_zone TEXT,
        platform_type TEXT NOT NULL,
        model TEXT NOT NULL,
        mtow REAL,
        payload TEXT,
        mission_type TEXT NOT NULL,
        rpic TEXT NOT NULL,
        vo TEXT NOT NULL,
        tech TEXT NOT NULL,
        flights TEXT,
        weather_wind REAL,
        weather_visibility REAL,
        weather_cloud TEXT,
        notams TEXT,
        anomalies TEXT,
        data_geotiff TEXT,
        data_photos TEXT,
        data_video TEXT,
        data_lidar INTEGER DEFAULT 0,
        next_maintenance TEXT,
        is_synced INTEGER DEFAULT 0
      )
  ''',
  '''
      CREATE TABLE flight_plans (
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
  ''',
  '''
      CREATE TABLE hira_rows (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mission_id INTEGER NOT NULL,
        hazard TEXT NOT NULL,
        likelihood INTEGER NOT NULL DEFAULT 1,
        impact INTEGER NOT NULL DEFAULT 1,
        mitigation TEXT DEFAULT '',
        residual_risk INTEGER NOT NULL DEFAULT 1
      )
  ''',
  '''
      CREATE TABLE fit_to_fly_records (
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
  ''',
  '''
      CREATE TABLE user_profile (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        supabase_id TEXT NOT NULL DEFAULT '',
        name TEXT NOT NULL DEFAULT '',
        role TEXT NOT NULL DEFAULT 'vo',
        email TEXT NOT NULL DEFAULT '',
        unit TEXT NOT NULL DEFAULT '',
        license_number TEXT NOT NULL DEFAULT '',
        license_expiry_date TEXT NOT NULL DEFAULT '',
        license_verified INTEGER NOT NULL DEFAULT 0,
        face_verified INTEGER NOT NULL DEFAULT 0,
        phone TEXT NOT NULL DEFAULT '',
        photo_path TEXT DEFAULT '',
        organization_id TEXT NOT NULL DEFAULT ''
      )
  ''',
  '''
      CREATE TABLE maintenance_logs (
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
  ''',
  '''
      CREATE TABLE battery_logs (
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
  ''',
  '''
      CREATE TABLE incident_reports (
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
  ''',
];
