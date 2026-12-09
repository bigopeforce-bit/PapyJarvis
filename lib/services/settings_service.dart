import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Interaction mode of the home screen.
///
/// - [agent]: agent mode — tasks are executed on the device via the
///   observe → think → act loop (accessibility service required).
/// - [chat]: plain chatbot mode — messages get a conversational LLM reply,
///   no screen reading and no device actions.
/// - [papyjarvis]: PAPYJARVIS mode — hands-free voice-first autonomous agent & assistant
///   with live holographic Iron Man HUD animation, intelligent action/chat routing,
///   and full device control.
enum AppMode { agent, chat, papyjarvis }

/// Visual HUD display style for PAPYJARVIS mode.
///
/// - [arcReactor]: Arc Reactor (3D spherical consciousness core with gyroscopic armillary rings).
/// - [papyjarvis]: PapyJarvis (3D Iron Man hologram suit avatar with reactive telemetry).
enum PapyJarvisScreenStyle { arcReactor, papyjarvis }

/// Central, observable store for all user-configurable settings.
///
/// Backed by SharedPreferences. Access via [SettingsService.instance] after
/// calling [init] once at app start.
class SettingsService extends ChangeNotifier {
  SettingsService._();
  static final SettingsService instance = SettingsService._();

  SharedPreferences? _prefs;

  bool get isReady => _prefs != null;

  Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
    // Ensure system prompt is enabled so models always receive the agent action grammar
    if (_prefs?.getBool('ai_use_system_prompt') != true) {
      await _prefs?.setBool('ai_use_system_prompt', true);
    }
    // Step/token limits were removed: clear legacy values so they can
    // never resurface as caps.
    await _prefs?.remove('agent_max_steps');
    await _prefs?.remove('ai_max_tokens');
  }

  // ------------------------------------------------------------------
  // AI provider
  // ------------------------------------------------------------------

  /// Well-known OpenAI-compatible providers.
  static const Map<String, ({String label, String baseUrl, String model})>
  providers = {
    'kilo_free': (
      label: 'Kilo Auto (free, no key)',
      baseUrl: 'https://api.kilo.ai/api/gateway',
      model: 'kilo-auto/free',
    ),
    'pollinations': (
      label: 'Pollinations (free, no key)',
      baseUrl: 'https://text.pollinations.ai/openai',
      model: 'openai',
    ),
    'deepseek': (
      label: 'DeepSeek',
      baseUrl: 'https://api.deepseek.com/v1',
      model: 'deepseek-chat',
    ),
    'openai': (
      label: 'OpenAI',
      baseUrl: 'https://api.openai.com/v1',
      model: 'gpt-4o-mini',
    ),
    'gemini': (
      label: 'Google Gemini',
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
      model: 'gemini-2.0-flash',
    ),
    'openrouter': (
      label: 'OpenRouter',
      baseUrl: 'https://openrouter.ai/api/v1',
      model: 'openai/gpt-4o-mini',
    ),
    'nvidia': (
      label: 'NVIDIA NIM',
      baseUrl: 'https://integrate.api.nvidia.com/v1',
      model: 'meta/llama-3.3-70b-instruct',
    ),
    'ollama': (
      label: 'Ollama (local)',
      baseUrl: 'http://127.0.0.1:11434/v1',
      model: 'llama3.2',
    ),
    'custom': (label: 'Custom (OpenAI-compatible)', baseUrl: '', model: ''),
  };

  /// Default is Kilo Auto: free, no signup, no API key.
  /// (Free public gateway; availability can vary, so Pollinations remains fallback.)
  String get provider => _prefs?.getString('ai_provider') ?? 'kilo_free';
  Future<void> setProvider(String value) async {
    await _prefs?.setString('ai_provider', value);
    final preset = providers[value];
    if (preset != null && preset.baseUrl.isNotEmpty) {
      await _prefs?.setString('ai_base_url', preset.baseUrl);
      await _prefs?.setString('ai_model', preset.model);
    }
    notifyListeners();
  }

  String get baseUrl =>
      _prefs?.getString('ai_base_url') ??
      providers[provider]?.baseUrl ??
      providers['deepseek']!.baseUrl;
  Future<void> setBaseUrl(String value) async {
    await _prefs?.setString('ai_base_url', value.trim());
    notifyListeners();
  }

  String get apiKey => _prefs?.getString('ai_api_key') ?? '';
  Future<void> setApiKey(String value) async {
    await _prefs?.setString('ai_api_key', value.trim());
    notifyListeners();
  }

  String get model =>
      _prefs?.getString('ai_model') ??
      providers[provider]?.model ??
      'deepseek-chat';
  Future<void> setModel(String value) async {
    await _prefs?.setString('ai_model', value.trim());
    notifyListeners();
  }

  double get temperature => _prefs?.getDouble('ai_temperature') ?? 0.2;
  Future<void> setTemperature(double value) async {
    await _prefs?.setDouble('ai_temperature', value.clamp(0.0, 2.0));
    notifyListeners();
  }

  bool get useSystemPrompt => _prefs?.getBool('ai_use_system_prompt') ?? true;
  Future<void> setUseSystemPrompt(bool value) async {
    await _prefs?.setBool('ai_use_system_prompt', value);
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // Agent loop
  // ------------------------------------------------------------------

  /// Delay between loop iterations, lets the UI settle after each action.
  int get stepDelayMs => _prefs?.getInt('agent_step_delay_ms') ?? 1200;
  Future<void> setStepDelayMs(int value) async {
    await _prefs?.setInt('agent_step_delay_ms', value.clamp(200, 10000));
    notifyListeners();
  }

  bool get skillsEnabled => _prefs?.getBool('agent_skills_enabled') ?? true;
  Future<void> setSkillsEnabled(bool value) async {
    await _prefs?.setBool('agent_skills_enabled', value);
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // Telegram
  // ------------------------------------------------------------------

  bool get telegramEnabled => _prefs?.getBool('telegram_enabled') ?? false;
  Future<void> setTelegramEnabled(bool value) async {
    await _prefs?.setBool('telegram_enabled', value);
    notifyListeners();
  }

  String get telegramToken => _prefs?.getString('telegram_token') ?? '';
  Future<void> setTelegramToken(String value) async {
    await _prefs?.setString('telegram_token', value.trim());
    notifyListeners();
  }

  /// Chat ids allowed to control the device. Empty = the first chat that
  /// messages the bot becomes the owner (and is remembered).
  List<String> get telegramAllowedChats =>
      _prefs?.getStringList('telegram_allowed_chats') ?? const [];
  Future<void> setTelegramAllowedChats(List<String> value) async {
    await _prefs?.setStringList('telegram_allowed_chats', value);
    notifyListeners();
  }

  String get telegramOwnerChatId =>
      _prefs?.getString('telegram_owner_chat') ?? '';
  Future<void> setTelegramOwnerChatId(String value) async {
    await _prefs?.setString('telegram_owner_chat', value.trim());
    notifyListeners();
  }

  int get telegramUpdateOffset => _prefs?.getInt('telegram_offset') ?? 0;
  Future<void> setTelegramUpdateOffset(int value) async {
    await _prefs?.setInt('telegram_offset', value);
  }

  // ------------------------------------------------------------------
  // ------------------------------------------------------------------
  // Interaction mode
  // ------------------------------------------------------------------

  /// Whether the home screen sends messages to the agent loop
  /// ([AppMode.agent]), treats them as plain conversation
  /// ([AppMode.chat]), or enters voice-first hands-free ([AppMode.papyjarvis]).
  AppMode get appMode {
    final raw = _prefs?.getString('ui_app_mode') ?? 'agent';
    if (raw == 'genie') return AppMode.agent;
    return AppMode.values.firstWhere(
      (m) => m.name == raw,
      orElse: () => AppMode.agent,
    );
  }

  Future<void> setAppMode(AppMode mode) async {
    await _prefs?.setString('ui_app_mode', mode.name);
    notifyListeners();
  }

  // Appearance, voice & onboarding
  // ------------------------------------------------------------------

  /// Visual HUD display style for PAPYJARVIS mode.
  /// Options: [PapyJarvisScreenStyle.arcReactor] ("Arc Reactor"), [PapyJarvisScreenStyle.papyjarvis] ("PapyJarvis").
  PapyJarvisScreenStyle get papyjarvisScreenStyle {
    final raw = _prefs?.getString('papyjarvis_screen_style') ?? 'arcReactor';
    return PapyJarvisScreenStyle.values.firstWhere(
      (s) => s.name == raw,
      orElse: () => PapyJarvisScreenStyle.arcReactor,
    );
  }

  Future<void> setPapyJarvisScreenStyle(PapyJarvisScreenStyle value) async {
    await _prefs?.setString('papyjarvis_screen_style', value.name);
    notifyListeners();
  }

  /// Whether PAPYJARVIS listens continuously like Google Home without tapping.
  bool get papyjarvisAlwaysOn => _prefs?.getBool('papyjarvis_always_on') ?? true;
  Future<void> setPapyJarvisAlwaysOn(bool value) async {
    await _prefs?.setBool('papyjarvis_always_on', value);
    notifyListeners();
  }

  /// Voice profile: 'paul' (British PapyJarvis), 'friday' (Irish), 'stark' (US), 'kip' (Deep), 'cortana' (Smooth).
  String get papyjarvisVoice => _prefs?.getString('papyjarvis_voice') ?? 'paul';
  Future<void> setPapyJarvisVoice(String value) async {
    await _prefs?.setString('papyjarvis_voice', value);
    notifyListeners();
  }

  /// Studio Neural Voice (Edge-TTS) for ultra-realistic human speech.
  /// Defaults to en-GB-RyanNeural (Paul Bettany British PAPYJARVIS style).
  String get papyjarvisNeuralVoice =>
      _prefs?.getString('papyjarvis_neural_voice') ?? 'en-GB-RyanNeural';
  Future<void> setPapyJarvisNeuralVoice(String value) async {
    await _prefs?.setString('papyjarvis_neural_voice', value);
    notifyListeners();
  }

  /// Whether to prioritize ultra-realistic neural human voices over offline TTS.
  bool get useNeuralVoice =>
      _prefs?.getBool('papyjarvis_use_neural_voice') ?? true;
  Future<void> setUseNeuralVoice(bool value) async {
    await _prefs?.setBool('papyjarvis_use_neural_voice', value);
    notifyListeners();
  }

  /// Speech recognition language/locale. Default: Yoruba (Nigeria).
  String get speechLanguage => _prefs?.getString('speech_language') ?? 'yo-NG';
  Future<void> setSpeechLanguage(String value) async {
    await _prefs?.setString('speech_language', value.trim());
    notifyListeners();
  }

  /// Self-evolving skills & workflows like Hermes Agent.
  bool get papyjarvisWorkflowsEnabled =>
      _prefs?.getBool('papyjarvis_workflows_enabled') ?? true;
  Future<void> setPapyJarvisWorkflowsEnabled(bool value) async {
    await _prefs?.setBool('papyjarvis_workflows_enabled', value);
    notifyListeners();
  }

  /// Local-First Privacy Mode: forces on-device processing via local Ollama
  /// (127.0.0.1:11434) and offline voice synthesis, zero cloud data leakage.
  bool get localFirstPrivacyMode =>
      _prefs?.getBool('local_first_privacy_mode') ?? false;
  Future<void> setLocalFirstPrivacyMode(bool value) async {
    await _prefs?.setBool('local_first_privacy_mode', value);
    if (value) {
      await setProvider('ollama');
      await setUseNeuralVoice(false);
    }
    notifyListeners();
  }

  /// Permission system: prompts for explicit confirmation before high-risk operations
  /// (e.g. sending messages, placing calls, deleting data, purchases).
  bool get confirmRiskyActions =>
      _prefs?.getBool('confirm_risky_actions') ?? true;
  Future<void> setConfirmRiskyActions(bool value) async {
    await _prefs?.setBool('confirm_risky_actions', value);
    notifyListeners();
  }

  /// Offline fallback: simple on-device commands (volume, brightness, torch,
  /// time, calculator, to-dos) are handled locally without any network or
  /// LLM call. Enabled by default; only a safety/privacy switch — nothing
  /// leaves the device either way.
  bool get offlineFallbackEnabled =>
      _prefs?.getBool('papyjarvis_offline_fallback') ?? true;
  Future<void> setOfflineFallbackEnabled(bool value) async {
    await _prefs?.setBool('papyjarvis_offline_fallback', value);
    notifyListeners();
  }

  /// Whether PapyJarvis may quietly check GitHub Releases for a newer build
  /// (manual "Check for updates" in Settings always works regardless).
  bool get autoCheckUpdates =>
      _prefs?.getBool('papyjarvis_auto_check_updates') ?? true;
  Future<void> setAutoCheckUpdates(bool value) async {
    await _prefs?.setBool('papyjarvis_auto_check_updates', value);
    notifyListeners();
  }

  /// Persisted Sentry armed state (user intent). Used only by the
  /// self-healing watchdog to re-arm Sentry after a restart/crash.
  /// Never enables covert monitoring by itself.
  bool get sentryArmed => _prefs?.getBool('papyjarvis_sentry_armed') ?? false;
  Future<void> setSentryArmed(bool value) async {
    await _prefs?.setBool('papyjarvis_sentry_armed', value);
    notifyListeners();
  }

  /// Silent self-healing watchdog: periodically ensures enabled
  /// PapyJarvis services (always-on/mic, Telegram polling, Sentry
  /// re-arm) are running. On by default; no activity logging or
  /// exfiltration.
  bool get watchdogEnabled => _prefs?.getBool('papyjarvis_watchdog_enabled') ?? true;
  Future<void> setWatchdogEnabled(bool value) async {
    await _prefs?.setBool('papyjarvis_watchdog_enabled', value);
    notifyListeners();
  }

  /// Sentry (user-armed anti-theft) alert controls. Transparent, on-device.
  /// When silent alarm is on, Sentry does NOT speak a deterrence phrase on
  /// breach (it still records the breach and can send a Telegram alert).
  bool get sentrySilentAlarm =>
      _prefs?.getBool('papyjarvis_sentry_silent_alarm') ?? false;
  Future<void> setSentrySilentAlarm(bool value) async {
    await _prefs?.setBool('papyjarvis_sentry_silent_alarm', value);
    notifyListeners();
  }

  /// Whether Sentry sends the breach alert/photo to the paired Telegram chat.
  bool get sentryTelegramAlert =>
      _prefs?.getBool('papyjarvis_sentry_telegram_alert') ?? true;
  Future<void> setSentryTelegramAlert(bool value) async {
    await _prefs?.setBool('papyjarvis_sentry_telegram_alert', value);
    notifyListeners();
  }

  DateTime? get lastUpdateCheckAt {
    final raw = _prefs?.getString('papyjarvis_last_update_check');
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> setLastUpdateCheckAt(DateTime value) async {
    await _prefs?.setString(
      'papyjarvis_last_update_check',
      value.toIso8601String(),
    );
  }

  ThemeMode get themeMode {
    final raw = _prefs?.getString('ui_theme_mode') ?? 'system';
    return ThemeMode.values.firstWhere(
      (m) => m.name == raw,
      orElse: () => ThemeMode.system,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _prefs?.setString('ui_theme_mode', mode.name);
    notifyListeners();
  }

  bool get onboardingComplete =>
      _prefs?.getBool('onboarding_complete') ?? false;
  Future<void> setOnboardingComplete(bool value) async {
    await _prefs?.setBool('onboarding_complete', value);
    notifyListeners();
  }

  /// Whether the assistant should speak results aloud via TTS.
  bool get voiceFeedback => _prefs?.getBool('voice_feedback') ?? false;
  Future<void> setVoiceFeedback(bool value) async {
    await _prefs?.setBool('voice_feedback', value);
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // Advanced Features: Smart Home, Commute, PapyJarvis Eye, Macro Recorder
  // ------------------------------------------------------------------

  /// Smart Home / Home Assistant URL (e.g. http://192.168.1.100:8123)
  String get homeAssistantUrl =>
      _prefs?.getString('smart_home_ha_url') ?? 'http://homeassistant.local:8123';
  Future<void> setHomeAssistantUrl(String value) async {
    await _prefs?.setString('smart_home_ha_url', value.trim());
    notifyListeners();
  }

  /// Home Assistant Long-Lived Access Token
  String get homeAssistantToken =>
      _prefs?.getString('smart_home_ha_token') ?? '';
  Future<void> setHomeAssistantToken(String value) async {
    await _prefs?.setString('smart_home_ha_token', value.trim());
    notifyListeners();
  }

  /// Whether Smart Home integration is enabled
  bool get smartHomeEnabled =>
      _prefs?.getBool('smart_home_enabled') ?? true;
  Future<void> setSmartHomeEnabled(bool value) async {
    await _prefs?.setBool('smart_home_enabled', value);
    notifyListeners();
  }

  /// Default Smart Home entity ID (e.g. light.living_room)
  String get smartHomeDefaultEntity =>
      _prefs?.getString('smart_home_default_entity') ?? 'light.living_room';
  Future<void> setSmartHomeDefaultEntity(String value) async {
    await _prefs?.setString('smart_home_default_entity', value.trim());
    notifyListeners();
  }

  /// Commute: Home address / origin
  String get commuteHomeAddress =>
      _prefs?.getString('commute_home_address') ?? 'Downtown';
  Future<void> setCommuteHomeAddress(String value) async {
    await _prefs?.setString('commute_home_address', value.trim());
    notifyListeners();
  }

  /// Commute: Work / standard destination address
  String get commuteWorkAddress =>
      _prefs?.getString('commute_work_address') ?? 'Tech Park';
  Future<void> setCommuteWorkAddress(String value) async {
    await _prefs?.setString('commute_work_address', value.trim());
    notifyListeners();
  }

  /// Commute travel mode: 'driving', 'transit', 'walking', 'cycling'
  String get commuteMode =>
      _prefs?.getString('commute_mode') ?? 'driving';
  Future<void> setCommuteMode(String value) async {
    await _prefs?.setString('commute_mode', value);
    notifyListeners();
  }

  /// Proactive Commute & Traffic warnings before meetings
  bool get proactiveCommuteEnabled =>
      _prefs?.getBool('proactive_commute_enabled') ?? true;
  Future<void> setProactiveCommuteEnabled(bool value) async {
    await _prefs?.setBool('proactive_commute_enabled', value);
    notifyListeners();
  }

  /// PapyJarvis Eye Multimodal Camera Perception
  bool get papyjarvisEyeEnabled =>
      _prefs?.getBool('papyjarvis_eye_enabled') ?? true;
  Future<void> setPapyJarvisEyeEnabled(bool value) async {
    await _prefs?.setBool('papyjarvis_eye_enabled', value);
    notifyListeners();
  }

  /// Autonomous Macro Recorder
  bool get macroRecorderEnabled =>
      _prefs?.getBool('macro_recorder_enabled') ?? true;
  Future<void> setMacroRecorderEnabled(bool value) async {
    await _prefs?.setBool('macro_recorder_enabled', value);
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // Autonomous Proactive Vocalization & Scheduled Nudges
  // ------------------------------------------------------------------

  /// Master switch: whether PAPYJARVIS can speak up proactively on its own
  bool get papyjarvisAutoSpeakEnabled =>
      _prefs?.getBool('papyjarvis_auto_speak_enabled') ?? true;
  Future<void> setPapyJarvisAutoSpeakEnabled(bool value) async {
    await _prefs?.setBool('papyjarvis_auto_speak_enabled', value);
    notifyListeners();
  }

  /// Whether PAPYJARVIS automatically opens a hands-free confirmation window
  /// ("Yes" or "No") after asking a proactive question
  bool get proactiveVoiceConfirmationEnabled =>
      _prefs?.getBool('proactive_voice_confirmation_enabled') ?? true;
  Future<void> setProactiveVoiceConfirmationEnabled(bool value) async {
    await _prefs?.setBool('proactive_voice_confirmation_enabled', value);
    notifyListeners();
  }

  /// Proactive Bedtime / Night Mode prompt (around 9:30 PM - 11 PM)
  bool get proactiveNightModePrompt =>
      _prefs?.getBool('proactive_night_mode_prompt') ?? true;
  Future<void> setProactiveNightModePrompt(bool value) async {
    await _prefs?.setBool('proactive_night_mode_prompt', value);
    notifyListeners();
  }

  /// Proactive Morning Briefing prompt (around 7:30 AM - 9 AM)
  bool get proactiveMorningBriefingPrompt =>
      _prefs?.getBool('proactive_morning_briefing_prompt') ?? true;
  Future<void> setProactiveMorningBriefingPrompt(bool value) async {
    await _prefs?.setBool('proactive_morning_briefing_prompt', value);
    notifyListeners();
  }

  /// Proactive Study & Focus Protocol prompt (afternoon study session)
  bool get proactiveStudyPrompt =>
      _prefs?.getBool('proactive_study_prompt') ?? true;
  Future<void> setProactiveStudyPrompt(bool value) async {
    await _prefs?.setBool('proactive_study_prompt', value);
    notifyListeners();
  }

  /// Proactive Remaining Tasks Review (late afternoon agenda check)
  bool get proactiveTaskReminderPrompt =>
      _prefs?.getBool('proactive_task_reminder_prompt') ?? true;
  Future<void> setProactiveTaskReminderPrompt(bool value) async {
    await _prefs?.setBool('proactive_task_reminder_prompt', value);
    notifyListeners();
  }

  /// Proactive Upcoming Meeting Reminders (15-30m before calendar events)
  bool get proactiveMeetingReminders =>
      _prefs?.getBool('proactive_meeting_reminders') ?? true;
  Future<void> setProactiveMeetingReminders(bool value) async {
    await _prefs?.setBool('proactive_meeting_reminders', value);
    notifyListeners();
  }

  /// Proactive Low Battery Warning (< 20%)
  bool get proactiveBatteryAlert =>
      _prefs?.getBool('proactive_battery_alert') ?? true;
  Future<void> setProactiveBatteryAlert(bool value) async {
    await _prefs?.setBool('proactive_battery_alert', value);
    notifyListeners();
  }
}
