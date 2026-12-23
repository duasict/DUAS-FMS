import 'app_modules.dart';

/// Sample missions, aircraft and alerts for a fresh install of a debug build.
class DemoData {
  DemoData(this._app);

  final AppModules _app;

  Future<void> seedIfEmpty() async {
    if (_app.unavailable.isNotEmpty ||
        await _app.hasLegacyData() ||
        (await _app.planning.missions.ids()).isNotEmpty ||
        (await _app.maintenance.getAircraft()).isNotEmpty) {
      return;
    }
    await _seedAll();
    await _app.fleet.shareFleet();
  }

  /// Missions and crew go to both modules that keep them, under one id.
  Future<int> _insert(String table, Map<String, dynamic> row) async {
    final databases = switch (table) {
      'aircraft' => [_app.maintenance.db],
      'alerts' => [_app.core.db],
      'missions' || 'crew_members' => [_app.planning.db, _app.flight.db],
      _ => [_app.flight.db],
    };
    var id = 0;
    for (final module in databases) {
      id = await (await module.database).insert(table, row);
    }
    return id;
  }

  Future<void> _seedAll() async {
    // Aircraft
    await _insert('aircraft', {
      'name': 'DJI Agras T40',
      'type': 'multi-rotor',
      'model': 'T40',
      'mtow': 75.0,
      'status': 'serviceable',
    });
    await _insert('aircraft', {
      'name': 'DJI Matrice 350 RTK',
      'type': 'multi-rotor',
      'model': 'M350 RTK',
      'mtow': 6.47,
      'status': 'serviceable',
    });
    await _insert('aircraft', {
      'name': 'WingtraOne GEN II',
      'type': 'vtol',
      'model': 'WingtraOne GEN II',
      'mtow': 4.5,
      'status': 'serviceable',
    });

    // Mission 1 — Completed
    final m1 = await _insert('missions', {
      'mission_id': 'UAS-2025-001',
      'title': 'Agricultural Survey — Cagayan Valley',
      'status': 'completed',
      'date': '2025-04-15',
      'time_str': '06:30',
      'location': 'Cagayan Valley, Isabela',
      'latitude': 16.9754,
      'longitude': 121.8107,
      'environment': 'Rural / Agricultural',
      'objective':
          'Multi-spectral aerial imaging for crop health assessment covering approximately 450 hectares of rice and corn fields.',
      'aircraft_id': 1,
      'aircraft_name': 'DJI Agras T40',
      'aircraft_type': 'multi-rotor',
      'crp_advisory_notes': '',
      'crp_concurrence_required': 0,
      'duration': 145,
      'has_preflight_complete': 1,
      'has_inflight_complete': 1,
      'has_postflight_complete': 1,
      'has_flightlog_complete': 1,
      'is_synced': 1,
      'created_at': '2025-04-01T08:00:00',
    });
    await _seedCrew(m1, [
      {'name': 'Capt. Juan B. dela Cruz', 'role': 'rpic'},
      {'name': 'SSgt. Maria L. Santos', 'role': 'vo'},
      {'name': 'Cpl. Pedro G. Reyes', 'role': 'tech'},
    ]);

    // Mission 2 — Planning (upcoming)
    final m2 = await _insert('missions', {
      'mission_id': 'UAS-2025-002',
      'title': 'Infrastructure Inspection — NLEX Viaduct',
      'status': 'planning',
      'date': '2025-05-10',
      'time_str': '07:00',
      'location': 'NLEX Viaduct, Bulacan',
      'latitude': 14.8527,
      'longitude': 120.9865,
      'environment': 'Urban / Infrastructure',
      'objective':
          'High-resolution visual and thermal inspection of NLEX viaduct structure for maintenance assessment and defect detection.',
      'aircraft_id': 2,
      'aircraft_name': 'DJI Matrice 350 RTK',
      'aircraft_type': 'multi-rotor',
      'crp_advisory_notes':
          'Coordinate with NLEX Operations Center. Monitor overhead power lines. Wind limit: ≤10 m/s.',
      'crp_concurrence_required': 0,
      'duration': null,
      'is_synced': 1,
      'created_at': '2025-04-20T09:00:00',
    });
    await _seedCrew(m2, [
      {'name': 'Capt. Juan B. dela Cruz', 'role': 'rpic'},
      {'name': 'Sgt. Robert T. Lim', 'role': 'vo'},
      {'name': 'Cpl. Ana P. Mendoza', 'role': 'tech'},
    ]);

    // Mission 3 — Planning / HIGH RISK → CRP concurrence required
    final m3 = await _insert('missions', {
      'mission_id': 'UAS-2025-003',
      'title': 'Emergency Response — SAR Sierra Madre',
      'status': 'planning',
      'date': '2025-05-12',
      'time_str': '05:30',
      'location': 'Sierra Madre Mountains, Quezon',
      'latitude': 14.4298,
      'longitude': 121.5765,
      'environment': 'Mountainous / Remote',
      'objective':
          'Search and rescue support for three missing hikers. Wide-area thermal imaging and LiDAR terrain mapping to locate missing persons.',
      'aircraft_id': 3,
      'aircraft_name': 'WingtraOne GEN II',
      'aircraft_type': 'vtol',
      'crp_advisory_notes': '',
      'crp_concurrence_required': 1,
      'duration': null,
      'is_synced': 1,
      'created_at': '2025-05-01T14:00:00',
    });
    await _seedCrew(m3, [
      {'name': 'Capt. Juan B. dela Cruz', 'role': 'rpic'},
      {'name': 'SSgt. Maria L. Santos', 'role': 'vo'},
      {'name': 'Cpl. Pedro G. Reyes', 'role': 'tech'},
    ]);

    // Mission 4 — Planning (upcoming)
    final m4 = await _insert('missions', {
      'mission_id': 'UAS-2025-004',
      'title': 'Coastal LiDAR Survey — Manila Bay',
      'status': 'planning',
      'date': '2025-05-15',
      'time_str': '06:00',
      'location': 'Manila Bay Coastline, Metro Manila',
      'latitude': 14.5833,
      'longitude': 120.9685,
      'environment': 'Coastal / Maritime',
      'objective':
          'LiDAR bathymetric and topographic mapping of Manila Bay coastline for DENR coastal management and erosion assessment.',
      'aircraft_id': 3,
      'aircraft_name': 'WingtraOne GEN II',
      'aircraft_type': 'vtol',
      'crp_advisory_notes':
          'CAAP coordination required. Monitor NAIA TFR. Salt-air post-flight rinse for LiDAR payload.',
      'crp_concurrence_required': 0,
      'duration': null,
      'is_synced': 1,
      'created_at': '2025-04-25T10:00:00',
    });
    await _seedCrew(m4, [
      {'name': 'Lt. Carlos M. Reyes', 'role': 'rpic'},
      {'name': 'Sgt. Robert T. Lim', 'role': 'vo'},
      {'name': 'Cpl. Ana P. Mendoza', 'role': 'tech'},
    ]);

    // Alerts
    await _insert('alerts', {
      'type': 'concurrence',
      'title': 'Concurrence Required — UAS-2025-005',
      'message':
          'Mission UAS-2025-005 (Training — Clark Air Base) is pending your concurrence approval. Review mission details and provide your approval or remarks before May 8, 2025.',
      'status': 'pending',
      'mission_id': null,
      'mission_title': 'Training Exercise — Clark Air Base',
      'is_read': 0,
      'created_at': '2025-05-05T08:00:00',
      'is_synced': 1,
    });
    await _insert('alerts', {
      'type': 'notification',
      'title': 'Weather Advisory — Bulacan, May 10',
      'message':
          'PAGASA issues wind advisory for Bulacan Province on May 10, 2025. Sustained winds of 11–14 m/s expected between 10:00–14:00 local time. Monitor conditions prior to UAS-2025-002 operations.',
      'status': 'info',
      'mission_id': m2,
      'mission_title': 'Infrastructure Inspection — NLEX Viaduct',
      'is_read': 0,
      'created_at': '2025-05-05T10:30:00',
      'is_synced': 1,
    });
    await _insert('alerts', {
      'type': 'notification',
      'title': 'Mission Completed — UAS-2025-001',
      'message':
          'Agricultural Survey mission UAS-2025-001 has been successfully completed. Flight log and report are available for review. Total flight time: 2h 25m.',
      'status': 'info',
      'mission_id': m1,
      'mission_title': 'Agricultural Survey — Cagayan Valley',
      'is_read': 1,
      'created_at': '2025-04-15T11:45:00',
      'is_synced': 1,
    });
    await _insert('alerts', {
      'type': 'notification',
      'title': 'Maintenance Due — DJI Agras T40',
      'message':
          'DJI Agras T40 (S/N: AG40-24-00382) is due for its 50-hour scheduled maintenance check. Current cycle count: 48.5 hours. Schedule maintenance before next deployment.',
      'status': 'info',
      'mission_id': null,
      'mission_title': null,
      'is_read': 0,
      'created_at': '2025-05-03T09:00:00',
      'is_synced': 1,
    });

    // Seed completed checklist and flight log for Mission 1
    await _seedCompletedChecklist(m1);
    await _seedFlightLog(m1);
  }

  Future<void> _seedCrew(int missionId,
      List<Map<String, String>> members) async {
    for (final m in members) {
      await _insert('crew_members', {
        'mission_id': missionId,
        'name': m['name'],
        'role': m['role'],
      });
    }
  }

  Future<void> _seedCompletedChecklist(int missionId) async {
    final preflight = [
      {'section': 'A. MISSION & CREW', 'text': 'Flight Plan approved (Ch 3.4)'},
      {'section': 'A. MISSION & CREW', 'text': 'RPIC assigned and briefed (Annex I signed)'},
      {'section': 'A. MISSION & CREW', 'text': 'VO assigned (if required; no RPL needed)'},
      {'section': 'A. MISSION & CREW', 'text': 'Maintenance Head present (if post-maintenance/new platform)'},
      {'section': 'A. MISSION & CREW', 'text': 'Crew fitness confirmed (no fatigue, illness, impairment)'},
      {'section': 'B. AIRCRAFT & PAYLOAD', 'text': 'Visual inspection: airframe, arms, motors, props (no cracks/damage)'},
      {'section': 'B. AIRCRAFT & PAYLOAD', 'text': 'Propellers: no chips/warping; torque verified (MR: 0.8 Nm, VFW: 1.2 Nm)'},
      {'section': 'B. AIRCRAFT & PAYLOAD', 'text': 'Battery: ≥95% charge, ≥3.8 V/cell, no swelling, cycle count logged'},
      {'section': 'B. AIRCRAFT & PAYLOAD', 'text': 'Payload: mounted securely, gimbal free-moving, power on'},
      {'section': 'B. AIRCRAFT & PAYLOAD', 'text': 'Airworthiness tag: Serviceable (per Annex E)'},
      {'section': 'C. GCS & COMMUNICATION', 'text': 'GCS powered, OS/firmware updated, QBase/Mission Planner loaded'},
      {'section': 'C. GCS & COMMUNICATION', 'text': 'RC transmitter calibrated, sticks centered, failsafe triggers tested'},
      {'section': 'C. GCS & COMMUNICATION', 'text': 'Link test: RSSI ≥70%, latency <100 ms, CSL encrypted (if equipped)'},
      {'section': 'C. GCS & COMMUNICATION', 'text': 'Compass & IMU calibrated (green status in GCS)'},
      {'section': 'C. GCS & COMMUNICATION', 'text': 'RTH altitude set: ≥120 m AGL (Multi-rotor), ≥200 m AGL (VTOL)'},
      {'section': 'D. ENVIRONMENT & SAFETY', 'text': 'NOTAMs checked (no activity in ops area)'},
      {'section': 'D. ENVIRONMENT & SAFETY', 'text': 'Weather: wind ≤12 m/s (MR), ≤16 m/s (VFW), no rain/fog'},
      {'section': 'D. ENVIRONMENT & SAFETY', 'text': 'VLOS zone confirmed: clear, ≥500 m radius, no obstacles'},
      {'section': 'D. ENVIRONMENT & SAFETY', 'text': 'Emergency landing zones identified'},
      {'section': 'D. ENVIRONMENT & SAFETY', 'text': 'Manned aircraft activity monitored (VO positioned)'},
    ];

    for (var i = 0; i < preflight.length; i++) {
      await _insert('checklist_items', {
        'mission_id': missionId,
        'checklist_type': 'preflight',
        'section': preflight[i]['section'],
        'item_index': i,
        'item_text': preflight[i]['text'],
        'status': 1,
        'remark': '',
      });
    }

    final inflight = [
      {'section': 'A. LAUNCH CHECKLIST', 'text': 'GCS final telemetry OK (GPS 3D, AHRS stable)'},
      {'section': 'A. LAUNCH CHECKLIST', 'text': 'Takeoff clearance given by RPIC'},
      {'section': 'A. LAUNCH CHECKLIST', 'text': 'VO confirms VLOS maintained'},
      {'section': 'B. EN ROUTE CHECKLIST', 'text': 'Telemetry Link Stable; Link strength ≥60%'},
      {'section': 'B. EN ROUTE CHECKLIST', 'text': 'Flight path followed'},
      {'section': 'B. EN ROUTE CHECKLIST', 'text': 'Altitude within plan (±10 m)'},
      {'section': 'B. EN ROUTE CHECKLIST', 'text': 'Battery ≥30% (VTOL) / ≥20% (Quad)'},
      {'section': 'B. EN ROUTE CHECKLIST', 'text': 'VO continuously scanning airspace'},
      {'section': 'B. EN ROUTE CHECKLIST', 'text': 'Payload recording (video/photo count increasing)'},
      {'section': 'B. EN ROUTE CHECKLIST', 'text': 'Weather stable (no sudden gusts/visibility loss)'},
      {'section': 'C. CONTINGENCY CHECKLIST', 'text': 'RTH triggered (if link loss >20 sec)'},
      {'section': 'C. CONTINGENCY CHECKLIST', 'text': 'Manual takeover executed (if ATTI mode required)'},
      {'section': 'C. CONTINGENCY CHECKLIST', 'text': 'Emergency landing initiated (if battery <20%)'},
    ];

    for (var i = 0; i < inflight.length; i++) {
      await _insert('checklist_items', {
        'mission_id': missionId,
        'checklist_type': 'inflight',
        'section': inflight[i]['section'],
        'item_index': i,
        'item_text': inflight[i]['text'],
        'status': i >= 10 ? 2 : 1, // Contingency items marked as N/A (fail) — not triggered
        'remark': i >= 10 ? 'N/A — no contingency triggered' : '',
      });
    }

    final postflight = [
      {'section': 'A. AIRCRAFT & PAYLOAD', 'text': 'Aircraft secured, power off'},
      {'section': 'A. AIRCRAFT & PAYLOAD', 'text': 'Visual inspection: airframe damage'},
      {'section': 'A. AIRCRAFT & PAYLOAD', 'text': 'Visual inspection: propeller'},
      {'section': 'A. AIRCRAFT & PAYLOAD', 'text': 'Visual inspection: motor'},
      {'section': 'A. AIRCRAFT & PAYLOAD', 'text': 'Visual inspection: gimbal alignment'},
      {'section': 'A. AIRCRAFT & PAYLOAD', 'text': 'Battery cooled and logged'},
      {'section': 'A. AIRCRAFT & PAYLOAD', 'text': 'Battery discharged to 3.8 V/cell within 24 hrs'},
      {'section': 'A. AIRCRAFT & PAYLOAD', 'text': 'Flight Data downloaded'},
      {'section': 'A. AIRCRAFT & PAYLOAD', 'text': 'Data offloaded: photos/videos verified and complete'},
      {'section': 'B. DOCUMENTATION', 'text': 'Flight Log (Annex D) completed'},
      {'section': 'B. DOCUMENTATION', 'text': 'Anomalies logged (e.g., link drop, wind shear)'},
      {'section': 'B. DOCUMENTATION', 'text': 'Debrief conducted (RPIC, VO)'},
      {'section': 'C. MAINTENANCE ACTIONS', 'text': 'Propellers inspected/replaced'},
      {'section': 'C. MAINTENANCE ACTIONS', 'text': 'Motors/ESCs checked for heat/dust'},
      {'section': 'C. MAINTENANCE ACTIONS', 'text': 'Airframe stress points examined'},
      {'section': 'C. MAINTENANCE ACTIONS', 'text': 'Next maintenance due: hrs / date'},
    ];

    for (var i = 0; i < postflight.length; i++) {
      await _insert('checklist_items', {
        'mission_id': missionId,
        'checklist_type': 'postflight',
        'section': postflight[i]['section'],
        'item_index': i,
        'item_text': postflight[i]['text'],
        'status': 1,
        'remark': i == 15 ? '50 hrs / 2025-06-01' : '',
      });
    }
  }

  Future<void> _seedFlightLog(int missionId) async {
    await _insert('flight_logs', {
      'mission_id': missionId,
      'date_time': '2025-04-15T06:30:00+08:00',
      'location': 'Cagayan Valley, Isabela',
      'latitude': 16.9754,
      'longitude': 121.8107,
      'altitude_agl': 110.0,
      'highest_point': 118.0,
      'landing_zone': 'Designated LZ — Brgy. Sta. Rosa Field',
      'platform_type': 'multi-rotor',
      'model': 'DJI Agras T40',
      'mtow': 75.0,
      'payload': '["Multispectral"]',
      'mission_type': 'Agri',
      'rpic': 'Capt. Juan B. dela Cruz',
      'vo': 'SSgt. Maria L. Santos',
      'tech': 'Cpl. Pedro G. Reyes',
      'flights': '[{"flightNum":"1","takeoff":"06:30","landing":"07:45","totalMin":75},{"flightNum":"2","takeoff":"08:10","landing":"09:00","totalMin":50},{"flightNum":"3","takeoff":"09:20","landing":"09:40","totalMin":20}]',
      'weather_wind': 4.2,
      'weather_visibility': 12.0,
      'weather_cloud': 'SCT018 (Scattered at 1800 ft)',
      'notams': 'None',
      'anomalies': '["None"]',
      'data_geotiff': '452.3',
      'data_photos': '1842',
      'data_video': '18',
      'data_lidar': 0,
      'next_maintenance': '50 hrs / 2025-06-01',
      'is_synced': 1,
    });
  }
}
