import 'package:intl/intl.dart';

import 'package:url_launcher/url_launcher.dart';

import 'app_launcher_service.dart';
import 'papyjarvis_tools_service.dart';
import 'system_control_service.dart';
import 'todo_service.dart';

/// The kind of on-device action an offline command maps to.
enum OfflineActionType {
  volumeUp,
  volumeDown,
  volumeSet,
  mute,
  unmute,
  brightnessUp,
  brightnessDown,
  brightnessSet,
  torchOn,
  torchOff,
  timeNow,
  dateToday,
  batteryStatus,
  openApp,
  openUrl,
  calculate,
  addTodo,
  listTodos,
}

/// A parsed offline command. [match] is pure parsing with no side effects,
/// so it is unit-testable without a device; [OfflineCommandService.tryHandle]
/// executes it.
class OfflineCommand {
  final OfflineActionType type;

  /// 0.0–1.0 for volume/brightness set commands.
  final double? level;

  /// Computed result for calculator commands.
  final double? result;

  /// Todo title for addTodo commands.
  final String? todoTitle;

  /// App name for open-app commands.
  final String? appName;

  /// URL for open-url commands.
  final String? url;

  /// Ready-to-speak reply for purely local answers (time/date/calculator).
  final String? reply;

  const OfflineCommand({
    required this.type,
    this.level,
    this.result,
    this.todoTitle,
    this.appName,
    this.url,
    this.reply,
  });
}

/// Offline fallback engine.
///
/// Handles simple, unambiguous device commands entirely on-device — volume,
/// brightness, torch, clock/date, battery level, arithmetic and to-dos —
/// with no network and no LLM call. Anything it does not recognise returns
/// null so the normal PapyJarvis pipeline (which may need the cloud LLM)
/// still gets its turn. This keeps the core "Hey PapyJarvis" experience
/// working in aeroplane mode, dead zones, or when the AI provider is down.
class OfflineCommandService {
  OfflineCommandService._();
  static final OfflineCommandService instance = OfflineCommandService._();

  /// Parses [raw] speech into an [OfflineCommand], or null when the command
  /// is not one of the supported offline patterns.
  static OfflineCommand? match(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.isEmpty) return null;

    // --- To-dos -------------------------------------------------------------
    final addTodoPrefixed = RegExp(
      r'^add\s+(?:a\s+)?(?:todo|to-do|task)(?:\s+list)?\s*:?\s*(.+)$',
    ).firstMatch(lower);
    if (addTodoPrefixed != null) {
      final title = addTodoPrefixed.group(1)!.trim();
      if (title.isNotEmpty) {
        return OfflineCommand(type: OfflineActionType.addTodo, todoTitle: title);
      }
    }
    final addTodoTo = RegExp(
      r'^(?:add|put|create)\s+(.+?)\s+to\s+(?:my\s+|the\s+)?(?:todo|to-do)(?:\s+list)?$',
    ).firstMatch(lower);
    if (addTodoTo != null) {
      final title = addTodoTo.group(1)!.trim();
      if (title.isNotEmpty &&
          !title.startsWith('something') &&
          title != 'to do') {
        return OfflineCommand(type: OfflineActionType.addTodo, todoTitle: title);
      }
    }
    if (lower == 'list my todos' ||
        lower == 'show my todos' ||
        lower == 'list todos' ||
        lower == 'what is on my todo list' ||
        lower == "what's on my todo list" ||
        lower == 'what are my todos') {
      return const OfflineCommand(type: OfflineActionType.listTodos);
    }

    // --- Calculator ---------------------------------------------------------
    // Anchored: a compound request like "calculate 25% of 600 and turn on
    // the flashlight" must fall through to the multi-task decoupler, not
    // be swallowed by the calculator alone.
    final percentOf = RegExp(
      r"^(?:calculate|compute|what is|what's|how much is)?\s*(\d+(?:\.\d+)?)\s*(?:%|percent)\s+of\s+(\d+(?:\.\d+)?)\s*\.?$",
    ).firstMatch(lower);
    if (percentOf != null) {
      final pct = double.parse(percentOf.group(1)!);
      final of = double.parse(percentOf.group(2)!);
      final result = pct / 100 * of;
      return OfflineCommand(
        type: OfflineActionType.calculate,
        result: result,
        reply: '${_fmt(pct)} percent of ${_fmt(of)} is ${_fmt(result)}.',
      );
    }
    final expression = _extractExpression(lower);
    if (expression != null) {
      final value = _evaluate(expression);
      if (value != null) {
        return OfflineCommand(
          type: OfflineActionType.calculate,
          result: value,
          reply: '$expression equals ${_fmt(value)}.',
        );
      }
    }

    // --- Volume / brightness levels ----------------------------------------
    final volumeSet = RegExp(
      r'set\s+(?:the\s+)?volume\s+to\s+(\d+(?:\.\d+)?)\s*(%|percent)?',
    ).firstMatch(lower);
    if (volumeSet != null) {
      return OfflineCommand(
        type: OfflineActionType.volumeSet,
        level: _toLevel(volumeSet.group(1)!, volumeSet.group(2)),
      );
    }
    final brightnessSet = RegExp(
      r'set\s+(?:the\s+)?brightness\s+to\s+(\d+(?:\.\d+)?)\s*(%|percent)?',
    ).firstMatch(lower);
    if (brightnessSet != null) {
      return OfflineCommand(
        type: OfflineActionType.brightnessSet,
        level: _toLevel(brightnessSet.group(1)!, brightnessSet.group(2)),
      );
    }

    // --- Torch (check "off" first so "turn off the flashlight" wins) -------
    if (lower.contains('flashlight off') ||
        lower.contains('torch off') ||
        lower.contains('turn off the flashlight') ||
        lower.contains('turn off the torch') ||
        lower.contains('switch off the torch') ||
        lower.contains('switch off the flashlight')) {
      return const OfflineCommand(type: OfflineActionType.torchOff);
    }
    if (lower.contains('flashlight on') ||
        lower.contains('torch on') ||
        lower.contains('turn on the flashlight') ||
        lower.contains('turn on the torch') ||
        lower.contains('switch on the torch') ||
        lower.contains('switch on the flashlight')) {
      return const OfflineCommand(type: OfflineActionType.torchOn);
    }

    // --- Clock / date / battery (anchored so questions about other
    //     schedules that merely mention "time" are not hijacked) -----------
    if (RegExp(r"^(what(?:'s| is)?\s+(?:the\s+)?time(?:\s+is\s+it)?|current time|tell me the time|time now)\s*\.?$")
        .hasMatch(lower)) {
      final now = DateTime.now();
      return OfflineCommand(
        type: OfflineActionType.timeNow,
        reply: "It's ${DateFormat('h:mm a').format(now)}.",
      );
    }
    if (RegExp(r"^(what(?:'s| is)?\s+(?:today|the date(?:\s+today)?|the day(?:\s+is\s+it)?)|current date|today's date|what day is it|what is today's date)\s*\.?$")
        .hasMatch(lower)) {
      final now = DateTime.now();
      return OfflineCommand(
        type: OfflineActionType.dateToday,
        reply: "Today is ${DateFormat('EEEE, MMMM d, yyyy').format(now)}.",
      );
    }
    if (lower.contains('battery level') ||
        lower.contains('battery status') ||
        lower.contains('battery percentage') ||
        lower.contains('how much battery')) {
      return const OfflineCommand(type: OfflineActionType.batteryStatus);
    }

    // --- Open app / URL (fast local, no LLM) --------------------------------
    // Only simple direct forms; complex multi-step requests fall through.
    final openMatch = RegExp(r'^(?:open|launch|start)\s+(.+)$').firstMatch(lower);
    if (openMatch != null) {
      final target = openMatch.group(1)!.trim();
      final complex = target.contains(' and ') || target.contains(' then ') || target.contains(' send ') || target.contains(' message') || target.contains(' search ') || target.contains(' play ');
      final isWeb = target.startsWith('http://') || target.startsWith('https://') || target.endsWith('.com') || target.endsWith('.org') || target.endsWith('.net') || target.endsWith('.io') || target.contains('.com/') || target.contains('.ng');
      if (!complex && target.isNotEmpty) {
        if (isWeb) {
          var url = target;
          if (!url.startsWith('http')) url = 'https://$url';
          return OfflineCommand(type: OfflineActionType.openUrl, url: url, reply: 'Opening ${openMatch.group(1)!.trim()}, sir.');
        }
        // Avoid hijacking "open settings" style generic system phrases handled elsewhere; but launcher can try.
        return OfflineCommand(type: OfflineActionType.openApp, appName: target, reply: 'Opening $target, sir.');
      }
    }
    final searchMatch = RegExp(r'^(?:google|search(?: for)?|look up)\s+(.+)$').firstMatch(lower);
    if (searchMatch != null) {
      final q = searchMatch.group(1)!.trim();
      if (q.isNotEmpty && !q.contains(' on my ') && !q.contains(' in my ')) {
        final url = 'https://www.google.com/search?q=${Uri.encodeComponent(q)}';
        return OfflineCommand(type: OfflineActionType.openUrl, url: url, appName: 'browser', reply: 'Searching for $q, sir.');
      }
    }

    // --- Volume / brightness steps ------------------------------------------
    if (lower.contains('unmute') || lower.contains('un-mute')) {
      return const OfflineCommand(type: OfflineActionType.unmute);
    }
    if (RegExp(r'\b(mute|silence)\b').hasMatch(lower) &&
        (lower.contains('volume') ||
            lower.contains('sound') ||
            lower == 'mute' ||
            lower.contains('silence the phone'))) {
      return const OfflineCommand(type: OfflineActionType.mute);
    }
    if (lower.contains('volume up') ||
        lower.contains('volume down') ||
        lower.contains('turn up the volume') ||
        lower.contains('turn down the volume') ||
        lower.contains('increase the volume') ||
        lower.contains('decrease the volume') ||
        lower.contains('lower the volume')) {
      final down = lower.contains('down') ||
          lower.contains('lower') ||
          lower.contains('decrease');
      return OfflineCommand(
        type: down ? OfflineActionType.volumeDown : OfflineActionType.volumeUp,
      );
    }
    if (lower.contains('brightness up') ||
        lower.contains('turn up the brightness') ||
        lower.contains('increase the brightness') ||
        lower.contains('brighten')) {
      return const OfflineCommand(type: OfflineActionType.brightnessUp);
    }
    if (lower.contains('brightness down') ||
        lower.contains('turn down the brightness') ||
        lower.contains('decrease the brightness') ||
        lower.contains('dim the screen') ||
        lower.contains('dim screen')) {
      return const OfflineCommand(type: OfflineActionType.brightnessDown);
    }

    return null;
  }

  /// Executes a matching offline command and returns the reply to speak,
  /// or null when [raw] is not an offline command.
  Future<String?> tryHandle(String raw) async {
    final command = match(raw);
    if (command == null) return null;

    final system = SystemControlService.instance;
    switch (command.type) {
      case OfflineActionType.volumeUp:
        await system.volumeUp();
        return 'Volume raised.';
      case OfflineActionType.volumeDown:
        await system.volumeDown();
        return 'Volume lowered.';
      case OfflineActionType.volumeSet:
        await system.setVolume(command.level ?? 0.5);
        return 'Volume set to ${((command.level ?? 0.5) * 100).round()} percent.';
      case OfflineActionType.mute:
        await system.setMuted(true);
        return 'Muted.';
      case OfflineActionType.unmute:
        await system.setMuted(false);
        return 'Sound back on.';
      case OfflineActionType.brightnessUp:
        final up = await system.getBrightness() ?? 0.5;
        await system.setBrightness((up + 0.2).clamp(0.0, 1.0));
        return 'Brightness raised.';
      case OfflineActionType.brightnessDown:
        final down = await system.getBrightness() ?? 0.5;
        await system.setBrightness((down - 0.2).clamp(0.0, 1.0));
        return 'Brightness lowered.';
      case OfflineActionType.brightnessSet:
        await system.setBrightness(command.level ?? 0.5);
        return 'Brightness set to ${((command.level ?? 0.5) * 100).round()} percent.';
      case OfflineActionType.torchOn:
        await PapyJarvisToolsService.instance.setTorch(true);
        return 'Flashlight on.';
      case OfflineActionType.torchOff:
        await PapyJarvisToolsService.instance.setTorch(false);
        return 'Flashlight off.';
      case OfflineActionType.timeNow:
      case OfflineActionType.dateToday:
      case OfflineActionType.calculate:
        return command.reply;
      case OfflineActionType.batteryStatus:
        try {
          final status =
              await PapyJarvisToolsService.instance.getBatteryStatus();
          final level = status['level'];
          final charging = status['isCharging'] == true || status['charging'] == true;
          if (level is num && level >= 0) {
            return 'Battery at ${level.round()} percent${charging ? ', charging' : ''}.';
          }
        } catch (_) {}
        return 'I could not read the battery level just now.';
      case OfflineActionType.openApp:
        final name = command.appName?.trim() ?? '';
        if (name.isEmpty) return null;
        final launched = await AppLauncherService.instance.launch(name);
        if (launched != null) {
          return command.reply ?? 'Opening $name, sir.';
        }
        return null;
      case OfflineActionType.openUrl:
        final url = command.url?.trim() ?? '';
        if (url.isEmpty) return null;
        try {
          final uri = Uri.parse(url);
          final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
          if (ok) return command.reply ?? 'Opening that now, sir.';
        } catch (_) {}
        return null;
      case OfflineActionType.addTodo:
        final title = command.todoTitle ?? '';
        if (title.isEmpty) return null;
        await TodoService.instance.addTask(title);
        return 'Added "$title" to your to-do list.';
      case OfflineActionType.listTodos:
        await TodoService.instance.init();
        final pending = TodoService.instance.pendingItems;
        if (pending.isEmpty) return 'Your to-do list is empty.';
        final titles = pending.take(5).map((t) => t.title).join(', ');
        return 'You have ${pending.length} pending ${pending.length == 1 ? 'task' : 'tasks'}: $titles.';
    }
  }

  /// "40" + "%" -> 0.40; "0.4" -> 0.4; "40" -> 0.40.
  static double _toLevel(String rawNumber, String? suffix) {
    final value = double.tryParse(rawNumber) ?? 0;
    if (suffix != null || value > 1) {
      return (value / 100).clamp(0.0, 1.0);
    }
    return value.clamp(0.0, 1.0);
  }

  static String _fmt(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toStringAsFixed(4).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }

  /// Extracts a bare arithmetic expression from speech like
  /// "calculate 12 * 8 + 3" or "what is 100 divided by 4" (the latter is
  /// normalised to symbols first). Returns null when there is no operator.
  static String? _extractExpression(String lower) {
    var text = lower.trim();
    text = text.replaceAll(
      RegExp(r"^(calculate|compute|what is|what's|how much is)\s+"),
      '',
    );
    text = text
        .replaceAll('divided by', '/')
        .replaceAll('multiplied by', '*')
        .replaceAll('plus', '+')
        .replaceAll('minus', '-')
        .replaceAll('times', '*')
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('x', '*')
        .replaceAll(',', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    // Keep only expression characters; anything else means "not maths".
    // (The word-boundary check in _evaluate's parser rejects leftovers.)
    if (!RegExp(r'^[0-9.+\-*/() ]+$').hasMatch(text)) return null;
    if (!RegExp(r'[+\-*/]').hasMatch(text)) return null;
    return text;
  }

  static double? _evaluate(String expression) {
    try {
      final parser = _ExpressionParser(expression);
      final value = parser.parseExpression();
      parser.expectEnd();
      if (!value.isFinite) return null;
      return value;
    } catch (_) {
      return null;
    }
  }
}

/// Tiny recursive-descent arithmetic parser (+ - * /, parentheses,
/// unary minus). Written to be obviously safe: input characters are
/// validated by [_ExpressionParser] itself, nothing is ever eval'd.
class _ExpressionParser {
  final String input;
  int _pos = 0;

  _ExpressionParser(this.input);

  double parseExpression() {
    var value = parseTerm();
    while (true) {
      _skipSpaces();
      if (_consume('+')) {
        value += parseTerm();
      } else if (_consume('-')) {
        value -= parseTerm();
      } else {
        return value;
      }
    }
  }

  double parseTerm() {
    var value = parseFactor();
    while (true) {
      _skipSpaces();
      if (_consume('*')) {
        value *= parseFactor();
      } else if (_consume('/')) {
        final divisor = parseFactor();
        if (divisor == 0) throw const FormatException('division by zero');
        value /= divisor;
      } else {
        return value;
      }
    }
  }

  double parseFactor() {
    _skipSpaces();
    if (_consume('-')) return -parseFactor();
    if (_consume('(')) {
      final value = parseExpression();
      _skipSpaces();
      if (!_consume(')')) throw const FormatException('missing )');
      return value;
    }
    return _parseNumber();
  }

  double _parseNumber() {
    final start = _pos;
    var seenDigit = false;
    while (_pos < input.length) {
      final ch = input[_pos];
      if (_isDigit(ch)) {
        seenDigit = true;
        _pos++;
      } else if (ch == '.') {
        _pos++;
      } else {
        break;
      }
    }
    if (!seenDigit) throw const FormatException('expected a number');
    final value = double.tryParse(input.substring(start, _pos));
    if (value == null) throw const FormatException('bad number');
    return value;
  }

  void expectEnd() {
    _skipSpaces();
    if (_pos != input.length) {
      throw const FormatException('trailing characters');
    }
  }

  void _skipSpaces() {
    while (_pos < input.length && input[_pos] == ' ') {
      _pos++;
    }
  }

  bool _consume(String ch) {
    if (_pos < input.length && input[_pos] == ch) {
      _pos++;
      return true;
    }
    return false;
  }

  static bool _isDigit(String ch) {
    final code = ch.codeUnitAt(0);
    return code >= 48 && code <= 57;
  }
}
