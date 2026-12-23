import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/module_id.dart';
import '../../modules/planning/data/planning_repository.dart';
import '../../core/data/core_repository.dart';
import '../../models/alert_model.dart';
import '../../providers/app_provider.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

class AlertsScreen extends StatelessWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final alerts = provider.alerts;
    final unread = provider.unreadAlertCount;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Text('Alerts'),
                if (unread > 0) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '$unread unread',
                      style: TextStyle(
                          color: AppColors.danger,
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ],
            ),
            Text(
              'Notifications & concurrences',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: context.colors.textSecondary,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
      body: provider.isLoading
          ? Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : alerts.isEmpty
              ? Center(
                  child: Text('No alerts.',
                      style: TextStyle(color: context.colors.textSecondary)))
              : RefreshIndicator(
                  color: AppColors.primary,
                  backgroundColor: context.colors.card,
                  onRefresh: provider.refreshAlerts,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                    itemCount: alerts.length,
                    itemBuilder: (ctx, i) =>
                        _AlertTile(alert: alerts[i]),
                  ),
                ),
    );
  }
}

Color _alertColor(AlertModel alert) {
  if (alert.isConcurrence) {
    if (alert.status == 'approved') return AppColors.success;
    if (alert.status == 'rejected') return AppColors.danger;
    return AppColors.warning;
  }
  if (alert.title.toLowerCase().contains('completed')) return AppColors.success;
  return AppColors.info;
}

class _AlertTile extends StatelessWidget {
  final AlertModel alert;
  const _AlertTile({required this.alert});

  @override
  Widget build(BuildContext context) {
    final isConcurrence = alert.isConcurrence;
    final isPending = alert.isPending;
    final accentColor = _alertColor(alert);

    return Container(
      margin: EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: alert.isRead
            ? context.colors.card
            : accentColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: alert.isRead
              ? context.colors.border
              : accentColor.withValues(alpha: 0.35),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showDetail(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icon
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isConcurrence
                      ? Icons.pending_actions
                      : Icons.notifications_outlined,
                  color: accentColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (!alert.isRead)
                          Container(
                            width: 7,
                            height: 7,
                            margin: EdgeInsets.only(right: 6, top: 1),
                            decoration: BoxDecoration(
                              color: accentColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                        Expanded(
                          child: Text(
                            alert.title,
                            style: TextStyle(
                              color: context.colors.textPrimary,
                              fontSize: 14,
                              fontWeight: alert.isRead
                                  ? FontWeight.w400
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4),
                    Text(
                      alert.message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: context.colors.textSecondary, fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (isConcurrence)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: isPending
                                  ? AppColors.warning.withValues(alpha: 0.15)
                                  : AppColors.success.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              isPending
                                  ? 'PENDING APPROVAL'
                                  : alert.status.toUpperCase(),
                              style: TextStyle(
                                color: isPending
                                    ? AppColors.warning
                                    : AppColors.success,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        Spacer(),
                        Text(
                          _formatDate(alert.createdAt),
                          style: TextStyle(
                              color: context.colors.textMuted, fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(String raw) {
    try {
      final dt = DateTime.parse(raw);
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return raw;
    }
  }

  void _showDetail(BuildContext context) {
    final provider = context.read<AppProvider>();
    if (!alert.isRead) provider.markAlertRead(alert.id!);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AlertDetailSheet(alert: alert),
    );
  }
}

class _AlertDetailSheet extends StatefulWidget {
  final AlertModel alert;
  const _AlertDetailSheet({required this.alert});

  @override
  State<_AlertDetailSheet> createState() => _AlertDetailSheetState();
}

class _AlertDetailSheetState extends State<_AlertDetailSheet> {
  bool _isSaving = false;

  Future<void> _decide(String decision) async {
    final mId  = widget.alert.missionId;
    final mRef = widget.alert.missionRef;
    setState(() => _isSaving = true);
    try {
      // 1 — Update local mission record if present on this device
      if (mId != null) {
        await PlanningRepository.instance.setConcurrence(mId, decision);
      }

      // 2 — Mark alert as decided locally
      if (widget.alert.id != null) {
        await CoreRepository.instance.updateAlertStatus(widget.alert.id!, decision);
      }

      // 3 — Write decision directly to Supabase so the RPIC's 60-second poll
      //     picks it up immediately, without waiting for the next sync cycle.
      if (mRef != null && mRef.isNotEmpty && SupabaseService.isSignedIn) {
        final profile = await CoreRepository.instance.getUserProfile();
        final orgId   = profile?.organizationId ?? '';
        if (orgId.isNotEmpty) {
          try {
            await SupabaseService.updateConcurrenceDecision(
              missionRef: mRef,
              orgId:      orgId,
              status:     decision,
            );
          } catch (_) {
            // Non-fatal — local change will sync on the next background cycle
          }
        }
      }

      if (!mounted) return;

      // Capture context-dependent objects before the final async gap
      final navigator = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      final provider  = context.read<AppProvider>();

      // Refresh all providers so dashboard stats and banner update immediately
      await provider.refresh();

      navigator.pop();
      messenger.showSnackBar(SnackBar(
        content: Text(
            decision == 'approved' ? 'Mission approved.' : 'Mission rejected.'),
        backgroundColor:
            decision == 'approved' ? AppColors.success : AppColors.danger,
      ));
    } on ModuleUnavailableException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${e.module.label} is grounded! Fix it from the '
            'dashboard, then decide again.'),
        backgroundColor: AppColors.danger,
      ));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final alert = widget.alert;
    final isConcurrence = alert.isConcurrence;
    final accentColor = _alertColor(alert);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (_, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: context.colors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isConcurrence
                      ? Icons.pending_actions
                      : Icons.notifications,
                  color: accentColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  alert.title,
                  style: TextStyle(
                    color: context.colors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 16),
          Text(
            alert.message,
            style: TextStyle(
              color: context.colors.textSecondary,
              fontSize: 14,
              height: 1.6,
            ),
          ),
          if (alert.missionTitle != null) ...[
            const SizedBox(height: 20),
            _DetailRow(
                icon: Icons.flight,
                label: 'Related Mission',
                value: alert.missionTitle!),
          ],
          const SizedBox(height: 12),
          _DetailRow(
            icon: Icons.access_time,
            label: 'Received',
            value: alert.createdAt.replaceFirst('T', '  '),
          ),
          if (isConcurrence && alert.isPending) ...[
            const SizedBox(height: 28),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSaving ? null : () => _decide('rejected'),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: AppColors.danger))
                        : const Icon(Icons.close, size: 18),
                    label: const Text('Reject'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: const BorderSide(color: AppColors.danger),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isSaving ? null : () => _decide('approved'),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check, size: 18),
                    label: const Text('Approve'),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        padding: const EdgeInsets.symmetric(vertical: 12)),
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Dismiss'),
              ),
            ),
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _DetailRow(
      {required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: context.colors.textMuted),
          SizedBox(width: 10),
          Text('$label: ',
              style: TextStyle(
                  color: context.colors.textSecondary, fontSize: 13)),
          Expanded(
            child: Text(value,
                style: TextStyle(
                    color: context.colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }
}
