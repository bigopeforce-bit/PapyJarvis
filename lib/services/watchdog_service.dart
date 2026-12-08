import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'papyjarvis_service.dart';
import 'screen_automation_service.dart';
import 'sentry_service.dart';
import 'settings_service.dart';
import 'telegram_service.dart';

/// Silent self-healing watchdog for PapyJarvis-owned services only.
///
/// It periodically verifies that the features the user enabled are
/// actually running and restarts them when they are not (hands-free
/// always-on listening + mic foreground service, Telegram polling,
/// and Sentry re-arm when it was previously armed by the user).
///
/// It never monitors unlocks/PINs, never captures photos/audio on its
/// own, and never logs or exfiltrates user activity. It only emits
/// debug logs.
class WatchdogService with WidgetsBindingObserver {
  WatchdogService._();
  static final WatchdogService instance = WatchdogService._();

  Timer? _timer;
  bool _healing = false;
  bool _started = false;
  DateTime? _lastHeal;

  bool get isRunning => _timer != null;

  void start({Duration interval = const Duration(seconds: 60)}) {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) => unawaited(healNow(reason: 'tick')));
    // Run once shortly after boot so a cold start self-heals quickly.
    unawaited(Future<void>.delayed(const Duration(seconds: 5), () {
      unawaited(healNow(reason: 'startup'));
    }));
    debugPrint('[Watchdog] started (interval=${interval.inSeconds}s)');
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    if (_started) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _started = false;
    debugPrint('[Watchdog] stopped');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(healNow(reason: 'resume'));
    }
  }

  /// Runs one silent health pass. Safe to call often; concurrent passes
  /// are collapsed.
  Future<void> healNow({String reason = 'manual'}) async {
    if (_healing) return;
    final settings = SettingsService.instance;
    if (!settings.watchdogEnabled && reason != 'manual') return;
    _healing = true;
    try {
      final issues = <String>[];

      // 1) Hands-free always-on: mic foreground service + listening.
      if (settings.papyjarvisAlwaysOn) {
        try {
          await ScreenAutomationService.instance.startMicForegroundService();
          PapyJarvisService.instance.ensureAlwaysOnRunning();
          issues.add('always-on ensured');
        } catch (e) {
          debugPrint('[Watchdog] always-on heal failed: $e');
        }
      }

      // 2) Telegram remote control polling.
      if (settings.telegramEnabled && settings.telegramToken.isNotEmpty) {
        final telegram = TelegramService.instance;
        if (!telegram.isRunning) {
          try {
            await telegram.start();
            issues.add('telegram restarted');
          } catch (e) {
            debugPrint('[Watchdog] telegram heal failed: $e');
          }
        }
      }

      // 3) Re-arm Sentry only if the user had it armed (persisted flag).
      //    Never arms it on its own; this only restores a user-armed state.
      //    Silent so the watchdog never speaks/alerts on its own.
      if (settings.sentryArmed && !SentryService.instance.isArmed) {
        try {
          final ok = await SentryService.instance.armSentry(silent: true);
          if (ok) {
            issues.add('sentry re-armed');
          } else {
            debugPrint('[Watchdog] sentry re-arm returned false');
          }
        } catch (e) {
          debugPrint('[Watchdog] sentry heal failed: $e');
        }
      }

      _lastHeal = DateTime.now();
      if (issues.isNotEmpty) {
        debugPrint('[Watchdog] heal($reason): ${issues.join(', ')}');
      }
    } catch (e) {
      debugPrint('[Watchdog] heal($reason) error: $e');
    } finally {
      _healing = false;
    }
  }

  DateTime? get lastHeal => _lastHeal;
}
