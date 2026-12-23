import 'dart:async';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../integration/module_routes.dart';
import '../data/planning_repository.dart';
import '../../../models/flight_plan.dart';
import '../../../models/hira_row.dart';
import '../../../models/mission.dart';
import '../../../services/notification_service.dart';
import '../services/p2p_concurrence_service.dart';
import '../../../services/supabase_service.dart';
import '../../../services/sync_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_bar_title.dart';
import '../../../screens/shared/mission_flow_widgets.dart';

class MissionApprovalScreen extends StatefulWidget {
  final int missionId;
  const MissionApprovalScreen({super.key, required this.missionId});

  @override
  State<MissionApprovalScreen> createState() => _MissionApprovalScreenState();
}

class _MissionApprovalScreenState extends State<MissionApprovalScreen> {
  Mission? _mission;
  FlightPlan? _flightPlan;
  List<HiraRow> _hiraRows = [];
  bool _isLoading = true;
  bool _isSaving = false;

  // P2P offline concurrence
  bool _isOnline = true;
  bool _p2pRunning = false;
  String _p2pIp = '';
  Timer? _p2pPollTimer;

  // Supabase online polling (60 s)
  Timer? _supabasePollTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _checkConnectivityAndStartPolling();
  }

  @override
  void dispose() {
    _stopPollTimer();
    _stopSupabasePollTimer();
    super.dispose();
  }

  Future<void> _checkConnectivityAndStartPolling() async {
    final online = await SyncService.isConnected();
    if (!mounted) return;
    setState(() => _isOnline = online);
    if (online) _startSupabasePollTimer();
  }

  // ── Supabase 60-second online poll ───────────────────────────────────────

  void _startSupabasePollTimer() {
    _supabasePollTimer?.cancel();
    _supabasePollTimer =
        Timer.periodic(const Duration(seconds: 60), (_) => _pollSupabase());
  }

  void _stopSupabasePollTimer() {
    _supabasePollTimer?.cancel();
    _supabasePollTimer = null;
  }

  Future<void> _pollSupabase() async {
    final m = _mission;
    if (m == null) return;
    // Stop polling once a decision is already recorded locally
    if (m.crpConcurrenceStatus == 'approved' ||
        m.crpConcurrenceStatus == 'rejected') {
      _stopSupabasePollTimer();
      return;
    }

    final remoteStatus = await SupabaseService.fetchRemoteConcurrenceStatus(
      missionRef: m.missionId,
      organizationId: m.organizationId,
    );

    if (!mounted) return;
    if (remoteStatus != null &&
        remoteStatus.isNotEmpty &&
        remoteStatus != m.crpConcurrenceStatus) {
      // Persist the new status locally
      m.crpConcurrenceStatus = remoteStatus;
      await PlanningRepository.instance
          .setConcurrence(widget.missionId, m.crpConcurrenceStatus);
      if (!mounted) return;
      setState(() => _mission = m);
      _stopSupabasePollTimer();

      // Push notification so the RPIC is alerted even if screen is backgrounded
      await NotificationService.showConcurrenceResult(m.missionId, remoteStatus);
    }
  }

  Future<void> _startP2p() async {
    final m = _mission;
    if (m == null) return;
    final ip = await P2pConcurrenceService.startServer(
      missionId: widget.missionId,
      missionRef: m.missionId,
      missionTitle: m.title,
    );
    if (mounted) {
      setState(() {
        _p2pRunning = P2pConcurrenceService.isRunning;
        _p2pIp = ip ?? '';
      });
    }
    // Poll every 3 s so the banner updates when CRP approves/rejects remotely
    _p2pPollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      final updated =
          await PlanningRepository.instance.getMission(widget.missionId);
      if (!mounted) return;
      final statusChanged =
          updated?.crpConcurrenceStatus != _mission?.crpConcurrenceStatus;
      if (statusChanged) {
        setState(() => _mission = updated);
        // Stop polling once a decision is recorded
        if (updated?.crpConcurrenceStatus.isNotEmpty == true) {
          _stopPollTimer();
        }
      }
    });
  }

  Future<void> _stopP2p() async {
    _stopPollTimer();
    await P2pConcurrenceService.stopServer();
    if (mounted) setState(() => _p2pRunning = false);
  }

  void _stopPollTimer() {
    _p2pPollTimer?.cancel();
    _p2pPollTimer = null;
  }

  Future<void> _load() async {
    final m = await PlanningRepository.instance.getMission(widget.missionId);
    final fp = await PlanningRepository.instance.getFlightPlan(widget.missionId);
    final hr = await PlanningRepository.instance.getHiraRows(widget.missionId);
    if (mounted) {
      setState(() {
        _mission = m;
        _flightPlan = fp;
        _hiraRows = hr;
        _isLoading = false;
      });
    }
  }

  Future<void> _approve() async {
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);

    // Persist CRP approval status on the mission record
    final m = _mission;
    if (m != null) {
      m.crpConcurrenceStatus = 'approved';
      await PlanningRepository.instance
          .setConcurrence(widget.missionId, m.crpConcurrenceStatus);
    }

    if (!mounted) return;
    setState(() => _isSaving = false);
    navigator.push(MaterialPageRoute(
      builder: (_) => ModuleRoutes.equipmentChecklist(
        missionId: widget.missionId,
        missionTitle: m?.title ?? '',
      ),
    ));
  }

  int get _highestRisk => _hiraRows.isEmpty
      ? 0
      : _hiraRows.map((r) => r.risk).reduce((a, b) => a > b ? a : b);

  // Delegate to HiraRow static helpers — single source of truth
  Color  _riskColor(int r) => HiraRow.colorForScore(r);
  String _riskLabel(int r) => HiraRow.categoryForScore(r);

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const AppBarTitle(title: 'Mission Approval', subtitle: 'CRP concurrence review')),
        body: const Center(
            child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }

    final m = _mission!;

    return Scaffold(
      appBar: AppBar(
        title: const AppBarTitle(title: 'Mission Approval', subtitle: 'CRP concurrence review'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(28),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: MissionStepIndicator(
                step: 3, label: 'Mission Approval & Briefing'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
        children: [
          _approvalHeader(m),
          if (m.crpConcurrenceRequired) ...[
            const SizedBox(height: 10),
            _concurrenceStatusCard(m),
          ],
          if (!_isOnline) ...[
            const SizedBox(height: 10),
            _p2pCard(m),
          ],
          const SizedBox(height: 10),
          _missionInfoCard(m),
          if (_flightPlan != null) _flightPlanCard(_flightPlan!),
          _hiraCard(),
          _crewBriefingCard(m),
          if (_highestRisk >= 9) _highRiskAlert(),
        ],
      ),
      bottomNavigationBar: MissionActionBar(
        label: m.crpConcurrenceStatus == 'rejected'
            ? 'CRP rejected — revise mission before proceeding'
            : 'All crew briefed — Proceed to Equipment Check',
        isSaving: _isSaving,
        onAction: m.crpConcurrenceStatus == 'rejected' ? null : _approve,
      ),
    );
  }

  /// Live concurrence status badge — updated as the P2P poll timer fires.
  Widget _concurrenceStatusCard(Mission m) {
    final status = m.crpConcurrenceStatus;
    final isApproved = status == 'approved';
    final isRejected = status == 'rejected';

    final Color bg;
    final Color fg;
    final IconData icon;
    final String headline;
    final String body;

    if (isApproved) {
      bg = AppColors.success;
      fg = AppColors.success;
      icon = Icons.verified_outlined;
      headline = 'CRP APPROVED';
      body = 'Concurrence granted. You may proceed to equipment check.';
    } else if (isRejected) {
      bg = AppColors.danger;
      fg = AppColors.danger;
      icon = Icons.cancel_outlined;
      headline = 'CRP REJECTED';
      body = 'Mission rejected by CRP. Revise hazards or cancel before proceeding.';
    } else {
      bg = AppColors.warning;
      fg = AppColors.warning;
      icon = Icons.pending_actions_outlined;
      headline = 'AWAITING CRP CONCURRENCE';
      body = _p2pRunning
          ? 'Waiting for CRP to review via P2P server…'
          : 'HIGH RISK — CRP approval required. Start P2P server or ask CRP to approve via Alerts.';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: bg.withValues(alpha: 0.4)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _p2pRunning && !isApproved && !isRejected
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: fg),
              )
            : Icon(icon, color: fg, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              headline,
              style: TextStyle(
                  color: fg,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8),
            ),
            const SizedBox(height: 3),
            Text(
              body,
              style: TextStyle(
                  color: fg, fontSize: 12, fontWeight: FontWeight.w500, height: 1.4),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _p2pCard(Mission m) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.wifi_off, color: AppColors.warning, size: 15),
          SizedBox(width: 7),
          Text('OFFLINE CRP APPROVAL',
              style: TextStyle(
                  color: AppColors.warning,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8)),
        ]),
        const SizedBox(height: 8),
        const Text(
          'No internet connection. Start a local Wi-Fi hotspot server so the CRP can approve via their browser.',
          style: TextStyle(color: AppColors.warning, fontSize: 12, height: 1.4),
        ),
        const SizedBox(height: 10),
        if (!_p2pRunning)
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _startP2p,
              icon: const Icon(Icons.wifi_tethering, size: 16),
              label: const Text('Start P2P Server'),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.warning),
            ),
          )
        else ...[
          // QR code — CRP scans this with their phone browser
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: QrImageView(
                data: 'http://$_p2pIp:7788/concurrence',
                version: QrVersions.auto,
                size: 180,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Colors.black,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Colors.black,
                ),
              ),
            ),
          ),
          // URL as fallback text
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
            ),
            child: Row(children: [
              const Icon(Icons.check_circle_outline,
                  color: AppColors.success, size: 14),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'http://$_p2pIp:7788/concurrence',
                  style: const TextStyle(
                      color: AppColors.success,
                      fontSize: 11,
                      fontFamily: 'monospace'),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _stopP2p,
              icon: const Icon(Icons.stop_circle_outlined, size: 16),
              label: const Text('Stop Server'),
              style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.danger)),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _approvalHeader(Mission m) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        const Icon(Icons.verified_outlined, color: AppColors.primary, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('MISSION APPROVAL & CREW BRIEFING',
                style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5)),
            const SizedBox(height: 2),
            Text(m.missionId,
                style: const TextStyle(
                    color: AppColors.primaryLight,
                    fontSize: 13,
                    fontFamily: 'monospace')),
          ]),
        ),
      ]),
    );
  }

  Widget _missionInfoCard(Mission m) {
    return MissionFlowCard(
      icon: Icons.info_outline,
      title: 'Mission Information',
      child: Column(children: [
        _row(Icons.label_outline, 'Title', m.title),
        _row(Icons.calendar_today, 'Date & Time', '${m.date}   ${m.timeStr}'),
        _row(Icons.location_on_outlined, 'Location', m.location),
        _row(Icons.air, 'Aircraft', '${m.aircraftName} (${m.aircraftType})'),
        _row(Icons.terrain, 'Environment', m.environment),
        if (m.crpAdvisoryNotes.isNotEmpty)
          _row(Icons.notes_outlined, 'CRP Advisory', m.crpAdvisoryNotes),
      ]),
    );
  }

  Widget _flightPlanCard(FlightPlan fp) {
    return MissionFlowCard(
      icon: Icons.map_outlined,
      title: 'Flight Plan Summary',
      child: Column(children: [
        _row(Icons.location_searching, 'Area', fp.areaOfOperation),
        if (fp.windSpeed != null)
          _row(Icons.air, 'Wind', '${fp.windSpeed} m/s'),
        if (fp.visibility != null)
          _row(Icons.visibility_outlined, 'Visibility', '${fp.visibility} km'),
        if (fp.airspaceClass.isNotEmpty)
          _row(Icons.flight_outlined, 'Airspace Class', fp.airspaceClass),
        if (fp.notams.isNotEmpty)
          _row(Icons.warning_amber_outlined, 'NOTAMs', fp.notams),
        if (fp.contingencyPlan.isNotEmpty)
          _row(Icons.alt_route_outlined, 'Contingency', fp.contingencyPlan),
      ]),
    );
  }

  Widget _hiraCard() {
    if (_hiraRows.isEmpty) {
      return MissionFlowCard(
        icon: Icons.warning_amber_outlined,
        title: 'HIRA Summary',
        child: Text('No HIRA rows recorded.',
            style: TextStyle(color: context.colors.textSecondary, fontSize: 13)),
      );
    }

    return MissionFlowCard(
      icon: Icons.warning_amber_outlined,
      title: 'HIRA Summary  —  Overall Risk: ${_riskLabel(_highestRisk)}',
      child: Column(
        children: _hiraRows.map((r) {
          return Container(
            margin: EdgeInsets.only(bottom: 8),
            padding: EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _riskColor(r.risk).withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                  color: _riskColor(r.risk).withValues(alpha: 0.3)),
            ),
            child:
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.hazard,
                          style: TextStyle(
                              color: context.colors.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600)),
                      if (r.mitigation.isNotEmpty) ...[
                        SizedBox(height: 2),
                        Text('Mitigation: ${r.mitigation}',
                            style: TextStyle(
                                color: context.colors.textSecondary, fontSize: 11)),
                      ],
                    ]),
              ),
              const SizedBox(width: 8),
              Column(children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _riskColor(r.risk).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('${r.risk} — ${_riskLabel(r.risk)}',
                      style: TextStyle(
                          color: _riskColor(r.risk),
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                ),
              ]),
            ]),
          );
        }).toList(),
      ),
    );
  }

  Widget _crewBriefingCard(Mission m) {
    final briefings = <Map<String, String>>[
      for (final c in m.crew)
        {'name': c.name, 'role': _roleLabel(c.role), 'brief': _roleBrief(c.role)},
    ];

    return MissionFlowCard(
      icon: Icons.people_outline,
      title: 'Crew Briefing',
      child: Column(
        children: briefings.map((b) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.person,
                    size: 16, color: AppColors.primaryLight),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(b['name']!,
                      style: TextStyle(
                          color: context.colors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                  Text(b['role']!,
                      style: TextStyle(
                          color: AppColors.accent, fontSize: 11)),
                  SizedBox(height: 2),
                  Text(b['brief']!,
                      style: TextStyle(
                          color: context.colors.textSecondary,
                          fontSize: 11,
                          height: 1.4)),
                ]),
              ),
            ]),
          );
        }).toList(),
      ),
    );
  }

  Widget _highRiskAlert() {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
      ),
      child: const Row(children: [
        Icon(Icons.warning, color: AppColors.danger, size: 18),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'HIGH RISK mission — ensure CRP / Senior Officer has reviewed and approved before proceeding.',
            style: TextStyle(
                color: AppColors.danger,
                fontSize: 12,
                fontWeight: FontWeight.w600),
          ),
        ),
      ]),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 13, color: context.colors.textMuted),
        SizedBox(width: 8),
        SizedBox(
            width: 90,
            child: Text('$label:',
                style: TextStyle(
                    color: context.colors.textSecondary, fontSize: 12))),
        Expanded(
            child: Text(value,
                style: TextStyle(
                    color: context.colors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500))),
      ]),
    );
  }

  String _roleLabel(String role) {
    switch (role.toLowerCase()) {
      case 'rpic': return 'RPIC — Remote Pilot in Command';
      case 'vo':   return 'VO — Visual Observer';
      case 'gcs':  return 'GCS Operator';
      case 'tech': return 'Technical Crew Member';
      case 'pic':  return 'PIC — Pilot in Command';
      case 'crp':  return 'CRP — Certified Remote Pilot / Safety Officer';
      default:     return role.toUpperCase();
    }
  }

  String _roleBrief(String role) {
    switch (role.toLowerCase()) {
      case 'rpic':
        return 'Responsible for pre-flight authorisation, mission execution, and all emergency decisions. Maintains situational awareness throughout.';
      case 'vo':
        return 'Maintain continuous visual line-of-sight with the aircraft. Monitor airspace for conflicts. Report anomalies to RPIC immediately.';
      case 'gcs':
        return 'Operate the ground control station. Monitor telemetry, battery, and data links. Coordinate with RPIC on all GCS observations.';
      case 'tech':
        return 'Responsible for equipment preparation, airframe maintenance checks, and data offload after the mission.';
      case 'pic':
        return 'Qualified Pilot in Command assigned to support this operation. Assist RPIC with flight decisions and emergency procedures.';
      case 'crp':
        return 'Certified Remote Pilot / Safety Officer. Oversees compliance, reviews HIRA, and grants concurrence for high-risk operations.';
      default:
        return 'Follow RPIC instructions. Maintain communication discipline. Report any safety concerns immediately.';
    }
  }
}
