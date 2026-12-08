import 'package:flutter_test/flutter_test.dart';

import 'package:papyjarvis/models/screen_node.dart';
import 'package:papyjarvis/services/screen_automation_service.dart';

ScreenNode node({
  required int index,
  String text = '',
  String contentDescription = '',
  String className = 'android.widget.Button',
  String viewId = '',
  bool clickable = false,
  bool editable = false,
  bool scrollable = false,
  bool checkable = false,
  bool enabled = true,
  bool longClickable = false,
  bool focused = false,
  bool selected = false,
  bool checked = false,
  String packageName = '',
  String hintText = '',
  int cx = 100,
  int cy = 200,
}) {
  return ScreenNode(
    index: index,
    text: text,
    contentDescription: contentDescription,
    className: className,
    viewId: viewId,
    isClickable: clickable,
    isEditable: editable,
    isScrollable: scrollable,
    isCheckable: checkable,
    isEnabled: enabled,
    isLongClickable: longClickable,
    isFocused: focused,
    isSelected: selected,
    isChecked: checked,
    packageName: packageName,
    hintText: hintText,
    left: cx - 10,
    top: cy - 10,
    right: cx + 10,
    bottom: cy + 10,
    centerX: cx,
    centerY: cy,
  );
}

void main() {
  group('ScreenAutomationService.formatNodes', () {
    test('splits actionable elements from read-only screen text', () {
      final dump = ScreenAutomationService.instance.formatNodes([
        node(index: 0, text: 'Sign in', clickable: true, cx: 540, cy: 1210),
        node(index: 1, text: 'Welcome back', className: 'android.widget.TextView'),
        node(
          index: 2,
          className: 'android.widget.EditText',
          editable: true,
          focused: true,
          hintText: 'Search messages',
          cx: 400,
          cy: 300,
        ),
        node(index: 3, text: 'Forgot password?', className: 'android.widget.TextView'),
      ]);

      expect(dump, contains('ELEMENTS:'));
      expect(dump, contains('#0 "Sign in" [Button] @(540,1210) clickable'));
      // The hint is the field's label fallback, so it prints as the label.
      expect(dump, contains('#2 "Search messages" [EditText] @(400,300) editable focused'));
      expect(dump, contains('SCREEN TEXT:'));
      expect(dump, contains('Welcome back'));
      expect(dump, contains('Forgot password?'));
      // Read-only text carries no coordinates/indices.
      expect(dump, isNot(contains('#1')));
      expect(dump, isNot(contains('#3')));
    });

    test('deduplicates repeated screen text and identical elements', () {
      final dump = ScreenAutomationService.instance.formatNodes([
        node(index: 0, text: 'Hello', clickable: true, cx: 10, cy: 10),
        node(index: 1, text: 'Hello', clickable: true, cx: 10, cy: 10),
        node(index: 2, text: 'Same line', className: 'android.widget.TextView'),
        node(index: 3, text: 'Same line', className: 'android.widget.TextView', cy: 999),
      ]);

      expect('Hello'.allMatches(dump).length, 1);
      expect('Same line'.allMatches(dump).length, 1);
    });

    test('groups by package when several windows are present', () {
      final dump = ScreenAutomationService.instance.formatNodes([
        node(index: 0, text: 'Back', clickable: true, packageName: 'com.example.a'),
        node(index: 1, text: 'Send', clickable: true, packageName: 'com.example.b', cx: 900),
      ]);

      expect(dump, contains('WINDOW com.example.a:'));
      expect(dump, contains('WINDOW com.example.b:'));
    });

    test('shows toggle and selection state flags', () {
      final dump = ScreenAutomationService.instance.formatNodes([
        node(index: 0, text: 'Wi-Fi', checkable: true, checked: true),
        node(index: 1, text: 'Home tab', clickable: true, selected: true),
      ]);

      expect(dump, contains('checkable checked'));
      expect(dump, contains('clickable selected'));
    });

    test('long labels are passed in full, never truncated', () {
      final longLabel = 'A very long button label ${'x' * 200}';
      final dump = ScreenAutomationService.instance.formatNodes([
        node(index: 0, text: longLabel, clickable: true),
      ]);

      expect(dump, contains(longLabel));
    });
  });

  group('ScreenAutomationService.fingerprint', () {
    test('ignores coordinates but reacts to content changes', () {
      final service = ScreenAutomationService.instance;
      final a = [
        node(index: 0, text: 'Hello', clickable: true, cx: 10, cy: 10),
        node(index: 1, text: 'World', className: 'android.widget.TextView', cx: 10, cy: 90),
      ];
      final moved = [
        node(index: 0, text: 'Hello', clickable: true, cx: 500, cy: 800),
        node(index: 1, text: 'World', className: 'android.widget.TextView', cx: 700, cy: 900),
      ];
      final changed = [
        node(index: 0, text: 'Goodbye', clickable: true, cx: 10, cy: 10),
        node(index: 1, text: 'World', className: 'android.widget.TextView', cx: 10, cy: 90),
      ];

      expect(service.fingerprint(a), service.fingerprint(moved));
      expect(service.fingerprint(a), isNot(service.fingerprint(changed)));
    });
  });

  group('ScreenAutomationService.resolveClickTarget', () {
    test('clickable exact match beats an earlier non-clickable exact match', () {
      final pool = [
        node(index: 0, text: 'Settings', className: 'android.widget.TextView'),
        node(index: 1, text: 'Settings', clickable: true),
      ];

      final target = ScreenAutomationService.resolveClickTarget('Settings', pool);
      expect(target, isNotNull);
      expect(target!.index, 1);
    });

    test('disabled elements are never selected', () {
      final pool = [
        node(index: 0, text: 'Settings', clickable: true, enabled: false),
        node(index: 1, text: 'Settings overview', clickable: true),
      ];

      final target = ScreenAutomationService.resolveClickTarget('Settings', pool);
      expect(target, isNotNull);
      expect(target!.index, 1);
    });

    test('explicit node index resolves, disabled index does not', () {
      final pool = [
        node(index: 3, text: 'Save', clickable: true),
        node(index: 4, text: 'Delete', clickable: true, enabled: false),
      ];

      expect(
        ScreenAutomationService.resolveClickTarget('#3', pool)?.index,
        3,
      );
      expect(
        ScreenAutomationService.resolveClickTarget('#4', pool),
        isNull,
      );
    });

    test('hint-only input fields are findable by their hint', () {
      final pool = [
        node(
          index: 0,
          className: 'android.widget.EditText',
          editable: true,
          hintText: 'Search messages',
        ),
      ];

      expect(pool.first.label, 'Search messages');
      expect(
        ScreenAutomationService.resolveClickTarget('Search messages', pool)?.index,
        0,
      );
    });
  });

  group('ScreenNode.fromMap (new native fields)', () {
    test('parses state, package and hint fields with safe defaults', () {
      final full = ScreenNode.fromMap({
        'index': 5,
        'text': '',
        'contentDescription': '',
        'className': 'android.widget.CheckBox',
        'viewId': 'com.example:id/wifi',
        'packageName': 'com.example.settings',
        'hintText': 'Wi-Fi',
        'isClickable': true,
        'isEditable': false,
        'isScrollable': false,
        'isCheckable': true,
        'isEnabled': true,
        'isLongClickable': true,
        'isFocused': true,
        'isSelected': false,
        'isChecked': true,
        'left': 10,
        'top': 20,
        'right': 110,
        'bottom': 70,
        'centerX': 60,
        'centerY': 45,
      });
      expect(full.packageName, 'com.example.settings');
      expect(full.isChecked, isTrue);
      expect(full.isFocused, isTrue);
      expect(full.isLongClickable, isTrue);
      expect(full.isInteractive, isTrue);
      expect(full.label, 'Wi-Fi'); // falls back to the hint

      final legacy = ScreenNode.fromMap({'index': 1, 'text': 'Old dump'});
      expect(legacy.packageName, '');
      expect(legacy.isChecked, isFalse);
      expect(legacy.hintText, '');
    });
  });
}
