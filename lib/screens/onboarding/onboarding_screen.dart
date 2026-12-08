import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../services/personality_service.dart';
import '../../services/screen_automation_service.dart';
import '../../services/settings_service.dart';
import '../../services/papyjarvis_service.dart';
import '../../theme/app_theme.dart';
import '../health/health_check_screen.dart';

/// Multi-page first-run guide: welcome, accessibility setup, AI provider
/// setup and runtime permissions.
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onFinished;
  const OnboardingScreen({super.key, required this.onFinished});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with WidgetsBindingObserver {
  final _pageController = PageController();
  final _automation = ScreenAutomationService.instance;
  final _settings = SettingsService.instance;
  final _apiKeyController = TextEditingController();

  int _page = 0;
  bool _serviceEnabled = false;
  String _provider = 'deepseek';
  PersonalityArchetype _archetype = PersonalityArchetype.papyjarvis;
  bool _selfSetupDone = false;
  bool _runningSelfSetup = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _provider = _settings.provider;
    _apiKeyController.text = _settings.apiKey;
    _refreshServiceState();
    _loadPersonality();
  }

  Future<void> _loadPersonality() async {
    await PersonalityService.instance.init();
    if (mounted) {
      setState(() => _archetype = PersonalityService.instance.archetype);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshServiceState();
  }

  Future<void> _refreshServiceState() async {
    final enabled = await _automation.isServiceEnabled();
    if (mounted) setState(() => _serviceEnabled = enabled);
  }

  void _next() {
    if (_page < 4) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finish();
    }
  }

  Future<void> _finish() async {
    await _settings.setOnboardingComplete(true);
    widget.onFinished();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Row(
                children: [
                  ...List.generate(
                    5,
                    (i) => Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        height: 4,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: i <= _page
                              ? theme.colorScheme.primary
                              : theme.colorScheme.outline
                                  .withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  _welcomePage(theme),
                  _accessibilityPage(theme),
                  _aiPage(theme),
                  _permissionsPage(theme),
                  _guardrailsPage(theme),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  if (_page > 0)
                    TextButton(
                      onPressed: () => _pageController.previousPage(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                      ),
                      child: const Text('Back'),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _next,
                    child: Text(_page == 4 ? 'Get Started' : 'Continue'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  Widget _pageShell(ThemeData theme,
      {required IconData icon,
      required String title,
      required String subtitle,
      required List<Widget> children}) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(icon, size: 32, color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 20),
          Text(title,
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5)),
          const SizedBox(height: 8),
          Text(subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant, height: 1.5)),
          const SizedBox(height: 24),
          ...children,
        ],
      ),
    );
  }

  Widget _welcomePage(ThemeData theme) {
    return _pageShell(
      theme,
      icon: Icons.shield_outlined,
      title: 'Meet PapyJarvis',
      subtitle: 'Your next-generation Stark autonomous AI companion & phone co-pilot. '
          'Voice-first intelligence, mid-air air gestures, live charging telemetry, '
          'and autonomous device automation.',
      children: [
        _featureRow(
          theme,
          Icons.record_voice_over_rounded,
          'Hands-Free Voice Intelligence',
          'Speak naturally with British neural voice, daily calendar & agenda briefings, and full phone actions.',
        ),
        _featureRow(
          theme,
          Icons.pan_tool_rounded,
          'Iron Man Zero-Touch Air Gestures',
          'Wave your hand in mid-air to skip music, hover to pause/play, or double-wave to capture screenshots.',
        ),
        _featureRow(
          theme,
          Icons.view_in_ar_rounded,
          'Dual 3D Hologram HUD',
          'Switch between the spinning Arc Reactor core and the 3D Iron Man hologram suit with reactive color shifts.',
        ),
        _featureRow(
          theme,
          Icons.security_rounded,
          'Cyber Defense & Sentry Mode',
          'Tactical anti-theft watchdog siren, Code Black emergency lockout, Wi-Fi device audit, and airspace radar.',
        ),
        _featureRow(
          theme,
          Icons.translate_rounded,
          'Polyglot Diplomat & Optical Solver',
          'Real-time spoken translation across 14+ languages and camera HUD solver for equations, code, and bills.',
        ),
      ],
    );
  }

  Widget _featureRow(
      ThemeData theme, IconData icon, String title, String body) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.black.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.20),
          width: 1.0,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: theme.colorScheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _accessibilityPage(ThemeData theme) {
    return _pageShell(
      theme,
      icon: Icons.accessibility_new_outlined,
      title: 'Enable screen control',
      subtitle: 'PapyJarvis works through an Android accessibility service. '
          'This is what lets it read the screen and tap buttons for you.',
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  _serviceEnabled
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color:
                      _serviceEnabled ? AppTheme.success : AppTheme.danger,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _serviceEnabled
                        ? 'PapyJarvis Screen Control is enabled'
                        : 'PapyJarvis Screen Control is OFF',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  tooltip: 'Re-check',
                  onPressed: _refreshServiceState,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _automation.openAccessibilitySettings(),
          icon: const Icon(Icons.settings_accessibility),
          label: const Text('Open Accessibility Settings'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _automation.openAppInfoSettings(),
          icon: const Icon(Icons.info_outline),
          label: const Text('Open App Info (Android 13+ restricted settings)'),
        ),
        const SizedBox(height: 16),
        Text(
          'On Android 13 and newer you may need to open App Info → ⋮ menu → '
          '"Allow restricted settings" first, then enable "PapyJarvis '
          'Screen Control" under Accessibility → Downloaded apps.',
          style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant, height: 1.5),
        ),
      ],
    );
  }
  Widget _aiPage(ThemeData theme) {
    return _pageShell(
      theme,
      icon: Icons.key_outlined,
      title: 'Connect an AI brain',
      subtitle: 'Pick an OpenAI-compatible provider and paste your API key. '
          'You can change this any time in Settings.',
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in SettingsService.providers.entries)
              ChoiceChip(
                label: Text(entry.value.label),
                selected: _provider == entry.key,
                onSelected: (_) {
                  setState(() => _provider = entry.key);
                  _settings.setProvider(entry.key);
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (_provider == 'ollama')
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Ollama runs fully on your machine — no API key needed. '
              'Start it with OLLAMA_HOST=0.0.0.0 ollama serve, then use '
              'adb reverse tcp:11434 tcp:11434 so the phone can reach it.',
              style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant, height: 1.5),
            ),
          ),
        TextField(
          controller: _apiKeyController,
          obscureText: true,
          onChanged: (v) => _settings.setApiKey(v),
          decoration: const InputDecoration(
            labelText: 'API key',
            hintText: 'sk-…',
            prefixIcon: Icon(Icons.vpn_key_outlined),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'The key is stored only on this device. The model can be changed '
          'later (default: ${_settings.model}).',
          style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant, height: 1.5),
        ),
      ],
    );
  }

  Widget _permissionsPage(ThemeData theme) {
    return _pageShell(
      theme,
      icon: Icons.verified_user_outlined,
      title: 'Optional permissions',
      subtitle: 'These unlock voice commands, the floating bubble, '
          'notifications and contact search. Skip anything you don\'t need.',
      children: [
        _permissionTile(
          theme,
          icon: Icons.mic_none,
          title: 'Microphone',
          subtitle: 'Speak tasks instead of typing them',
          onTap: () async {
          await Permission.microphone.request();
        },
        ),
        _permissionTile(
          theme,
          icon: Icons.notifications_none,
          title: 'Notifications',
          subtitle: 'Task progress and completion alerts',
          onTap: () async {
            await Permission.notification.request();
          },
        ),
        _permissionTile(
          theme,
          icon: Icons.contacts_outlined,
          title: 'Contacts',
          subtitle: '“Call Mom”-style commands',
          onTap: () async {
            await Permission.contacts.request();
          },
        ),
        _permissionTile(
          theme,
          icon: Icons.bubble_chart_outlined,
          title: 'Floating bubble',
          subtitle: 'Control the agent while using other apps',
          onTap: () async {
            await FlutterOverlayWindow.requestPermission();
          },
        ),
      ],
    );
  }

  Widget _guardrailsPage(ThemeData theme) {
    String labelFor(PersonalityArchetype archetype) {
      switch (archetype) {
        case PersonalityArchetype.papyjarvis:
          return 'PapyJarvis (Butler)';
        case PersonalityArchetype.mentor:
          return 'Mentor (Papy)';
        case PersonalityArchetype.companion:
          return 'Friend';
        case PersonalityArchetype.cyberpunk:
          return 'Cyberpunk';
        case PersonalityArchetype.executive:
          return 'Executive';
      }
    }

    return _pageShell(
      theme,
      icon: Icons.shield_outlined,
      title: 'Safety, personality & offline',
      subtitle: 'Choose how PapyJarvis sounds and behaves. '
          'You can change all of this later in Settings.',
      children: [
        Text(
          'Personality',
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final archetype in PersonalityArchetype.values)
              ChoiceChip(
                label: Text(labelFor(archetype)),
                selected: _archetype == archetype,
                onSelected: (_) async {
                  setState(() => _archetype = archetype);
                  await PersonalityService.instance.setArchetype(archetype);
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.shield_outlined),
          title: const Text('Confirm risky actions'),
          subtitle: const Text(
            'Ask before PapyJarvis sends, pays, calls or deletes anything. Per-app exceptions live in Settings → Guardrails & Audit Log.',
          ),
          value: _settings.confirmRiskyActions,
          onChanged: (v) async {
            await _settings.setConfirmRiskyActions(v);
            if (mounted) setState(() {});
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.wifi_off_rounded),
          title: const Text('Offline fallback commands'),
          subtitle: const Text(
            'Volume, brightness, torch, time, calculator and to-dos keep working with no network and no AI call.',
          ),
          value: _settings.offlineFallbackEnabled,
          onChanged: (v) async {
            await _settings.setOfflineFallbackEnabled(v);
            if (mounted) setState(() {});
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.system_update_rounded),
          title: const Text('Check for updates automatically'),
          subtitle: const Text(
            'Quietly check GitHub Releases for a newer PapyJarvis build.',
          ),
          value: _settings.autoCheckUpdates,
          onChanged: (v) async {
            await _settings.setAutoCheckUpdates(v);
            if (mounted) setState(() {});
          },
        ),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          icon: _runningSelfSetup
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(_selfSetupDone ? Icons.check_circle : Icons.auto_fix_high),
          label: Text(_runningSelfSetup ? 'Setting up…' : (_selfSetupDone ? 'Self-setup applied' : 'Run self-setup (recommended)')),
          onPressed: _runningSelfSetup ? null : () async {
            setState(() => _runningSelfSetup = true);
            try {
              final report = await PapyJarvisService.instance.runSelfSetup();
              if (!mounted) return;
              setState(() => _selfSetupDone = true);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(report), duration: const Duration(seconds: 5)),
              );
            } catch (e) {
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Self-setup failed: $e')),
              );
            } finally {
              if (mounted) setState(() => _runningSelfSetup = false);
            }
          },
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.health_and_safety_outlined),
          label: const Text('Run a health check now'),
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const HealthCheckScreen(),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _permissionTile(ThemeData theme,
      {required IconData icon,
      required String title,
      required String subtitle,
      required Future<void> Function() onTap}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(icon, color: theme.colorScheme.primary),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          try {
            await onTap();
          } catch (_) {}
        },
      ),
    );
  }
}
