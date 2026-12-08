import 'package:flutter/services.dart';

import '../models/screen_node.dart';

/// Thin, safe wrapper around the `com.papyjarvis/accessibility`
/// MethodChannel implemented by `MainActivity` / `AgentAccessibilityService`.
///
/// Also owns the text formatting that turns the raw node list into a compact,
/// LLM-friendly screen description (minimizing token usage).
class ScreenAutomationService {
  ScreenAutomationService._();
  static final ScreenAutomationService instance = ScreenAutomationService._();

  static const MethodChannel _channel =
      MethodChannel('com.papyjarvis/accessibility');

  List<ScreenNode> _lastNodes = const [];

  /// Nodes from the most recent [dumpScreen] call (used to resolve
  /// `click_text` actions without re-dumping).
  List<ScreenNode> get lastNodes => _lastNodes;

  // ------------------------------------------------------------------
  // Service status / settings shortcuts
  // ------------------------------------------------------------------

  Future<bool> isServiceEnabled() async {
    try {
      final result = await _channel.invokeMethod<bool>('isServiceEnabled');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openAccessibilitySettings() =>
      _channel.invokeMethod<void>('openAccessibilitySettings');

  Future<void> openAppInfoSettings() =>
      _channel.invokeMethod<void>('openAppInfoSettings');

  /// Starts the microphone foreground service that keeps hands-free
  /// wake-word listening alive in the background / with the screen off
  /// (Android 12+ rule). Best-effort: failures are swallowed so voice
  /// control in the foreground still works without it.
  Future<void> startMicForegroundService() async {
    try {
      await _channel.invokeMethod<dynamic>('startMicService');
    } catch (_) {}
  }

  Future<void> stopMicForegroundService() async {
    try {
      await _channel.invokeMethod<dynamic>('stopMicService');
    } catch (_) {}
  }

  /// Turns the screen on (assistant-style) when the wake word is heard on
  /// a dark/locked phone. Best-effort.
  Future<void> wakeDevice() async {
    try {
      await _channel.invokeMethod<dynamic>('wakeDevice');
    } catch (_) {}
  }

  Future<Size> getScreenSize() async {
    final map = await _channel
        .invokeMapMethod<String, dynamic>('getScreenSize');
    return Size(
      (map?['width'] as num?)?.toInt() ?? 0,
      (map?['height'] as num?)?.toInt() ?? 0,
    );
  }

  // ------------------------------------------------------------------
  // Screen reading
  // ------------------------------------------------------------------

  /// Dumps the current accessibility tree (all foreign windows, visible
  /// bounds only). Returns an empty list when the service is off, the
  /// screen is locked, or the channel call fails mid-transition — callers
  /// treat that as "screen not readable yet" and retry next round.
  Future<List<ScreenNode>> dumpScreen() async {
    try {
      final raw = await _channel.invokeListMethod<dynamic>('dumpScreen');
      if (raw == null) {
        _lastNodes = const [];
        return _lastNodes;
      }
      _lastNodes = raw
          .whereType<Map>()
          .map((m) => ScreenNode.fromMap(m))
          .toList(growable: false);
      return _lastNodes;
    } catch (_) {
      _lastNodes = const [];
      return _lastNodes;
    }
  }

  /// Base64-encoded PNG of the screen (Android 11+). Null on failure.
  Future<String?> takeScreenshotBase64() async {
    try {
      return await _channel.invokeMethod<String>('takeScreenshot');
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------------
  // Actions
  // ------------------------------------------------------------------

  Future<bool> clickAt(int x, int y) async =>
      await _channel.invokeMethod<bool>('clickAt', {'x': x, 'y': y}) ?? false;

  Future<bool> clickNode(ScreenNode node) =>
      clickAt(node.centerX, node.centerY);

  /// Pure target selection for [clickText] (unit-testable without a
  /// device). Priority, best first:
  /// 1. explicit node index ("#3", "[3]", "#3 \"Sign in\"") when enabled,
  /// 2. exact label on an interactive node,
  /// 3. exact label on any node,
  /// 4. partial label on an interactive node,
  /// 5. partial label on any node,
  /// 6. view-id tail match.
  /// Disabled nodes are never selected. Wrapping quotes/brackets and
  /// class prefixes like "(Button) Search" are stripped first.
  static ScreenNode? resolveClickTarget(String rawText, List<ScreenNode> pool) {
    var q = rawText.trim();
    if (q.isEmpty || pool.isEmpty) return null;

    // 1. Node-index targeting: e.g. "#3", "[3]", "#3 \"Sign in\"" or "3"
    final indexMatch =
        RegExp(r'^(?:#|\[)?(\d+)(?:\])?(?:\s+["\x27]?([^"\x27]+)["\x27]?)?$').firstMatch(q);
    if (indexMatch != null) {
      final idx = int.tryParse(indexMatch.group(1)!);
      if (idx != null) {
        for (final n in pool) {
          if (n.index == idx) {
            if (n.isEnabled) return n;
            break; // targeted a disabled element: fall through to label
          }
        }
      }
      final subLabel = indexMatch.group(2)?.trim();
      if (subLabel != null && subLabel.isNotEmpty) {
        q = subLabel;
      }
    }

    // 2. Clean up wrapping quotes, brackets, and prefixes: e.g. [0] (Button) Search -> Search
    q = q
        .replaceAll(RegExp(r'^\([a-zA-Z]+\)\s*'), '')
        .replaceAll(RegExp(r'^\[\d+\]\s*'), '')
        .replaceAll(RegExp(r'^["\x27\[\(]+|["\x27\]\)]+$'), '')
        .trim()
        .toLowerCase();
    if (q.isEmpty) return null;

    ScreenNode? exactInteractive;
    ScreenNode? exactAny;
    ScreenNode? partialInteractive;
    ScreenNode? partialAny;
    ScreenNode? viewIdMatch;
    for (final n in pool) {
      if (!n.isEnabled) continue;
      final label = n.label.toLowerCase();
      if (label == q) {
        if (n.isInteractive) {
          exactInteractive ??= n;
        } else {
          exactAny ??= n;
        }
      } else if (label.isNotEmpty && label.contains(q)) {
        if (n.isInteractive) {
          partialInteractive ??= n;
        } else {
          partialAny ??= n;
        }
      } else if (n.matches(q)) {
        // matches() here can only be the view-id tail (label cases are
        // handled above), so it ranks below every label match.
        viewIdMatch ??= n;
      }
    }
    return exactInteractive ??
        exactAny ??
        partialInteractive ??
        partialAny ??
        viewIdMatch;
  }

  /// Finds a node by label within [nodes] (or the last dump) and taps its
  /// center. See [resolveClickTarget] for the matching priority.
  Future<bool> clickText(String text, {List<ScreenNode>? nodes}) async {
    final target = resolveClickTarget(text, nodes ?? _lastNodes);
    if (target == null) return false;
    return clickNode(target);
  }

  Future<bool> swipe({
    required int startX,
    required int startY,
    required int endX,
    required int endY,
    int durationMs = 350,
  }) async =>
      await _channel.invokeMethod<bool>('swipe', {
            'startX': startX,
            'startY': startY,
            'endX': endX,
            'endY': endY,
            'durationMs': durationMs,
          }) ??
      false;

  Future<bool> scroll(String direction) async =>
      await _channel.invokeMethod<bool>('scroll', {'direction': direction}) ??
      false;

  /// Types into the editable matching [target] (hint/label/text) when
  /// given, else the focused editable, else the first editable on screen.
  Future<bool> typeText(String text, {String? target}) async =>
      await _channel.invokeMethod<bool>('typeText', {
            'text': text,
            'target': target,
          }) ??
          false;

  Future<bool> pressKey(String key) async =>
      await _channel.invokeMethod<bool>('pressKey', {'key': key}) ?? false;

  Future<bool> pressBack() => pressKey('back');
  Future<bool> pressHome() => pressKey('home');
  Future<bool> pressEnter() => pressKey('enter');

  // ------------------------------------------------------------------
  // LLM-oriented formatting
  // ------------------------------------------------------------------

  /// Collapses whitespace in a label. Labels are passed to the model in
  /// full — no length truncation.
  static String _cleanLabel(String value) =>
      value.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Stable fingerprint of what is on screen: classes + labels in dump
  /// order, ignoring coordinates. Used for stuck-screen detection — a
  /// status-bar clock ticking must not count as "the screen changed".
  String fingerprint(List<ScreenNode> nodes) {
    final parts = <String>[];
    for (final n in nodes) {
      if (!n.hasLabel && !n.isInteractive) continue;
      parts.add('${n.shortClass}:${_cleanLabel(n.label).toLowerCase()}');
    }
    return parts.join('|');
  }

  /// Renders the screen for the LLM in two sections per window:
  ///
  /// ```
  /// ELEMENTS:
  /// #3 "Sign in" [Button] @(540,1210) clickable
  /// #7 [EditText] @(400,300) editable focused hint="Search messages"
  /// SCREEN TEXT:
  /// Welcome back
  /// Forgot password?
  /// ```
  ///
  /// ELEMENTS are the actionable controls (full detail); SCREEN TEXT is
  /// every other readable text on screen, deduplicated, with no
  /// coordinates — all content is preserved, nothing is capped, but
  /// read-only text costs a fraction of the tokens it used to. Identical
  /// interactive duplicates (same label/center/class, common with
  /// parent+child nodes) are emitted once. With several foreground
  /// packages (split-screen/dialogs), each gets a `WINDOW <pkg>:` header.
  String formatNodes(List<ScreenNode> nodes) {
    final kept = nodes.where((n) => n.hasLabel || n.isInteractive).toList();
    if (kept.isEmpty) return '(screen is empty or not readable)';

    final packageOrder = <String>[];
    for (final n in kept) {
      if (!packageOrder.contains(n.packageName)) {
        packageOrder.add(n.packageName);
      }
    }
    final multiWindow = packageOrder.length > 1;

    final buffer = StringBuffer();

    void writeGroup(List<ScreenNode> group) {
      final seenInteractive = <String>{};
      final interactive = <ScreenNode>[];
      final interactiveLabels = <String>{};
      for (final n in group) {
        if (!n.isInteractive) continue;
        final clean = _cleanLabel(n.label);
        final key = '${clean.toLowerCase()}|${n.centerX},${n.centerY}|${n.shortClass}';
        if (seenInteractive.add(key)) {
          interactive.add(n);
          if (clean.isNotEmpty) interactiveLabels.add(clean.toLowerCase());
        }
      }

      if (interactive.isNotEmpty) {
        buffer.writeln('ELEMENTS:');
        for (final n in interactive) {
          buffer.write('#${n.index} ');
          if (n.hasLabel) buffer.write('"${_cleanLabel(n.label)}" ');
          buffer.write('[${n.shortClass}] ');
          buffer.write('@(${n.centerX},${n.centerY})');
          final flags = <String>[
            if (n.isClickable) 'clickable',
            if (n.isEditable) 'editable',
            if (n.isScrollable) 'scrollable',
            if (n.isCheckable) 'checkable',
            if (n.isChecked) 'checked',
            if (n.isSelected) 'selected',
            if (n.isFocused) 'focused',
            if (n.isLongClickable) 'long-press',
            if (!n.isEnabled) 'disabled',
          ];
          if (flags.isNotEmpty) buffer.write(' ${flags.join(' ')}');
          final hint = _cleanLabel(n.hintText);
          if (hint.isNotEmpty && hint.toLowerCase() != _cleanLabel(n.label).toLowerCase()) {
            buffer.write(' hint="$hint"');
          }
          buffer.writeln();
        }
      }

      final seenText = <String>{...interactiveLabels};
      final texts = <String>[];
      for (final n in group) {
        if (n.isInteractive || !n.hasLabel) continue;
        final clean = _cleanLabel(n.label);
        if (clean.isEmpty) continue;
        if (seenText.add(clean.toLowerCase())) texts.add(clean);
      }
      if (texts.isNotEmpty) {
        buffer.writeln('SCREEN TEXT:');
        for (final t in texts) {
          buffer.writeln(t);
        }
      }
    }

    if (multiWindow) {
      for (final pkg in packageOrder) {
        buffer.writeln('WINDOW ${pkg.isEmpty ? 'unknown' : pkg}:');
        writeGroup(kept.where((n) => n.packageName == pkg).toList());
      }
    } else {
      writeGroup(kept);
    }
    return buffer.toString().trimRight();
  }

}

/// Simple 2D size holder to avoid importing dart:ui into services.
class Size {
  final int width;
  final int height;
  const Size(this.width, this.height);

  @override
  String toString() => '${width}x$height';
}
