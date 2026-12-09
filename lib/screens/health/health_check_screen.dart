import 'package:flutter/material.dart';

import '../../services/app_update_service.dart';
import '../../services/permission_manager_service.dart';
import '../../services/settings_service.dart';
import '../../services/watchdog_service.dart';
import '../../services/papyjarvis_service.dart';
import '../../services/sentry_service.dart';
import '../settings/settings_screen.dart';
import '../updater/app_updates_screen.dart';

/// One-tap health check for everything PapyJarvis needs to run well:
/// runtime permissions (with one-tap fixes), AI provider configuration,
/// guardrails, offline fallback, update checking and the installed version.
///
/// Reuses [PermissionManagerService] so the checks here and on the
/// Permissions screen can never drift apart.
class HealthCheckScreen extends StatefulWidget {
  const HealthCheckScreen({super.key});

  @override
  State<HealthCheckScreen> createState() => _HealthCheckScreenState();
}

class _HealthCheckScreenState extends State<HealthCheckScreen>
    with WidgetsBindingObserver {
  final _permissions = PermissionManagerService.instance;
  final _settings = SettingsService.instance;

  String? _version;
  bool _checkingVersion = false;
  bool _runningSelfSetup = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _permissions.refresh();
    _loadVersion();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _permissions.refresh();
    }
  }

  Future<void> _loadVersion() async {
    setState(() => _checkingVersion = true);
    final version = await AppUpdateService.instance.currentVersion();
    if (mounted) {
      setState(() {
        _version = version;
        _checkingVersion = false;
      });
    }
  }

  Future<void> _runSelfSetup() async {
    setState(() => _runningSelfSetup = true);
    try {
      final report = await PapyJarvisService.instance.runSelfSetup();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(report), duration: const Duration(seconds: 6)),
      );
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Self-setup failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _runningSelfSetup = false);
    }
  }

  bool get _aiConfigured {
    final baseUrl = _settings.baseUrl.trim();
    if (baseUrl.isEmpty) return false;
    // Local/free-no-key providers work without an API key.
    final p = _settings.provider;
    if (p == 'ollama' || p == 'pollinations' || p == 'kilo_free' || p == 'kilo') {
      return true;
    }
    if (baseUrl.contains('pollinations.ai') || baseUrl.contains('kilo.ai')) return true;
    return _settings.apiKey.trim().isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Health Check'),
        actions: [
          IconButton(
            tooltip: 'Re-run health check',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              _permissions.refresh();
              _loadVersion();
            },
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([_permissions, _settings, SentryService.instance]),
        builder: (context, _) {
          if (_permissions.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          final granted = _permissions.grantedCount;
          final total = _permissions.totalCount;
          final ratio = total == 0 ? 0.0 : granted / total;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.health_and_safety_outlined,
                            color: theme.colorScheme.primary,
                            size: 28,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '$granted of $total permissions active',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 6,
                          backgroundColor:
                              theme.colorScheme.surfaceContainerHighest,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            ratio == 1.0
                                ? Colors.green
                                : theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        ratio == 1.0
                            ? 'PapyJarvis is fully equipped. Nice work, sir.'
                            : 'Tap “Fix” on anything missing — mic, accessibility, overlay and battery access matter most for hands-free mode.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          FilledButton.icon(
                            onPressed: _runningSelfSetup ? null : _runSelfSetup,
                            icon: _runningSelfSetup
                                ? const SizedBox(
                                    width: 16, height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.auto_fix_high),
                            label: Text(_runningSelfSetup ? 'Setting up…' : 'Run self-setup'),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Applies safe defaults (watchdog, always-on, offline fallback, free provider if no key).',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Chip(
                            avatar: Icon(
                              SentryService.instance.isArmed ? Icons.shield : Icons.shield_outlined,
                              size: 18,
                              color: SentryService.instance.isArmed ? Colors.green : null,
                            ),
                            label: Text(SentryService.instance.isArmed ? 'Sentry: ARMED' : 'Sentry: standby'),
                          ),
                          Chip(
                            avatar: Icon(
                              _settings.watchdogEnabled ? Icons.health_and_safety : Icons.health_and_safety_outlined,
                              size: 18,
                              color: _settings.watchdogEnabled ? Colors.green : null,
                            ),
                            label: Text(_settings.watchdogEnabled ? 'Watchdog: on' : 'Watchdog: off'),
                          ),
                          Chip(
                            avatar: const Icon(Icons.smart_toy_outlined, size: 18),
                            label: Text('AI: ${_settings.provider}'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _sectionTitle(theme, 'Permissions'),
              for (final p in _permissions.permissions) ...[
                Card(
                  child: ListTile(
                    leading: Icon(
                      p.isGranted ? Icons.check_circle : p.icon,
                      color: p.isGranted
                          ? Colors.green
                          : theme.colorScheme.primary,
                    ),
                    title: Text(p.title),
                    subtitle: Text(p.description),
                    trailing: p.isGranted
                        ? const Chip(label: Text('OK'))
                        : FilledButton.tonal(
                            onPressed: () =>
                                _permissions.requestPermission(p.type),
                            child: Text(
                              p.isSystemSettingsOnly ? 'Open' : 'Fix',
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 12),
              _sectionTitle(theme, 'Brain, safety & updates'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        _aiConfigured
                            ? Icons.check_circle
                            : Icons.warning_amber_rounded,
                        color: _aiConfigured
                            ? Colors.green
                            : theme.colorScheme.primary,
                      ),
                      title: const Text('AI provider'),
                      subtitle: Text(
                        _aiConfigured
                            ? '${_settings.provider} • ${_settings.model}'
                            : 'No API key saved yet — PapyJarvis can still run offline commands, but chat and automation need a brain.',
                      ),
                      trailing: _aiConfigured
                          ? null
                          : FilledButton.tonal(
                              onPressed: () => _push(const SettingsScreen()),
                              child: const Text('Fix'),
                            ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.shield_outlined),
                      title: const Text('Confirm risky actions'),
                      subtitle: const Text(
                        'Ask before sending, paying, calling or deleting. See Guardrails & Audit Log.',
                      ),
                      value: _settings.confirmRiskyActions,
                      onChanged: (v) =>
                          _settings.setConfirmRiskyActions(v),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.wifi_off_rounded),
                      title: const Text('Offline fallback commands'),
                      subtitle: const Text(
                        'Volume, brightness, torch, time, calculator and to-dos work with no network.',
                      ),
                      value: _settings.offlineFallbackEnabled,
                      onChanged: (v) =>
                          _settings.setOfflineFallbackEnabled(v),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.system_update_rounded),
                      title: const Text('Auto-check for updates'),
                      subtitle: const Text(
                        'Quietly check GitHub Releases when the updates screen opens.',
                      ),
                      value: _settings.autoCheckUpdates,
                      onChanged: (v) => _settings.setAutoCheckUpdates(v),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.health_and_safety_outlined),
                      title: const Text('Self-healing watchdog (silent)'),
                      subtitle: const Text(
                        'Periodically keeps PapyJarvis services running (hands-free/mic, Telegram polling, re-arms Sentry only if you armed it). No activity logging or recording.',
                      ),
                      value: _settings.watchdogEnabled,
                      onChanged: (v) async {
                        await _settings.setWatchdogEnabled(v);
                        if (v) {
                          WatchdogService.instance.start();
                          await WatchdogService.instance.healNow(reason: 'manual');
                        } else {
                          WatchdogService.instance.stop();
                        }
                        setState(() {});
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: const Text('PapyJarvis version'),
                      subtitle: Text(
                        _checkingVersion
                            ? 'Reading installed version…'
                            : (_version ?? 'unknown'),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _push(const AppUpdatesScreen()),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
            color: theme.colorScheme.primary,
          ),
        ),
      );

  void _push(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }
}
