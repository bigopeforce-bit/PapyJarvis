import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'personality_service.dart';
import 'settings_service.dart';
import 'telegram_service.dart';
import 'voice_service.dart';

/// Tactical Sentry Mode Anti-Theft Watchdog:
/// Uses device motion sensors to detect unauthorized phone handling,
/// captures silent front-camera telemetry, alerts the room,
/// and dispatches the intruder snapshot to the user's paired Telegram terminal.
class SentryService extends ChangeNotifier {
  SentryService._();
  static final SentryService instance = SentryService._();

  static const MethodChannel _channel = MethodChannel('com.papyjarvis/accessibility');

  bool _isArmed = false;
  bool get isArmed => _isArmed;

  bool _breachDetected = false;
  bool get breachDetected => _breachDetected;

  String? _lastBreachPhotoBase64;
  String? get lastBreachPhotoBase64 => _lastBreachPhotoBase64;

  DateTime? _lastBreachTime;
  DateTime? get lastBreachTime => _lastBreachTime;

  /// Handles incoming native sentry call dispatched by [NativeBridgeService].
  Future<void> handleNativeCall(MethodCall call) async {
    if (call.method == 'onSentryMovementDetected') {
      final args = call.arguments as Map?;
      final b64 = args?['base64']?.toString() ?? '';
      await _handleBreach(b64);
    }
  }

  Future<bool> armSentry({bool silent = false}) async {
    try {
      final success = await _channel.invokeMethod<bool>('startSentryMode') ?? false;
      _isArmed = success;
      _breachDetected = false;
      await SettingsService.instance.setSentryArmed(success);
      notifyListeners();

      if (success && !silent) {
        final msg = PersonalityService.instance.getSentryAck(arm: true);
        await VoiceService.instance.speak(msg);
      }
      return success;
    } catch (e) {
      debugPrint('[SentryService] Arm failed: $e');
      _isArmed = false;
      await SettingsService.instance.setSentryArmed(false);
      notifyListeners();
      return false;
    }
  }

  Future<bool> disarmSentry({bool silent = false}) async {
    try {
      await _channel.invokeMethod('stopSentryMode');
    } catch (e) {
      debugPrint('[SentryService] stopSentryMode channel warning: $e');
    }
    _isArmed = false;
    _breachDetected = false;
    await SettingsService.instance.setSentryArmed(false);
    notifyListeners();

    if (!silent) {
      final msg = PersonalityService.instance.getSentryAck(arm: false);
      await VoiceService.instance.speak(msg);
    }
    return true;
  }

  Future<void> toggleSentry() async {
    if (_isArmed) {
      await disarmSentry();
    } else {
      await armSentry();
    }
  }

  Future<void> _handleBreach(String photoBase64) async {
    if (!_isArmed) return;
    _breachDetected = true;
    _lastBreachPhotoBase64 = photoBase64.isNotEmpty ? photoBase64 : null;
    _lastBreachTime = DateTime.now();
    notifyListeners();

    HapticFeedback.heavyImpact();

    final settings = SettingsService.instance;

    // 1. Imposing vocal deterrence (can be silenced by the user; breach is
    //    still recorded and Telegram alert can still be sent).
    if (!settings.sentrySilentAlarm) {
      const alertSpeech =
          'Security violation detected. Spatial coordinates and facial telemetry logged and dispatched.';
      unawaited(VoiceService.instance.speak(alertSpeech));
    }

    // 2. Dispatch photo & breach coordinates to connected Telegram terminal
    //    (only if the user enabled Telegram alerts for Sentry).
    final ownerChat = settings.telegramOwnerChatId;
    if (settings.sentryTelegramAlert && ownerChat.isNotEmpty) {
      final timeFormatted = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());
      final caption = '🚨 *PapyJarvis SENTRY ALERT*\n'
          '⚠️ *Unauthorized Movement Detected!*\n'
          '⏱ *Timestamp*: $timeFormatted\n'
          '🛡 *Status*: Intruder snapshot acquired & logged.';

      if (photoBase64.isNotEmpty) {
        await TelegramService.instance.sendPhoto(ownerChat, photoBase64, caption: caption);
      } else {
        await TelegramService.instance.sendMessage(ownerChat, caption);
      }
    }
  }
}

