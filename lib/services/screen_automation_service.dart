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

  /// Dumps the current accessibility tree. Returns an empty list when the
  /// service is off or the screen is locked.
  Future<List<ScreenNode>> dumpScreen() async {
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

  /// Finds a node by label within [nodes] (or the last dump) and taps its
  /// center. Exact matches win over partial matches. Also supports matching
  /// by node index (e.g. "#3", "[3]", "#3 \"Sign in\"") and cleans wrapping quotes.
  Future<bool> clickText(String text, {List<ScreenNode>? nodes}) async {
    final pool = nodes ?? _lastNodes;
    var q = text.trim();
    if (q.isEmpty || pool.isEmpty) return false;

    // 1. Check if model targeted by node index: e.g. "#3", "[3]", "#3 \"Sign in\"" or "3"
    final indexMatch =
        RegExp(r'^(?:#|\[)?(\d+)(?:\])?(?:\s+["\x27]?([^"\x27]+)["\x27]?)?$').firstMatch(q);
    if (indexMatch != null) {
      final idx = int.tryParse(indexMatch.group(1)!);
      if (idx != null) {
        for (final n in pool) {
          if (n.index == idx) {
            return clickNode(n);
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
    if (q.isEmpty) return false;

    ScreenNode? exact;
    ScreenNode? partial;
    for (final n in pool) {
      if (!n.isEnabled) continue;
      final label = n.label.toLowerCase();
      if (label == q && (n.isClickable || n.isCheckable)) {
        exact ??= n;
      } else if (label == q) {
        exact ??= n;
      } else if (n.matches(q)) {
        partial ??= n;
      }
    }
    final target = exact ?? partial;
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

  Future<bool> typeText(String text) async =>
      await _channel.invokeMethod<bool>('typeText', {'text': text}) ?? false;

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

  /// Compacts a raw node list into a text dump for the LLM.
  ///
  /// Line format:
  /// `#3 "Sign in" [Button] @(540,1210) clickable`
  ///
  /// Nodes without any label are kept only when they are interactive
  /// (so the model can still target them by coordinates).
  String formatNodes(List<ScreenNode> nodes) {
    final kept = nodes.where((n) => n.hasLabel || n.isInteractive).toList();
    if (kept.isEmpty) return '(screen is empty or not readable)';

    final buffer = StringBuffer();
    for (final n in kept) {
      buffer.write('#${n.index} ');
      if (n.hasLabel) buffer.write('"${_cleanLabel(n.label)}" ');
      buffer.write('[${n.shortClass}] ');
      buffer.write('@(${n.centerX},${n.centerY})');
      final flags = <String>[
        if (n.isClickable) 'clickable',
        if (n.isEditable) 'editable',
        if (n.isScrollable) 'scrollable',
        if (n.isCheckable) 'checkable',
        if (!n.isEnabled) 'disabled',
      ];
      if (flags.isNotEmpty) buffer.write(' ${flags.join(' ')}');
      buffer.writeln();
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
