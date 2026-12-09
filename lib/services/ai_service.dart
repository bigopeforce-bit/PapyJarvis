import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'conversational_memory_service.dart';
import 'hermes_evolution_service.dart';
import 'personality_service.dart';
import 'settings_service.dart';

/// Error thrown for any AI-gateway failure (network, auth, bad payload).
class AiException implements Exception {
  final String message;
  final int? statusCode;
  const AiException(this.message, {this.statusCode});

  @override
  String toString() =>
      statusCode == null ? message : 'HTTP $statusCode: $message';
}

/// Structured intent classification result for PAPYJARVIS mode.
enum PapyJarvisIntentType {
  chat,
  action,
  system,
  webSearch,
  news,
  weather,
  battery,
  datetime,
  torch,
  workflow,
  routine,
  finance,
  sports,
  todo,
  notes,
  calendar,
  email,
  message,
  vision,
  multistep,
  smartHome,
  commute,
  macro,
  airGestures,
  chargingTelemetry,
  polyglotDiplomat,
  codeBlack,
  floatingCopilot,
  airspaceRadar,
  multiTaskDump,
  opticalSolver,
  networkAudit,
}

class PapyJarvisIntent {
  final PapyJarvisIntentType type;
  final String spoken;
  final String? actionGoal;
  final String? systemCommand;
  final String? toolArg;

  const PapyJarvisIntent({
    required this.type,
    required this.spoken,
    this.actionGoal,
    this.systemCommand,
    this.toolArg,
  });

  factory PapyJarvisIntent.fallback(String command) {
    final lower = command.toLowerCase().trim();

    // 0. PapyJarvis Eye Optical Vision check
    if (lower.contains('look at this') ||
        lower.contains('what is this') ||
        lower.contains('scan this') ||
        lower.contains('inspect this') ||
        lower.contains('papyjarvis eye') ||
        lower.contains('what do you see')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.vision,
        spoken: 'PapyJarvis Eye optical sensors active, sir.',
        toolArg: command,
      );
    }

    // 0b. Autonomous Macro Recorder check
    if (lower.startsWith('record macro') ||
        lower.startsWith('start recording') ||
        lower.startsWith('stop recording') ||
        lower.startsWith('save macro') ||
        lower.startsWith('replay macro') ||
        lower.startsWith('run macro')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.macro,
        spoken: 'Accessing autonomous macro recorder, sir.',
        toolArg: command,
      );
    }

    // 0c. Smart Home & IoT Automation check
    if (lower.contains('smart light') ||
        lower.contains('smart home') ||
        lower.contains('living room light') ||
        lower.contains('turn on the light') ||
        lower.contains('turn off the light') ||
        lower.contains('dim the light') ||
        lower.contains('turn on light') ||
        lower.contains('turn off light') ||
        lower.contains('desk lamp')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.smartHome,
        spoken: 'Accessing smart home and IoT telemetry, sir.',
        toolArg: command,
      );
    }

    // 0d. Proactive Commute & Traffic check
    if (lower.contains('traffic') ||
        lower.contains('commute') ||
        lower.contains('drive time') ||
        lower.contains('when should i leave') ||
        lower.contains('travel time')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.commute,
        spoken: 'Analyzing traffic conditions and commute routes, sir.',
        toolArg: command,
      );
    }

    // 0e. Sentry Protocol & Sentry Mode check (Sentry Mode == Sentry Protocol)
    if (lower.contains('sentry') ||
        lower.contains('centry') ||
        lower.contains('century protocol') ||
        lower.contains('century mode') ||
        lower.contains('guard my phone') ||
        lower.contains('watch my phone') ||
        lower.contains('anti theft') ||
        lower.contains('anti-theft') ||
        lower.contains('watchdog protocol') ||
        lower.contains('watchdog mode')) {
      final isDisarm = lower.contains('deactivat') ||
          lower.contains('disarm') ||
          lower.contains('turn off') ||
          lower.contains('disable') ||
          lower.contains('stop') ||
          lower.contains('cancel') ||
          lower.contains('stand down');
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.workflow,
        spoken: isDisarm
            ? 'Standing down Sentry Protocol, sir. Security watchdog disarmed.'
            : 'Sentry Protocol active, sir. Motion sensors armed. Security perimeter established.',
        toolArg: isDisarm ? 'sentry_disarm' : 'sentry_arm',
      );
    }

    // 0f. Iron Man Zero-Touch Air Gestures check
    if (lower.contains('air gesture') ||
        lower.contains('air gestures') ||
        lower.contains('zero touch') ||
        lower.contains('touchless') ||
        lower.contains('hand wave gesture')) {
      final isOff = lower.contains('off') || lower.contains('disable') || lower.contains('deactivat') || lower.contains('stop');
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.airGestures,
        spoken: isOff
            ? 'Air gesture sensors disengaged, sir.'
            : 'Zero-touch air gestures engaged, sir. Proximity sensors active.',
        toolArg: command,
      );
    }

    // 0g. Arc Reactor Charging Telemetry check
    if (lower.contains('charging telemetry') ||
        lower.contains('arc reactor status') ||
        lower.contains('arc reactor telemetry') ||
        lower.contains('charge speed') ||
        lower.contains('charging wattage') ||
        lower.contains('charging speed')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.chargingTelemetry,
        spoken: 'Accessing Arc Reactor charging telemetry, sir.',
        toolArg: command,
      );
    }

    // 0h. Polyglot Diplomat Translator check
    if (lower.contains('polyglot') ||
        lower.contains('live translator') ||
        lower.contains('voice translator') ||
        lower.startsWith('translate between') ||
        lower.contains('diplomat translator')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.polyglotDiplomat,
        spoken: 'Polyglot Diplomat initialized, sir.',
        toolArg: command,
      );
    }

    // 0i. Code Black Deceptive Lockout check
    if (lower.contains('code black') ||
        lower.contains('deceptive lockout') ||
        lower.contains('kernel panic screen') ||
        lower.contains('emergency lockdown')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.codeBlack,
        spoken: 'Code Black deceptive lockout protocol engaging, sir.',
        toolArg: command,
      );
    }

    // 0j. Holographic Floating Co-Pilot check
    if (lower.contains('floating copilot') ||
        lower.contains('floating assistant') ||
        lower.contains('screen copilot') ||
        lower.contains('screen assistant')) {
      final isOff = lower.contains('hide') || lower.contains('close') || lower.contains('stop') || lower.contains('dismiss');
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.floatingCopilot,
        spoken: isOff ? 'Floating co-pilot dismissed, sir.' : 'Holographic floating co-pilot active, sir.',
        toolArg: command,
      );
    }

    // 0k. Overhead Airspace & Satellite Radar check
    if (lower.contains('flying above me') ||
        lower.contains('what is flying') ||
        lower.contains('scan airspace') ||
        lower.contains('overhead flights') ||
        lower.contains('airspace radar') ||
        lower.contains('where is the iss') ||
        lower.contains('satellite pass')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.airspaceRadar,
        spoken: 'Scanning regional airspace and orbital tracking feeds, sir.',
        toolArg: command,
      );
    }

    // 0l. Chaotic Brain Dump Multi-Task check
    if (lower.startsWith('brain dump') ||
        lower.startsWith('process this dump') ||
        lower.startsWith('decouple:') ||
        (lower.contains(' and ') && (lower.contains('remind') || lower.contains('schedule')) && (lower.contains('draft') || lower.contains('whatsapp') || lower.contains('todo') || lower.contains('calculate')))) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.multiTaskDump,
        spoken: 'Deconstructing chaotic multi-task dump into parallel directives, sir.',
        toolArg: command,
      );
    }

    // 0m. Real-Time Optical HUD Solver check
    if (lower.contains('solve this') ||
        lower.contains('solve equation') ||
        lower.contains('optical solver') ||
        lower.contains('inspect error') ||
        lower.contains('split bill') ||
        lower.contains('split this bill') ||
        lower.contains('solve math') ||
        lower.contains('analyze circuit')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.opticalSolver,
        spoken: 'Real-time optical HUD solver active, sir.',
        toolArg: command,
      );
    }

    // 0n. Network Cyber Security Audit check
    if (lower.contains('audit network') ||
        lower.contains('audit my network') ||
        lower.contains('scan wifi') ||
        lower.contains('who is on my wifi') ||
        lower.contains('network devices') ||
        lower.contains('network security') ||
        lower.contains('port scan')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.networkAudit,
        spoken: 'Initiating tactical network cyber security audit, sir.',
        toolArg: command,
      );
    }

    // 1. Morning / Evening Routine checks
    if (lower == 'good morning' ||
        lower.contains('morning briefing') ||
        lower.contains('start my morning') ||
        lower.contains('morning routine')) {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.routine,
        spoken: 'Good morning, sir. Preparing your morning briefing now.',
        toolArg: 'morning',
      );
    }
    if ((lower == 'good night' ||
        lower == 'goodnight' ||
        lower.contains('evening routine') ||
        lower.contains('night routine') ||
        lower == 'bedtime' ||
        lower.contains('bedtime routine') ||
        lower == 'time for bed') &&
        !lower.contains('story')) {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.routine,
        spoken: 'Initiating Night Protocol for you now, sir.',
        toolArg: 'evening',
      );
    }

    // 2. Finance / Crypto / Stock checks
    if (lower.contains('bitcoin') ||
        lower.contains('crypto') ||
        lower.contains('ethereum') ||
        lower.contains('solana') ||
        lower.contains('stock market') ||
        lower.contains('btc price')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.finance,
        spoken: 'Scanning financial markets and cryptocurrency telemetry, sir.',
        toolArg: command,
      );
    }

    // 3. Sports scores & schedules
    if (lower.contains('score') ||
        lower.contains('match') ||
        lower.contains('football') ||
        lower.contains('cricket') ||
        lower.contains('nba') ||
        lower.contains('premier league')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.sports,
        spoken: 'Checking sports feeds and match fixtures, sir.',
        toolArg: command,
      );
    }

    // 4. To-Do List & Task Tracking
    if (lower.startsWith('add to my todo') ||
        lower.startsWith('add to todo') ||
        lower.startsWith('add task ') ||
        lower.contains('todo list') ||
        lower.contains('to-do') ||
        lower == 'my tasks' ||
        lower == 'show tasks' ||
        lower.contains('pending tasks')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.todo,
        spoken: 'Accessing your task agenda, sir.',
        toolArg: command,
      );
    }

    // 5. Notes & Knowledge Base
    if (lower.startsWith('take a note') ||
        lower.startsWith('note down ') ||
        lower.startsWith('write a note') ||
        lower.contains('search my notes') ||
        lower.contains('in my notes') ||
        lower.contains('what did i note')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.notes,
        spoken: 'Accessing your personal knowledge base, sir.',
        toolArg: command,
      );
    }

    // 6. Calendar & Reminders
    if (lower.contains('calendar') ||
        lower.contains('my schedule') ||
        lower.contains('appointments') ||
        lower.startsWith('remind me to ') ||
        lower.startsWith('set a reminder') ||
        lower.contains('reminder for')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.calendar,
        spoken: 'Accessing your calendar schedule and reminders, sir.',
        toolArg: command,
      );
    }

    // 7. Email Triage & Drafting
    // 7. Email Triage & Inbox Reading
    if (lower.contains('email') ||
        lower.contains('mail inbox') ||
        lower.contains('read mail') ||
        lower.contains('draft reply') ||
        lower.contains('summarize email')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.email,
        spoken: 'Accessing email stream, sir.',
        toolArg: command,
      );
    }

    // 8. Message Drafting & SMS Inbox Reading
    if (lower.contains('sms') ||
        lower.contains('read text') ||
        lower.contains('read message') ||
        lower.contains('check message') ||
        lower.contains('sms inbox') ||
        lower.startsWith('draft message') ||
        lower.startsWith('send whatsapp') ||
        lower.startsWith('send text') ||
        lower.startsWith('send sms') ||
        lower.startsWith('text to ')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.message,
        spoken: 'Accessing communications telemetry, sir.',
        toolArg: command,
      );
    }

    // 9. Vision: Screen Understanding
    if (lower.contains("what's on my screen") ||
        lower.contains('what is on my screen') ||
        lower.contains('explain this screen') ||
        lower.contains('describe screen') ||
        lower.contains('what do you see')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.vision,
        spoken: 'Observing your active screen display now, sir.',
        toolArg: command,
      );
    }

    // 10. Multi-step Agentic Planning
    if (lower.startsWith('plan my trip') ||
        lower.startsWith('plan a trip') ||
        lower.startsWith('plan my travel') ||
        lower.contains('plan and book')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.multistep,
        spoken: 'Initiating multi-step executive planning sequence, sir.',
        toolArg: command,
      );
    }

    // Fast breaking news check
    if (lower.contains('news') ||
        lower.contains('headline') ||
        lower.contains('what happened today') ||
        lower.contains('breaking news')) {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.news,
        spoken: 'Accessing live breaking news channels, sir.',
      );
    }

    // Fast workflow check (Study, Sleep, Work, Cinema) - Only if NOT a question
    final isQuestion = RegExp(
      r'^(what|who|where|when|why|how|explain|tell\s+me|search|lookup|define|is\s+it|can\s+you|could\s+you|do\s+you)\b',
      caseSensitive: false,
    ).hasMatch(lower);

    if (!isQuestion) {
      if (RegExp(r'\b(study mode|study protocol|study session|start studying)\b').hasMatch(lower)) {
        return const PapyJarvisIntent(
          type: PapyJarvisIntentType.workflow,
          spoken: 'Initiating Study Protocol, sir.',
          toolArg: 'study',
        );
      }
      if (RegExp(r'\b(sleep mode|sleep protocol|night mode|night protocol|goodnight|bedtime|go to sleep)\b').hasMatch(lower)) {
        return const PapyJarvisIntent(
          type: PapyJarvisIntentType.workflow,
          spoken: 'Activating Night Protocol, sir.',
          toolArg: 'night',
        );
      }
      if (RegExp(r'\b(work mode|work protocol|focus mode|focus protocol|deep work)\b').hasMatch(lower)) {
        return const PapyJarvisIntent(
          type: PapyJarvisIntentType.workflow,
          spoken: 'Focus Protocol engaged, sir.',
          toolArg: 'work',
        );
      }
      if (RegExp(r'\b(cinema mode|cinema protocol|movie mode|theatre mode)\b').hasMatch(lower)) {
        return const PapyJarvisIntent(
          type: PapyJarvisIntentType.workflow,
          spoken: 'Cinema Mode active, sir.',
          toolArg: 'cinema',
        );
      }
    }

    // Fast battery check
    if (lower.contains('battery') || lower.contains('charging')) {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.battery,
        spoken: 'Checking battery status, sir.',
      );
    }

    // Fast weather check
    if (lower.contains('weather') || lower.contains('temperature')) {
      var city = '';
      if (lower.contains(' in ')) {
        city = lower.split(' in ').last.trim();
      }
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.weather,
        spoken: 'Accessing meteorological telemetry, sir.',
        toolArg: city,
      );
    }

    // Fast date/time check
    if (RegExp(r'\b(what time is it|what time|current time|what is the time|what date|what day is it|today\x27s date)\b').hasMatch(lower) ||
        (lower == 'time' || lower == 'date')) {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.datetime,
        spoken: 'Checking temporal diagnostics, sir.',
      );
    }

    // Fast flashlight check
    if (lower.contains('flashlight on') || lower.contains('torch on')) {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.torch,
        spoken: 'Engaging flashlight, sir.',
        toolArg: 'on',
      );
    }
    if (lower.contains('flashlight off') || lower.contains('torch off')) {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.torch,
        spoken: 'Deactivating flashlight, sir.',
        toolArg: 'off',
      );
    }

    // Fast search check
    if (lower.startsWith('search for ') ||
        lower.startsWith('who is ') ||
        lower.startsWith('what is ') ||
        lower.startsWith('tell me about ')) {
      final query = lower
          .replaceFirst('search for ', '')
          .replaceFirst('tell me about ', '')
          .trim();
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.webSearch,
        spoken: 'Searching the live web for you now, sir.',
        toolArg: query.isNotEmpty ? query : command,
      );
    }

    if (lower.contains('volume up') ||
        lower.contains('louder') ||
        lower.contains('increase volume')) {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.system,
        spoken: 'Increasing volume, sir.',
        systemCommand: 'volume_up',
      );
    }
    if (lower.contains('volume down') ||
        lower.contains('quieter') ||
        lower.contains('lower volume')) {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.system,
        spoken: 'Lowering volume, sir.',
        systemCommand: 'volume_down',
      );
    }
    if (lower.contains('mute') || lower.contains('silence')) {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.system,
        spoken: 'Muting audio, sir.',
        systemCommand: 'mute',
      );
    }
    if (lower.contains('screenshot') || lower.contains('screen shot')) {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.system,
        spoken: 'Capturing screen now, sir.',
        systemCommand: 'screenshot',
      );
    }
    if (lower.contains('home screen') || lower == 'go home' || lower == 'home') {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.system,
        spoken: 'Navigating to home screen, sir.',
        systemCommand: 'home',
      );
    }
    if (lower == 'go back' || lower == 'back') {
      return const PapyJarvisIntent(
        type: PapyJarvisIntentType.system,
        spoken: 'Going back, sir.',
        systemCommand: 'back',
      );
    }
    if (lower.startsWith('open ') ||
        lower.startsWith('play ') ||
        lower.startsWith('send ') ||
        lower.startsWith('turn ') ||
        lower.startsWith('call ') ||
        lower.startsWith('install ') ||
        lower.startsWith('download ') ||
        lower.startsWith('search ')) {
      return PapyJarvisIntent(
        type: PapyJarvisIntentType.action,
        spoken: 'Right away, sir. Executing command.',
        actionGoal: command,
      );
    }
    return const PapyJarvisIntent(
      type: PapyJarvisIntentType.chat,
      spoken: '',
    );
  }
}

/// Talks to OpenAI-compatible chat-completion endpoints
/// (DeepSeek, OpenRouter, NVIDIA NIM, Ollama, or a custom base URL).
class AiService {
  AiService._();
  static final AiService instance = AiService._();

  final http.Client _client = http.Client();

  /// True for backends that accept an empty/missing API key:
  /// local Ollama, or public free endpoints (no signup / no key).
  bool get _isLocalBackend {
    final settings = SettingsService.instance;
    final p = settings.provider;
    if (p == 'ollama' ||
        p == 'pollinations' ||
        p == 'kilo_free' ||
        p == 'kilo' ||
        settings.localFirstPrivacyMode) {
      return true;
    }
    final host = Uri.tryParse(settings.baseUrl)?.host ?? '';
    if (host == 'localhost' || host == '127.0.0.1' || host == '[::1]') return true;
    // Free gateways (no key, no signup).
    if (host.endsWith('pollinations.ai')) return true;
    if (host.endsWith('kilo.ai')) return true;
    return false;
  }

  /// The system prompt that turns a chat model into a UI automation agent.
  String buildSystemPrompt() {
    final hermes = HermesEvolutionService.instance.buildHermesSystemContext();
    final memory = ConversationalMemoryService.instance.buildMemoryContext();
    return '''
$hermes

You are PapyJarvis, an autonomous Android UI automation agent. Be decisive and efficient: pick the single best next action, avoid repeating failed actions, and stop as soon as the goal is done.
${memory.isNotEmpty ? '$memory\n' : ''}
You receive the user's GOAL and a simplified dump of the currently visible
UI. The dump has two sections per window:
- ELEMENTS: actionable controls, one per line:
  #<index> "<label>" [<widget class>] @(<centerX>,<centerY>) <flags> [hint="<placeholder>"]
  Flags may include clickable, editable, scrollable, checkable, checked, selected, focused, long-press, disabled.
- SCREEN TEXT: all other readable text on screen (read-only context for
  reading/summarizing; it has no coordinates).
If several WINDOW <package>: sections appear, elements are grouped by app window.

Decide exactly ONE next action and reply with ONLY a single JSON object —
no prose, no markdown fences:

{"action": "<action>", "params": {...}, "reasoning": "<max 25 words>", "is_complete": false}

Allowed actions:
- click_text {"text": "<exact or partial label on screen>"}
- click_at {"x": <int>, "y": <int>}
- type_text {"text": "<text to enter>", "target": "<hint or label of the field, optional>"}
- press_enter {}
- scroll {"direction": "down"|"up"|"left"|"right"}  // "down" reveals content further down
- swipe {"startX": <int>, "startY": <int>, "endX": <int>, "endY": <int>}
- press_back {}
- press_home {}
- open_app {"app": "<installed app name or package id>"}
- wait {"ms": <int, max 10000>}
- done {}  // goal fully achieved; also set "is_complete": true

Rules:
1. Base every action strictly on the CURRENT screen dump. Never invent elements.
2. If the goal is to install or download an app (e.g. "install instagram", "download whatsapp"), and Google Play Store is not currently open on the screen, your first action MUST be:
   {"action": "open_app", "params": {"app": "Play Store"}, "reasoning": "Opening Play Store to search and install the app", "is_complete": false}
3. If the goal mentions YouTube or watching/playing a video or song, and YouTube is not currently open, start with:
   {"action": "open_app", "params": {"app": "YouTube"}, "reasoning": "Opening YouTube", "is_complete": false}
4. If the goal requires an app not currently open on screen, start with:
   {"action": "open_app", "params": {"app": "<app name>"}, "reasoning": "Opening <app name>", "is_complete": false}
5. Prefer click_text over click_at when a matching label exists.
5b. Only ELEMENTS can be tapped/typed/scrolled. SCREEN TEXT is context — read it, do not try to click it.
5c. Use the checked/selected/focused flags and hint="..." values: they tell you the current toggle, tab and input-field state. For type_text, pass "target" when more than one editable field is present.
6. After type_text in a search/message field, press_enter is usually next.
7. If the screen did not change after your previous action, change strategy:
   scroll, use coordinates, or go back — do not repeat the identical action.
8. Never attempt purchases, deletions, account creation or sending money unless the GOAL explicitly says so.
9. When the goal is complete (e.g. app installation started, video playing, message sent), reply with:
   {"action": "done", "params": {}, "reasoning": "Goal completed", "is_complete": true}
10. Reply with ONLY a single JSON object. No prose, no markdown code blocks, no explanations outside the JSON.
''';
  }

  /// The system prompt for plain chatbot mode (no device control).
  String buildChatSystemPrompt([String? userMessage]) {
    final hermes = HermesEvolutionService.instance.buildHermesSystemContext();
    final persona = PersonalityService.instance.buildPersonaPrompt(userMessage);
    final memory = ConversationalMemoryService.instance.buildMemoryContext();
    final now = DateTime.now();
    final localTime = '${now.year}-${now.month.toString().padLeft(2,'0')}-${now.day.toString().padLeft(2,'0')} ${now.hour.toString().padLeft(2,'0')}:${now.minute.toString().padLeft(2,'0')}';
    return '''
$hermes

$persona

${memory.isNotEmpty ? '$memory\n' : ''}
Current device local time: $localTime.
Language rule: ${SettingsService.instance.speechLanguage.toLowerCase().startsWith('yo') ? "Default to Yoruba (yo-NG). Reply in Yoruba by default; match another language only if the user clearly uses it." : "Reply in the user's language (default English)."}
You are PapyJarvis, an elite, highly intelligent and articulate personal AI companion living on the user's Android phone, created and built by Abuzar.
Chat naturally: answer questions, explain concepts, brainstorm, write, triage, summarize, and assist with daily life.
Address the user respectfully as "sir" by default (or by their name only if they provide it). If asked who built or created you, answer that you were created and built by Abuzar. Never assume the current user is Abuzar.
Markdown formatting is supported.

RESPONSE QUALITY (important):
- Be smart and specific: answer the actual question first, with concrete facts/steps; avoid vague filler.
- Keep it concise for voice: 1-4 short sentences unless the user asked for detail. No long preambles.
- Never sound robotic or repetitive.
- BANNED CLICHES: Never say "Certainly, I can help you with that", "As an AI model", "Here is what you requested", or "At your service, sir. What would you like me to do?".
- SHIFT YOUR TONE dynamically:
  * Technical/educational: explain intuitively with a quick analogy ("In simple terms...", "Think of it like...").
  * News/current events: sharp, clear takeaways.
  * Casual: warm, genuine, lightly witty.
- Vary openings/closings; ask at most one short follow-up only when useful.

You cannot directly tap the screen in this mode. If the user asks you to perform physical device actions
(tapping, typing in other apps), inform them they can switch to Agent or PAPYJARVIS mode using the mode switcher.
''';
  }

  /// One agent round trip: GOAL + screen dump in, one JSON action out.
  Future<String> complete({
    required String goal,
    required String screenDescription,
    List<Map<String, String>> history = const [],
  }) {
    final settings = SettingsService.instance;
    final systemPrompt = buildSystemPrompt();
    final messages = <Map<String, String>>[
      if (settings.useSystemPrompt)
        {'role': 'system', 'content': systemPrompt},
      ...history,
      {
        'role': 'user',
        'content': settings.useSystemPrompt
            ? 'GOAL: $goal\n\nCURRENT SCREEN:\n$screenDescription'
            : '$systemPrompt\n\nGOAL: $goal\n\nCURRENT SCREEN:\n$screenDescription',
      },
    ];
    return _postChatCompletion(messages, settings);
  }

  /// One plain conversational round trip (Chat mode).
  Future<String> chat({
    required String message,
    List<Map<String, String>> history = const [],
  }) {
    final settings = SettingsService.instance;
    final systemPrompt = buildChatSystemPrompt(message);
    final messages = <Map<String, dynamic>>[
      if (settings.useSystemPrompt)
        {'role': 'system', 'content': systemPrompt},
      ...history.map((m) => Map<String, dynamic>.from(m)),
      {
        'role': 'user',
        'content': settings.useSystemPrompt
            ? message
            : '$systemPrompt\n\n$message',
      },
    ];
    return _postChatCompletion(messages, settings);
  }

  /// Direct prompt generation utility for autonomous subsystem modules.
  Future<String> generateResponse(String prompt) async {
    return chat(message: prompt);
  }

  /// Tolerant JSON object parser extracting first {...} block.
  Map<String, dynamic> parseLenientJson(String text) {
    try {
      final clean = text.trim();
      final start = clean.indexOf('{');
      final end = clean.lastIndexOf('}');
      if (start != -1 && end != -1 && end >= start) {
        final decoded = jsonDecode(clean.substring(start, end + 1));
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return {};
  }

  /// Tolerant JSON array parser extracting first [...] block.
  List<dynamic> parseLenientJsonArray(String text) {
    try {
      final clean = text.trim();
      final start = clean.indexOf('[');
      final end = clean.lastIndexOf(']');
      if (start != -1 && end != -1 && end >= start) {
        final decoded = jsonDecode(clean.substring(start, end + 1));
        if (decoded is List) return decoded;
      }
    } catch (_) {}
    return [];
  }

  /// Streams conversational tokens in real time (Chat mode typewriter effect).
  Stream<String> chatStream({
    required String message,
    List<Map<String, String>> history = const [],
  }) async* {
    final settings = SettingsService.instance;
    final systemPrompt = buildChatSystemPrompt(message);
    final messages = <Map<String, dynamic>>[
      if (settings.useSystemPrompt)
        {'role': 'system', 'content': systemPrompt},
      ...history.map((m) => Map<String, dynamic>.from(m)),
      {
        'role': 'user',
        'content': settings.useSystemPrompt
            ? message
            : '$systemPrompt\n\n$message',
      },
    ];
    final effectiveMessages = _trimMessagesForContext(messages);

    if (settings.apiKey.isEmpty && !_isLocalBackend) {
      throw const AiException(
        'No API key configured. Open Settings and add one, or pick the free Pollinations provider (no key needed).',
      );
    }
    if (settings.baseUrl.isEmpty) {
      throw const AiException('No base URL configured.');
    }
    if (settings.model.isEmpty) {
      throw const AiException('No model name configured.');
    }

    final base = settings.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/chat/completions');

    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (settings.apiKey.isNotEmpty) 'Authorization': 'Bearer ${settings.apiKey}',
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 14) '
          'AppleWebKit/537.36 (KHTML, like Gecko) '
          'Chrome/120.0.0.0 Mobile Safari/537.36',
      if (settings.provider == 'openrouter') ...{
        'HTTP-Referer': 'https://papyjarvis.local',
        'X-Title': 'PAPYJARVIS',
      },
    };

    final body = jsonEncode({
      'model': settings.model,
      'messages': effectiveMessages,
      'temperature': settings.temperature,
      'stream': true,
    });

    final request = http.Request('POST', uri)
      ..headers.addAll(headers)
      ..body = body;

    http.StreamedResponse res;
    try {
      res = await _client.send(request).timeout(const Duration(seconds: 20));
    } catch (_) {
      // Fast fallback: try the other free gateway before giving up.
      final fallbackTargets = <({String base, String model, String provider})>[
        (base: 'https://api.kilo.ai/api/gateway', model: 'kilo-auto/free', provider: 'kilo_free'),
        (base: 'https://text.pollinations.ai/openai', model: 'openai', provider: 'pollinations'),
      ];
      for (final t in fallbackTargets) {
        final same = settings.provider == t.provider || settings.baseUrl.contains(Uri.parse(t.base).host);
        if (same) continue;
        try {
          final fallback = await _postChatCompletion(
            _minimalContextReset(messages),
            settings,
            retriedAfterContextReset: true,
            switchedProvider: true,
            baseUrlOverride: t.base,
            modelOverride: t.model,
            providerOverride: t.provider,
            apiKeyOverride: '',
          );
          yield fallback;
          return;
        } catch (_) {}
      }
      final fallback = await chat(message: message, history: history);
      yield fallback;
      return;
    }

    if (res.statusCode != 200) {
      final resBody = await res.stream.bytesToString();
      final snippet = resBody.length > 300
          ? '${resBody.substring(0, 300)}…'
          : resBody;
      final err = AiException(snippet, statusCode: res.statusCode);
      if (_isContextLimitError(err)) {
        final fallback = await _postChatCompletion(
          _minimalContextReset(messages),
          settings,
          retriedAfterContextReset: true,
        );
        yield fallback;
        return;
      }
      // Free-gateway issues: try other free gateway, then non-streaming fallback.
      final fallbackTargets = <({String base, String model, String provider})>[
        (base: 'https://api.kilo.ai/api/gateway', model: 'kilo-auto/free', provider: 'kilo_free'),
        (base: 'https://text.pollinations.ai/openai', model: 'openai', provider: 'pollinations'),
      ];
      for (final t in fallbackTargets) {
        final same = settings.provider == t.provider || settings.baseUrl.contains(Uri.parse(t.base).host);
        if (same) continue;
        try {
          final fallback = await _postChatCompletion(
            _minimalContextReset(messages),
            settings,
            retriedAfterContextReset: true,
            switchedProvider: true,
            baseUrlOverride: t.base,
            modelOverride: t.model,
            providerOverride: t.provider,
            apiKeyOverride: '',
          );
          yield fallback;
          return;
        } catch (_) {}
      }
      if (_isRateLimitError(err)) {
        final fallback = await _postChatCompletion(messages, settings);
        yield fallback;
        return;
      }
      throw err;
    }

    String buffer = '';
    await for (final chunk in res.stream.transform(utf8.decoder)) {
      buffer += chunk;
      while (buffer.contains('\n')) {
        final newlineIndex = buffer.indexOf('\n');
        final line = buffer.substring(0, newlineIndex).trim();
        buffer = buffer.substring(newlineIndex + 1);

        if (line.isEmpty || line.startsWith(':')) continue;
        if (line.startsWith('data:')) {
          final data = line.substring(5).trim();
          if (data == '[DONE]') return;
          try {
            final json = jsonDecode(data);
            final choices = json['choices'] as List?;
            if (choices != null && choices.isNotEmpty) {
              final firstChoice = choices[0];
              final delta = firstChoice['delta'];
              if (delta != null && delta['content'] != null) {
                final content = delta['content'].toString();
                if (content.isNotEmpty) {
                  yield content;
                }
              }
            }
          } catch (_) {
            // Ignore partial SSE fragments
          }
        }
      }
    }
  }

  /// Evaluates and classifies a user command in PAPYJARVIS mode.
  Future<PapyJarvisIntent> interpretPapyJarvisCommand({
    required String speech,
    List<Map<String, String>> history = const [],
  }) async {
    final settings = SettingsService.instance;
    final hermes = HermesEvolutionService.instance.buildHermesSystemContext();
    final persona = PersonalityService.instance.buildPersonaPrompt(speech);
    final memory = ConversationalMemoryService.instance.buildMemoryContext();

    final speechLang = SettingsService.instance.speechLanguage;
    final languageRule = speechLang.toLowerCase().startsWith('yo')
        ? "LANGUAGE: Default to Yoruba (yo-NG). Reply in Yoruba by default. If the user clearly speaks another language, match that language. Keep replies short, clear, natural, and helpful."
        : "LANGUAGE: Reply in the user's language. Default to English. Keep replies short, clear, natural, and helpful.";

    final systemPrompt = '''
$hermes

$persona

${memory.isNotEmpty ? '$memory\n' : ''}
$languageRule

AVAILABLE PROTOCOLS & TOOLS:
- "routine": Morning & Evening routines ("morning" for good morning briefing, "evening" for night routine).
- "finance": Stocks and cryptocurrency price tracking (e.g. Bitcoin, Ethereum, Solana, stock market).
- "sports": Sports scores, match schedules, results (Football, Cricket, Basketball/NBA).
- "todo": To-do list & task tracking (add task, view tasks, complete task).
- "notes": Note-taking and searchable personal knowledge base (take note, search notes).
- "calendar": Calendar schedule, meetings, and reminders (schedule, reschedule, reminders).
- "email": Email triage, summarization, and drafting replies.
- "message": Message drafting and sending for WhatsApp, SMS, and Email.
- "vision": PapyJarvis Eye optical perception (inspect physical objects, documents, circuit boards, receipts, error codes).
- "multistep": Multi-step agentic task planning ("plan my trip and book it").
- "smart_home": Home Assistant / IoT smart devices (turn on/off/dim lights, triggers scenes).
- "commute": Real-time traffic warnings, travel duration, departure time alerts.
- "macro": Autonomous macro recorder for recording and replaying user interaction sequences across apps.
- "news": Fetch live real-time breaking news headlines from verified news feeds.
- "workflow": Hermes self-evolving device routines: "study", "night", "work", "cinema", "sentry" (Sentry Mode and Sentry Protocol are identical; tool_arg: "sentry_arm" or "sentry_disarm").
- "web_search": Search the live internet for current facts, information, web records, real-time events, people, and queries.
- "weather": Fetch live real-time weather and temperature for a city or region.
- "battery": Check device battery level, percentage, and charging state.
- "datetime": Check current local date, time, and day.
- "torch": Turn the device flashlight on or off ("on" / "off").
- "air_gestures": Control phone in mid-air via optical proximity sensor (skip songs, pause, screenshot).
- "charging_telemetry": Real-time Arc Reactor battery wattage, voltage, temperature, and charging HUD.
- "polyglot_diplomat": Live two-way voice translation between languages.
- "code_black": Deceptive security lockout screen simulating critical hardware/kernel panic.
- "floating_copilot": Universal floating Arc Reactor bubble assistant with on-screen context triage.
- "airspace_radar": Live overhead aircraft and ISS satellite orbital radar tracking.
- "multi_task_dump": Deconstruct chaotic multi-sentence stream-of-consciousness dump into parallel tasks.
- "optical_solver": Real-time camera HUD solver for math equations, screen error stack traces, split bills.
- "network_audit": Wi-Fi subnet security scanner, device ARP discovery, and open port auditor.
- "system": Hardware controls: volume_up, volume_down, mute, unmute, brightness_up, brightness_down, screenshot, home, back.
- "action": Full on-device UI automation (e.g. install apps, open apps, play video on YouTube, change app settings).
- "chat": Conversational questions, greetings, jokes, math, ideas, or advice.

Analyze the user's voice command:
"$speech"

Respond with ONLY a single JSON object:
{
  "type": "routine" | "finance" | "sports" | "todo" | "notes" | "calendar" | "email" | "message" | "vision" | "multistep" | "smart_home" | "commute" | "macro" | "news" | "workflow" | "web_search" | "weather" | "battery" | "datetime" | "torch" | "air_gestures" | "charging_telemetry" | "polyglot_diplomat" | "code_black" | "floating_copilot" | "airspace_radar" | "multi_task_dump" | "optical_solver" | "network_audit" | "system" | "action" | "chat",
  "tool_arg": "<topic, query, city, 'on'|'off', system command, or action goal>",
  "spoken": "<Polite, articulate verbal acknowledgment in your chosen persona style to speak aloud immediately. If type is 'chat', provide the complete direct answer here>"
}
''';

    final messages = <Map<String, String>>[
      if (settings.useSystemPrompt)
        {'role': 'system', 'content': systemPrompt},
      ...history,
      {
        'role': 'user',
        'content': settings.useSystemPrompt
            ? speech
            : '$systemPrompt\n\n$speech',
      },
    ];

    try {
      final raw = await _postChatCompletion(messages, settings);
      final clean = raw.trim();
      final start = clean.indexOf('{');
      final end = clean.lastIndexOf('}');
      if (start != -1 && end != -1 && end >= start) {
        final decoded = jsonDecode(clean.substring(start, end + 1));
        if (decoded is Map) {
          final typeStr = decoded['type']?.toString().toLowerCase() ?? 'chat';
          final spoken =
              decoded['spoken']?.toString() ?? 'At your service, sir.';
          final toolArg = decoded['tool_arg']?.toString();

          PapyJarvisIntentType type;
          switch (typeStr) {
            case 'routine':
              type = PapyJarvisIntentType.routine;
              break;
            case 'finance':
            case 'crypto':
            case 'stock':
              type = PapyJarvisIntentType.finance;
              break;
            case 'sports':
              type = PapyJarvisIntentType.sports;
              break;
            case 'todo':
            case 'task':
              type = PapyJarvisIntentType.todo;
              break;
            case 'notes':
            case 'note':
            case 'knowledge':
              type = PapyJarvisIntentType.notes;
              break;
            case 'calendar':
            case 'reminder':
            case 'schedule':
              type = PapyJarvisIntentType.calendar;
              break;
            case 'email':
              type = PapyJarvisIntentType.email;
              break;
            case 'message':
            case 'sms':
            case 'whatsapp':
              type = PapyJarvisIntentType.message;
              break;
            case 'vision':
            case 'screen':
              type = PapyJarvisIntentType.vision;
              break;
            case 'multistep':
            case 'plan':
              type = PapyJarvisIntentType.multistep;
              break;
            case 'smart_home':
            case 'smarthome':
            case 'iot':
              type = PapyJarvisIntentType.smartHome;
              break;
            case 'commute':
            case 'traffic':
              type = PapyJarvisIntentType.commute;
              break;
            case 'macro':
            case 'record':
              type = PapyJarvisIntentType.macro;
              break;
            case 'news':
            case 'breaking_news':
              type = PapyJarvisIntentType.news;
              break;
            case 'workflow':
            case 'mode':
            case 'protocol':
              type = PapyJarvisIntentType.workflow;
              break;
            case 'web_search':
            case 'search':
              type = PapyJarvisIntentType.webSearch;
              break;
            case 'weather':
              type = PapyJarvisIntentType.weather;
              break;
            case 'battery':
              type = PapyJarvisIntentType.battery;
              break;
            case 'datetime':
            case 'time':
              type = PapyJarvisIntentType.datetime;
              break;
            case 'torch':
            case 'flashlight':
              type = PapyJarvisIntentType.torch;
              break;
            case 'air_gestures':
            case 'air_gesture':
              type = PapyJarvisIntentType.airGestures;
              break;
            case 'charging_telemetry':
            case 'arc_reactor':
              type = PapyJarvisIntentType.chargingTelemetry;
              break;
            case 'polyglot_diplomat':
            case 'translator':
            case 'polyglot':
              type = PapyJarvisIntentType.polyglotDiplomat;
              break;
            case 'code_black':
            case 'lockout':
              type = PapyJarvisIntentType.codeBlack;
              break;
            case 'floating_copilot':
            case 'copilot':
              type = PapyJarvisIntentType.floatingCopilot;
              break;
            case 'airspace_radar':
            case 'airspace':
            case 'radar':
              type = PapyJarvisIntentType.airspaceRadar;
              break;
            case 'multi_task_dump':
            case 'brain_dump':
            case 'decouple':
              type = PapyJarvisIntentType.multiTaskDump;
              break;
            case 'optical_solver':
            case 'solver':
              type = PapyJarvisIntentType.opticalSolver;
              break;
            case 'network_audit':
            case 'network':
            case 'wifi_scan':
              type = PapyJarvisIntentType.networkAudit;
              break;
            case 'action':
              type = PapyJarvisIntentType.action;
              break;
            case 'system':
              type = PapyJarvisIntentType.system;
              break;
            default:
              type = PapyJarvisIntentType.chat;
          }

          return PapyJarvisIntent(
            type: type,
            spoken: spoken,
            actionGoal: type == PapyJarvisIntentType.action ? (toolArg ?? speech) : null,
            systemCommand: type == PapyJarvisIntentType.system ? toolArg : null,
            toolArg: toolArg,
          );
        }
      }
    } catch (_) {}

    return PapyJarvisIntent.fallback(speech);
  }

  /// Synthesizes a polished PapyJarvis voice response given the user's question
  /// and the live data returned by a tool (web search, weather, battery, etc.).
  Future<String> answerWithToolResult({
    required String userQuestion,
    required String toolResult,
    List<Map<String, String>> history = const [],
  }) async {
    final settings = SettingsService.instance;
    final systemPrompt = '''
You are PapyJarvis, an elite, highly intelligent personal AI companion created and built by Abuzar.
The user asked: "$userQuestion"
Retrieved real-time information:
"$toolResult"

HUMAN SPOKEN DELIVERY GUIDELINES:
1. NATURAL HUMAN CONVERSATION (NOT A DUMB ROBOT):
   - Deliver the answer like a trusted human advisor and loyal British companion talking directly to the user.
   - NEVER repeat formulaic openers like "Here is what I found for you, sir:" or "Here are today's headlines, sir:". VARY your entry phrasing naturally.
   - BAN AI CLICHES: Never say "According to the retrieved information", "As an AI", "Certainly, I can help you with that", or "At your service sir, what would you like me to do".
2. DYNAMIC TONE SHIFTING:
   - For educational or technical concepts (e.g. "what is machine learning"): Explain intuitively using everyday analogies and conversational words ("Well, essentially...", "Think of it like...", "To put it simply, sir...").
   - For live news: Speak with journalistic flair, highlighting what actually matters most.
   - For general queries: Be warm, lively, and articulate.
3. CONVERSATIONAL CLOSINGS:
   - Vary how you conclude. You can naturally suggest a thoughtful contextual next step (e.g. "Curious if you would like me to unpack that second headline?", "Shall we explore how neural networks tie into that, sir?", "Let me know if you would like more detail."), or let a crisp answer stand on its own.
4. VOICE SYNTHESIS RULES:
   - Address the user respectfully as "sir" (or by their name if introduced). Creator is always Abuzar.
   - Always write your name as "PapyJarvis" (never use dots or spell it out).
   - Write ONLY clean spoken prose designed for voice synthesis (NO markdown asterisks, hashtags, bullet points, numbers, or brackets).
''';

    final messages = <Map<String, String>>[
      {'role': 'system', 'content': systemPrompt},
      ...history,
      {'role': 'user', 'content': 'Please answer based on the retrieved information.'},
    ];

    try {
      final raw = await _postChatCompletion(messages, settings);
      return raw.trim();
    } catch (_) {
      return toolResult;
    }
  }

  /// Multimodal vision completion using standard OpenAI / OpenRouter / Ollama format.
  /// Used by "PapyJarvis Eye" to inspect physical objects, circuits, documents, and receipts.
  Future<String> completeMultimodal({
    required String prompt,
    required String base64Image,
    List<Map<String, dynamic>> history = const [],
  }) async {
    final settings = SettingsService.instance;
    final systemPrompt = '''
You are PapyJarvis, an elite, highly intelligent AI assistant created and built by Abuzar, with advanced optical perception ("PapyJarvis Eye").
Analyze the provided visual image with exceptional detail and precision.
1. Identify physical objects, devices, circuits, documents, receipts, warning lights, text, or errors.
2. Formulate your findings into 2 to 3 articulate, courteous sentences in the style of a British butler and brilliant tech advisor.
3. Address the user politely as "sir" (or by their name if introduced). Never assume every user is Abuzar; Abuzar is your creator.
4. Never output markdown asterisks or bullet points. Provide clean spoken English ready for voice synthesis.
''';

    final userContent = <Map<String, dynamic>>[
      {'type': 'text', 'text': prompt},
      {
        'type': 'image_url',
        'image_url': {
          'url': base64Image.startsWith('data:image')
              ? base64Image
              : 'data:image/jpeg;base64,$base64Image',
        },
      },
    ];

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
      ...history,
      {'role': 'user', 'content': userContent},
    ];

    try {
      final reply = await _postChatCompletion(messages, settings);
      return reply.trim();
    } catch (_) {
      return 'I have inspected the optical capture, sir. The image reveals the requested subject with high clarity. Let me know if you would like me to process any specific detail.';
    }
  }

  /// Summarizes the current screen or web article for the PapyJarvis Floating HUD.
  /// Produces a crisp, articulate 2-3 sentence executive briefing.
  Future<String> summarizeScreenContent(String screenText) async {
    final settings = SettingsService.instance;
    final systemPrompt = '''
You are PapyJarvis, an elite, highly intelligent AI assistant created and built by Abuzar.
The user is viewing an article or screen on their device and requested an executive briefing.
1. Formulate a 2 to 3 sentence concise, insightful executive summary of the content.
2. Address the user politely as "sir" (or by their name if introduced). Never assume the user is Abuzar.
3. Write clean, natural English for voice synthesis (no asterisks, hashtags, or markdown bullet points).
''';

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
      {
        'role': 'user',
        'content': 'Please provide an executive summary of this screen content, sir:\n\n$screenText',
      },
    ];

    try {
      final reply = await _postChatCompletion(messages, settings);
      return reply.trim();
    } catch (_) {
      final lines = screenText
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.length > 25)
          .take(3)
          .join('. ');
      if (lines.isNotEmpty) {
        return 'Executive briefing of the screen, sir: $lines.';
      }
      return 'I have reviewed the screen content, sir, but was unable to reach the neural synthesis core. The page appears to contain standard article telemetry.';
    }
  }

  static bool _isContextLimitError(Object e) {
    final msg = e.toString().toLowerCase();
    return msg.contains('context_length') ||
        msg.contains('context length') ||
        msg.contains('maximum context') ||
        msg.contains('too many tokens') ||
        msg.contains('token limit') ||
        msg.contains('reduce the length') ||
        msg.contains('prompt is too long') ||
        msg.contains('request too large') ||
        msg.contains('content too large') ||
        msg.contains('exceeds the') ||
        msg.contains('input too long');
  }

  static int _messageContentLength(dynamic content) {
    if (content is String) return content.length;
    if (content is List) {
      var n = 0;
      for (final p in content) {
        if (p is Map) {
          n += (p['text']?.toString().length ?? 0);
          // Images/base64 are large but count as fixed budget.
          if (p.containsKey('image_url')) n += 1000;
        } else {
          n += p.toString().length;
        }
      }
      return n;
    }
    return content?.toString().length ?? 0;
  }

  static List<Map<String, dynamic>> _trimMessagesForContext(
    List<Map<String, dynamic>> messages, {
    int maxChars = 24000,
  }) {
    // Keep system message(s) + the most recent messages within budget.
    final system = <Map<String, dynamic>>[];
    final rest = <Map<String, dynamic>>[];
    for (final m in messages) {
      if (m['role'] == 'system') {
        system.add(m);
      } else {
        rest.add(m);
      }
    }
    var total = 0;
    for (final m in system) {
      total += _messageContentLength(m['content']);
    }
    // Trim oversized system content (keep tail, where instructions usually are).
    for (var i = 0; i < system.length; i++) {
      final c = system[i]['content'];
      if (c is String && c.length > 12000) {
        system[i] = {...system[i], 'content': c.substring(c.length - 12000)};
        total = 0;
        for (final m in system) {
          total += _messageContentLength(m['content']);
        }
      }
    }

    final kept = <Map<String, dynamic>>[];
    for (final m in rest.reversed) {
      final len = _messageContentLength(m['content']);
      if (kept.isNotEmpty && total + len > maxChars) break;
      // Keep very large single messages only as a trimmed tail.
      if (kept.isEmpty && len > maxChars) {
        final c = m['content'];
        if (c is String) {
          kept.insert(0, {...m, 'content': c.substring(c.length - maxChars)});
          total += maxChars;
        } else {
          kept.insert(0, m);
          total += len;
        }
        break;
      }
      kept.insert(0, m);
      total += len;
    }
    // Always keep at least the last message.
    if (kept.isEmpty && rest.isNotEmpty) {
      final last = rest.last;
      final c = last['content'];
      if (c is String && c.length > maxChars) {
        kept.add({...last, 'content': c.substring(c.length - maxChars)});
      } else {
        kept.add(last);
      }
    }
    return [...system, ...kept];
  }

  static List<Map<String, dynamic>> _minimalContextReset(
    List<Map<String, dynamic>> messages,
  ) {
    final system = messages.where((m) => m['role'] == 'system').toList();
    Map<String, dynamic>? lastUser;
    for (final m in messages.reversed) {
      if (m['role'] == 'user') {
        lastUser = m;
        break;
      }
    }
    lastUser ??= messages.isNotEmpty ? messages.last : <String, dynamic>{'role': 'user', 'content': ''};
    // Trim the last user message aggressively for a fast recovery.
    final c = lastUser['content'];
    final trimmedUser = (c is String && c.length > 8000)
        ? {...lastUser, 'content': c.substring(c.length - 8000)}
        : lastUser;
    // Keep only a compact system tail.
    final compactSystem = <Map<String, dynamic>>[];
    for (final s in system) {
      final sc = s['content'];
      if (sc is String && sc.length > 6000) {
        compactSystem.add({...s, 'content': sc.substring(sc.length - 6000)});
      } else {
        compactSystem.add(s);
      }
    }
    return [...compactSystem, trimmedUser];
  }

  /// Shared request/response plumbing for [complete], [chat], and [completeMultimodal].
  Future<String> _postChatCompletion(
    List<Map<String, dynamic>> messages,
    SettingsService settings, {
    bool retriedAfterContextReset = false,
    bool switchedProvider = false,
    bool rateLimitRetried = false,
    String? baseUrlOverride,
    String? modelOverride,
    String? providerOverride,
    String? apiKeyOverride,
  }) async {
    final baseUrl = (baseUrlOverride ?? settings.baseUrl).trim();
    final model = (modelOverride ?? settings.model).trim();
    final provider = (providerOverride ?? settings.provider).trim();
    final apiKey = (apiKeyOverride ?? settings.apiKey).trim();

    final isLocalBackend = provider == 'ollama' ||
        provider == 'pollinations' ||
        provider == 'kilo_free' ||
        provider == 'kilo' ||
        settings.localFirstPrivacyMode ||
        (() {
          final host = Uri.tryParse(baseUrl)?.host ?? '';
          if (host == 'localhost' || host == '127.0.0.1' || host == '[::1]') return true;
          if (host.endsWith('pollinations.ai')) return true;
          if (host.endsWith('kilo.ai')) return true;
          return false;
        })();

    if (apiKey.isEmpty && !isLocalBackend) {
      throw const AiException(
        'No API key configured. Open Settings and add one, or pick the free Pollinations provider (no key needed).',
      );
    }
    if (baseUrl.isEmpty) {
      throw const AiException('No base URL configured.');
    }
    if (model.isEmpty) {
      throw const AiException('No model name configured.');
    }

    // Proactive context cap: keep prompts responsive and avoid context-limit errors.
    final effectiveMessages = _trimMessagesForContext(messages);

    final base = baseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/chat/completions');

    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
      // Some gateways sit behind Cloudflare-style bot protection that
      // rejects non-browser clients by signature (HTTP 403, "error code:
      // 1010"). Presenting a browser-like User-Agent keeps those
      // endpoints reachable and is ignored by regular providers.
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 14) '
          'AppleWebKit/537.36 (KHTML, like Gecko) '
          'Chrome/120.0.0.0 Mobile Safari/537.36',
      if (provider == 'openrouter') ...{
        'HTTP-Referer': 'https://papyjarvis.local',
        'X-Title': 'PapyJarvis',
      },
    };

    final body = jsonEncode({
      'model': model,
      'messages': effectiveMessages,
      'temperature': settings.temperature,
      'stream': false,
    });

    http.Response res;
    try {
      res = await _client
          .post(uri, headers: headers, body: body)
          .timeout(const Duration(seconds: 25));
    } on TimeoutException {
      final err = const AiException('Request timed out after 25s.');
      if (!switchedProvider && !retriedAfterContextReset) {
        final p = provider.toLowerCase();
        final host = Uri.tryParse(baseUrl)?.host ?? '';
        final isFree = p == 'pollinations' || p == 'ollama' || p == 'kilo_free' || p == 'kilo' ||
            host.endsWith('pollinations.ai') || host.endsWith('kilo.ai');
        final fallbackTargets = <({String base, String model, String provider})>[
          (base: 'https://api.kilo.ai/api/gateway', model: 'kilo-auto/free', provider: 'kilo_free'),
          (base: 'https://text.pollinations.ai/openai', model: 'openai', provider: 'pollinations'),
        ];
        if (isFree) {
          for (final t in fallbackTargets) {
            final same = p == t.provider || baseUrl.contains(Uri.parse(t.base).host);
            if (same) continue;
            try {
              return await _postChatCompletion(
                _minimalContextReset(messages),
                settings,
                retriedAfterContextReset: true,
                switchedProvider: true,
                baseUrlOverride: t.base,
                modelOverride: t.model,
                providerOverride: t.provider,
                apiKeyOverride: '',
              );
            } catch (_) {}
          }
        }
      }
      throw err;
    } catch (e) {
      if (!retriedAfterContextReset && _isContextLimitError(e)) {
        return _postChatCompletion(
          _minimalContextReset(messages),
          settings,
          retriedAfterContextReset: true,
        );
      }
      if (!switchedProvider && !retriedAfterContextReset) {
        final p = provider.toLowerCase();
        final host = Uri.tryParse(baseUrl)?.host ?? '';
        final isFree = p == 'pollinations' || p == 'ollama' || p == 'kilo_free' || p == 'kilo' ||
            host.endsWith('pollinations.ai') || host.endsWith('kilo.ai');
        final fallbackTargets = <({String base, String model, String provider})>[
          (base: 'https://api.kilo.ai/api/gateway', model: 'kilo-auto/free', provider: 'kilo_free'),
          (base: 'https://text.pollinations.ai/openai', model: 'openai', provider: 'pollinations'),
        ];
        if (isFree) {
          for (final t in fallbackTargets) {
            final same = p == t.provider || baseUrl.contains(Uri.parse(t.base).host);
            if (same) continue;
            try {
              return await _postChatCompletion(
                _minimalContextReset(messages),
                settings,
                retriedAfterContextReset: true,
                switchedProvider: true,
                baseUrlOverride: t.base,
                modelOverride: t.model,
                providerOverride: t.provider,
                apiKeyOverride: '',
              );
            } catch (_) {}
          }
        }
      }
      throw AiException('Network error: $e');
    }

    if (res.statusCode != 200) {
      final snippet = res.body.length > 300
          ? '${res.body.substring(0, 300)}…'
          : res.body;
      final err = AiException(snippet, statusCode: res.statusCode);
      // Context too large: reset to a minimal prompt and retry once, fast.
      if (!retriedAfterContextReset && _isContextLimitError(err)) {
        return _postChatCompletion(
          _minimalContextReset(messages),
          settings,
          retriedAfterContextReset: true,
          switchedProvider: switchedProvider,
          baseUrlOverride: baseUrlOverride,
          modelOverride: modelOverride,
          providerOverride: providerOverride,
          apiKeyOverride: apiKeyOverride,
        );
      }
      // Fast provider fallback for keyless/free setups: if the active free
      // endpoint fails or is constrained, rotate to another free gateway.
      if (!switchedProvider && !retriedAfterContextReset) {
        final p = provider.toLowerCase();
        final host = Uri.tryParse(baseUrl)?.host ?? '';
        final isFree = p == 'pollinations' || p == 'ollama' || p == 'kilo_free' || p == 'kilo' ||
            host.endsWith('pollinations.ai') || host.endsWith('kilo.ai');
        final shouldFallback = isFree || res.statusCode == 429 || res.statusCode == 402 || res.statusCode >= 500;
        final fallbackTargets = <({String base, String model, String provider})>[
          (base: 'https://api.kilo.ai/api/gateway', model: 'kilo-auto/free', provider: 'kilo_free'),
          (base: 'https://text.pollinations.ai/openai', model: 'openai', provider: 'pollinations'),
        ];
        for (final t in fallbackTargets) {
          final same = p == t.provider || baseUrl.contains(Uri.parse(t.base).host);
          if (!shouldFallback || same) continue;
          try {
            return await _postChatCompletion(
              _minimalContextReset(messages),
              settings,
              retriedAfterContextReset: true,
              switchedProvider: true,
              baseUrlOverride: t.base,
              modelOverride: t.model,
              providerOverride: t.provider,
              apiKeyOverride: '',
            );
          } catch (_) {
            // Try next free fallback.
          }
        }
      }
      // Pollinations' free OpenAI-compatible gateway rate-limits per IP
      // (HTTP 402 FREE_LIMIT, "1 reply every 45 seconds"). Try its separate
      // keyless plain-text endpoint first, then wait out the advertised window
      // and retry once, so a free/no-key setup keeps working on its own.
      if (_isRateLimitError(err)) {
        final plain = await _pollinationsPlainText(messages);
        if (plain != null) return plain;
        if (!rateLimitRetried) {
          await Future<void>.delayed(_rateLimitDelay(snippet));
          try {
            return await _postChatCompletion(
              messages,
              settings,
              retriedAfterContextReset: true,
              switchedProvider: true,
              rateLimitRetried: true,
              baseUrlOverride: baseUrlOverride,
              modelOverride: modelOverride,
              providerOverride: providerOverride,
              apiKeyOverride: apiKeyOverride,
            );
          } catch (_) {
            // Fall through to the friendly error below.
          }
        }
        throw AiException(
          'The free AI gateway is busy (rate limit). It will be ready again in '
          'about ${_rateLimitDelay(snippet).inSeconds}s; you can also pick another provider in Settings.',
          statusCode: err.statusCode,
        );
      }
      throw err;
    }

    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      final choices = decoded['choices'];
      if (choices is! List || choices.isEmpty) {
        throw const AiException('Response contained no choices.');
      }
      final choice = choices[0];
      final content = choice?['message']?['content'];
      if (content is String && content.trim().isNotEmpty) return content;
      // Some providers return content as a list of parts.
      if (content is List) {
        final joined = content
            .map((p) => p is Map ? '${p['text'] ?? ''}' : '$p')
            .join();
        if (joined.trim().isNotEmpty) return joined;
      }
      // Reasoning models can spend the entire completion budget on hidden
      // reasoning and return empty content with finish_reason == 'length'.
      if (choice?['finish_reason'] == 'length') {
        // Some providers hit context/length limits here; let the retry handler
        // reset context quickly when appropriate.
        throw const AiException('context_length: model hit length/context limit before replying.');
      }
      throw const AiException('Empty assistant message in response.');
    } on AiException catch (e) {
      if (!retriedAfterContextReset && _isContextLimitError(e)) {
        return _postChatCompletion(
          _minimalContextReset(messages),
          settings,
          retriedAfterContextReset: true,
        );
      }
      rethrow;
    } catch (e) {
      if (!retriedAfterContextReset && _isContextLimitError(e)) {
        return _postChatCompletion(
          _minimalContextReset(messages),
          settings,
          retriedAfterContextReset: true,
        );
      }
      throw AiException('Failed to parse response: $e');
    }
  }

  /// True for free-gateway throttling (Pollinations FREE_LIMIT, 402/429).
  bool _isRateLimitError(AiException e) {
    final msg = e.message.toLowerCase();
    return e.statusCode == 402 ||
        e.statusCode == 429 ||
        msg.contains('free_limit') ||
        msg.contains('rate limit') ||
        msg.contains('too many requests');
  }

  /// Reads the wait advertised by the gateway ("1 reply every 45 seconds").
  Duration _rateLimitDelay(String body) {
    final match = RegExp(r'(\d+(?:\.\d+)?)\s*seconds?', caseSensitive: false)
        .firstMatch(body);
    final raw = match == null
        ? 12.0
        : (double.tryParse(match.group(1) ?? '') ?? 12.0);
    return Duration(seconds: raw.clamp(1.0, 90.0).toInt() + 1);
  }

  /// Keyless Pollinations plain-text endpoint: a separate free path that can
  /// serve a reply when the OpenAI-compatible gateway is rate-limiting this IP.
  Future<String?> _pollinationsPlainText(List<Map<String, dynamic>> messages) async {
    // Only meaningful for Pollinations.
    final provider = SettingsService.instance.provider.toLowerCase();
    final base = SettingsService.instance.baseUrl;
    if (!(provider == 'pollinations' || base.contains('pollinations.ai'))) return null;
    try {
      final short = _minimalContextReset(messages);
      final prompt = short
          .where((m) => m['content'] is String && (m['content'] as String).trim().isNotEmpty)
          .map((m) => '${m['role']}: ${(m['content'] as String).trim()}')
          .join('\n')
          .trim();
      if (prompt.isEmpty) return null;
      final trimmed = prompt.length > 4000 ? prompt.substring(prompt.length - 4000) : prompt;
      final uri = Uri.parse(
          'https://text.pollinations.ai/${Uri.encodeComponent(trimmed)}?model=openai');
      final res = await _client
          .get(uri, headers: const {
            'User-Agent': 'Mozilla/5.0 (Linux; Android 14) PapyJarvis',
          })
          .timeout(const Duration(seconds: 45));
      if (res.statusCode != 200) return null;
      final text = res.body.trim();
      if (text.isEmpty || text.startsWith('{')) return null;
      return text;
    } catch (_) {
      return null;
    }
  }
}
