import '../../models/crew_member.dart';
import '../../models/mission.dart';
import 'cloud_api.dart';

/// The cloud columns Flight Planning is responsible for.
///
/// The CRP's decision is written straight to the cloud by the CRP's own
/// device, so an empty one here must not overwrite it.
Map<String, dynamic> planPayload(
        Mission m, SyncAccount account, String? aircraftCloudId) =>
    {
      'mission_ref': m.missionId,
      'organization_id': account.organizationId,
      'created_by': account.userId,
      'title': m.title,
      'status': m.status,
      'date': m.date,
      'time_str': m.timeStr,
      'location': m.location,
      if (m.latitude != null) 'latitude': m.latitude,
      if (m.longitude != null) 'longitude': m.longitude,
      'environment': m.environment,
      'objective': m.objective,
      'aircraft_id': ?aircraftCloudId,
      'aircraft_name': m.aircraftName,
      'aircraft_type': m.aircraftType,
      'crp_advisory_notes': m.crpAdvisoryNotes,
      'crp_concurrence_required': m.crpConcurrenceRequired,
      if (m.crpConcurrenceStatus.isNotEmpty)
        'crp_concurrence_status': m.crpConcurrenceStatus,
      'has_documents_complete': m.hasDocumentsComplete,
      'has_flight_plan_complete': m.hasFlightPlanComplete,
      'has_hira_complete': m.hasHiraComplete,
      'created_at': m.createdAt,
    };

/// The cloud columns Flight is responsible for.
Map<String, dynamic> progressPayload(Mission m) => {
      'status': m.status,
      if (m.duration != null) 'duration': m.duration,
      'takeoff_time': m.takeoffTime,
      'landing_time': m.landingTime,
      'has_equipment_complete': m.hasEquipmentComplete,
      'has_fit_to_fly_complete': m.hasFitToFlyComplete,
      'has_preflight_complete': m.hasPreflightComplete,
      'has_inflight_complete': m.hasInflightComplete,
      'has_postflight_complete': m.hasPostflightComplete,
      'has_flightlog_complete': m.hasFlightlogComplete,
    };

List<Map<String, dynamic>> crewPayload(
        List<CrewMember> crew, String missionId, SyncAccount account) =>
    [
      for (final c in crew)
        {
          'mission_id': missionId,
          'name': c.name,
          'role': c.role,
          'organization_id': account.organizationId,
        },
    ];

/// The cloud id of [aircraftId] in a list of local aircraft rows.
String? aircraftCloudId(List<Map<String, dynamic>> rows, int? aircraftId) {
  for (final row in rows) {
    if (row['id'] == aircraftId) {
      final id = row['supabase_id'] as String? ?? '';
      return id.isEmpty ? null : id;
    }
  }
  return null;
}
