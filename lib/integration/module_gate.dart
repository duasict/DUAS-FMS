import 'package:flutter/material.dart';

import '../core/module_id.dart';
import '../theme/app_theme.dart';
import '../widgets/skeleton_loader.dart';
import 'app_modules.dart';

/// Shows [child] while its module works, and a way to recover when it does
/// not. The rest of the app is unaffected either way.
class ModuleGate extends StatefulWidget {
  const ModuleGate({super.key, required this.module, required this.child});

  final ModuleId module;
  final Widget child;

  @override
  State<ModuleGate> createState() => _ModuleGateState();
}

class _ModuleGateState extends State<ModuleGate> {
  @override
  void initState() {
    super.initState();
    final db = AppModules.instance.database(widget.module);
    if (db.status.value == ModuleStatus.unopened) db.tryOpen();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable:
            AppModules.instance.database(widget.module).status,
        builder: (context, status, _) => switch (status) {
          ModuleStatus.ready => widget.child,
          ModuleStatus.unopened =>
            Scaffold(appBar: AppBar(), body: const SkeletonMissionList()),
          ModuleStatus.unavailable => ModuleUnavailableScreen(widget.module),
        },
      );
}

class ModuleUnavailableScreen extends StatefulWidget {
  const ModuleUnavailableScreen(this.module, {super.key});
  final ModuleId module;

  @override
  State<ModuleUnavailableScreen> createState() =>
      _ModuleUnavailableScreenState();
}

class _ModuleUnavailableScreenState extends State<ModuleUnavailableScreen> {
  bool _busy = false;

  String get _name => widget.module.label;

  Future<void> _recover(Future<bool> Function(ModuleId) action) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await action(widget.module);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      messenger.showSnackBar(SnackBar(
        content: Text('$_name is still grounded! Restart the phone and try '
            'once more.'),
        backgroundColor: AppColors.danger,
      ));
    }
  }

  Future<void> _confirmStartFresh() async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.card,
        title: Text('Start $_name fresh?',
            style: TextStyle(color: colors.textPrimary)),
        content: Text(
          '$_name will open without its earlier records on this device. The '
          'damaged file is kept, and whatever the other modules hold a copy '
          'of is put back.',
          style: TextStyle(color: colors.textSecondary, height: 1.5),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Start fresh'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _recover(AppModules.instance.startFresh);
  }

  void _showDetails() {
    final colors = context.colors;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.card,
        title: Text('What happened',
            style: TextStyle(color: colors.textPrimary)),
        content: SingleChildScrollView(
          child: Text(
            'The file that holds the $_name records could not be opened. '
            'Nothing was deleted, and the other modules work as usual.\n\n'
            '${AppModules.instance.database(widget.module).error}',
            style: TextStyle(color: colors.textSecondary, height: 1.5),
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      appBar: AppBar(title: Text(_name)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.build_circle_outlined,
                    size: 56, color: AppColors.warning),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        '$_name is grounded!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.info_outline,
                          size: 20, color: colors.textSecondary),
                      tooltip: 'What happened',
                      onPressed: _showDetails,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Its records would not open, but they are still on this '
                  'device.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textSecondary, height: 1.5),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _busy
                      ? null
                      : () => _recover(AppModules.instance.retry),
                  child: Text(_busy ? 'Trying' : 'Try again'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _busy ? null : _confirmStartFresh,
                  child: const Text('Start fresh'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Names the modules whose records are missing from the screen it is on.
/// Takes no space while everything works.
class ModuleStatusBanner extends StatelessWidget {
  const ModuleStatusBanner({
    super.key,
    this.modules = ModuleId.values,
    this.onRecovered,
  });

  final List<ModuleId> modules;

  /// Runs when a module comes back, so the screen can load its records.
  final VoidCallback? onRecovered;

  @override
  Widget build(BuildContext context) {
    final app = AppModules.instance;
    return ListenableBuilder(
      listenable:
          Listenable.merge([for (final db in app.databases) db.status]),
      builder: (context, _) => Column(children: [
        for (final id in modules)
          if (app.database(id).isUnavailable)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: AppColors.warning.withValues(alpha: 0.6)),
              ),
              child: Row(children: [
                const Icon(Icons.build_circle_outlined,
                    color: AppColors.warning, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('${id.label} is unavailable',
                      style: TextStyle(
                          color: context.colors.textPrimary, fontSize: 13)),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => _RecoveryPage(id)),
                    );
                    if (!app.database(id).isUnavailable) onRecovered?.call();
                  },
                  child: const Text('Fix'),
                ),
              ]),
            ),
      ]),
    );
  }
}

/// The recovery screen on its own; closes once the module is back.
class _RecoveryPage extends StatefulWidget {
  const _RecoveryPage(this.module);
  final ModuleId module;

  @override
  State<_RecoveryPage> createState() => _RecoveryPageState();
}

class _RecoveryPageState extends State<_RecoveryPage> {
  late final _status = AppModules.instance.database(widget.module).status;

  @override
  void initState() {
    super.initState();
    _status.addListener(_closeWhenReady);
  }

  @override
  void dispose() {
    _status.removeListener(_closeWhenReady);
    super.dispose();
  }

  void _closeWhenReady() {
    if (_status.value == ModuleStatus.ready && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ModuleUnavailableScreen(widget.module);
}
