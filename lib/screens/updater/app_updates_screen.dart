import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/app_update_service.dart';
import '../../services/settings_service.dart';

/// In-app update checker against GitHub Releases
/// (bigopeforce-bit/PapyJarvis).
///
/// Shows the installed version, checks for a newer release, and offers
/// the release APK / release page. Tapping download opens the browser —
/// Android still asks the user to confirm the install itself.
class AppUpdatesScreen extends StatefulWidget {
  const AppUpdatesScreen({super.key});

  @override
  State<AppUpdatesScreen> createState() => _AppUpdatesScreenState();
}

class _AppUpdatesScreenState extends State<AppUpdatesScreen> {
  final _updater = AppUpdateService.instance;

  String? _currentVersion;
  AppUpdateCheckResult? _result;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadCurrentVersion();
    if (SettingsService.instance.autoCheckUpdates) {
      _check();
    }
  }

  Future<void> _loadCurrentVersion() async {
    final version = await _updater.currentVersion();
    if (mounted) setState(() => _currentVersion = version);
  }

  Future<void> _check() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _updater.checkForUpdate();
      if (!mounted) return;
      setState(() {
        _result = result;
        _currentVersion = result.currentVersion;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not check for updates: $e';
        _loading = false;
      });
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final launched =
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open that link.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final update = _result?.update;
    final lastChecked = SettingsService.instance.lastUpdateCheckAt;

    return Scaffold(
      appBar: AppBar(title: const Text('App Updates')),
      body: ListView(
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
                        Icons.system_update_alt_rounded,
                        color: theme.colorScheme.primary,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Installed: ${_currentVersion ?? '…'}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    icon: _loading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(
                      _loading ? 'Checking…' : 'Check for updates',
                    ),
                    onPressed: _loading ? null : _check,
                  ),
                  if (lastChecked != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Last checked ${DateFormat('MMM d, yyyy h:mm a').format(lastChecked)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            )
          else if (_loading && _result == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (update != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.new_releases_outlined,
                          color: Colors.green,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'PapyJarvis ${update.latestVersion} is available',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (update.publishedAt != null)
                      Text(
                        'Released ${DateFormat('MMMM d, yyyy').format(update.publishedAt!)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    if (update.notes.trim().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Release notes',
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      SelectableText(
                        update.notes,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        if (update.apkUrl != null)
                          FilledButton.icon(
                            icon: const Icon(Icons.download_rounded, size: 18),
                            label: const Text('Download APK'),
                            onPressed: () => _openUrl(update.apkUrl!),
                          ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.open_in_new_rounded, size: 18),
                          label: const Text('View release'),
                          onPressed: () => _openUrl(update.releaseUrl),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'After downloading, Android will ask you to confirm installing the update.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            )
          else if (_result != null)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_outline, color: Colors.green),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'You are up to date. No newer PapyJarvis release found.',
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
