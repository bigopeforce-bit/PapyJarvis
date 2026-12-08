import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'security_alert_service.dart';

/// What PapyJarvis may do with an action in a given app.
enum GuardrailDecision {
  /// Proceed without asking.
  allow,

  /// Ask the user first (updates to an explicit allow/block policy aside).
  confirm,

  /// Refuse outright.
  block,
}

/// Per-app standing policy for risky actions.
///
/// - [ask] (default): high-risk actions need confirmation each time.
/// - [allow]: this app may run high-risk actions without asking.
/// - [block]: high-risk actions in this app are always refused.
enum AppGuardrailMode { ask, allow, block }

extension AppGuardrailModeX on AppGuardrailMode {
  String get storageValue => name;

  String get label {
    switch (this) {
      case AppGuardrailMode.ask:
        return 'Ask every time';
      case AppGuardrailMode.allow:
        return 'Always allow';
      case AppGuardrailMode.block:
        return 'Always block';
    }
  }

  static AppGuardrailMode fromStorage(String? raw) {
    return AppGuardrailMode.values.firstWhere(
      (m) => m.name == raw,
      orElse: () => AppGuardrailMode.ask,
    );
  }
}

/// One line of the audit trail: what was attempted, in which app, and what
/// the guardrail decided. Kept on-device only.
class AuditEntry {
  final String id;
  final DateTime at;
  final String appKey;
  final String appLabel;
  final String action;
  final GuardrailDecision decision;
  final String reason;

  const AuditEntry({
    required this.id,
    required this.at,
    required this.appKey,
    required this.appLabel,
    required this.action,
    required this.decision,
    required this.reason,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'at': at.toIso8601String(),
        'appKey': appKey,
        'appLabel': appLabel,
        'action': action,
        'decision': decision.name,
        'reason': reason,
      };

  factory AuditEntry.fromJson(Map<String, dynamic> json) => AuditEntry(
        id: json['id']?.toString() ?? '',
        at: DateTime.tryParse(json['at']?.toString() ?? '') ?? DateTime.now(),
        appKey: json['appKey']?.toString() ?? 'unknown',
        appLabel: json['appLabel']?.toString() ?? 'Unknown app',
        action: json['action']?.toString() ?? '',
        decision: GuardrailDecision.values.firstWhere(
          (d) => d.name == json['decision'],
          orElse: () => GuardrailDecision.allow,
        ),
        reason: json['reason']?.toString() ?? '',
      );
}

/// Result of evaluating one planned action against the guardrails.
class GuardrailAssessment {
  final GuardrailDecision decision;
  final RiskLevel riskLevel;
  final String reason;
  final String appKey;
  final String appLabel;

  const GuardrailAssessment({
    required this.decision,
    required this.riskLevel,
    required this.reason,
    required this.appKey,
    required this.appLabel,
  });
}

/// Per-app guardrails + audit log for autonomous actions.
///
/// Builds on [SecurityAlertService.evaluateActionRisk]: low-risk actions
/// always proceed, high-risk ones (sending, paying, deleting, calling…)
/// consult the per-app policy — always ask by default, but the user can
/// grant an app standing "always allow" or set it to "always block".
/// Every evaluated action is written to a local audit log the user can
/// review and clear in Settings → Guardrails & Audit Log.
class GuardrailService extends ChangeNotifier {
  GuardrailService._();
  static final GuardrailService instance = GuardrailService._();

  static const _policiesKey = 'papyjarvis_guardrail_policies_v1';
  static const _auditKey = 'papyjarvis_audit_log_v1';
  static const _maxAuditEntries = 200;

  final Map<String, AppGuardrailMode> _policies = {};
  final List<AuditEntry> _auditLog = [];
  bool _initialized = false;

  Map<String, AppGuardrailMode> get policies => Map.unmodifiable(_policies);
  List<AuditEntry> get auditLog => List.unmodifiable(_auditLog);

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final prefs = await SharedPreferences.getInstance();

    final rawPolicies = prefs.getString(_policiesKey);
    if (rawPolicies != null && rawPolicies.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawPolicies);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            _policies['${entry.key}'] =
                AppGuardrailModeX.fromStorage(entry.value?.toString());
          }
        }
      } catch (_) {}
    }

    final rawAudit = prefs.getString(_auditKey);
    if (rawAudit != null && rawAudit.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawAudit);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              _auditLog.add(
                AuditEntry.fromJson(item.map((k, v) => MapEntry('$k', v))),
              );
            }
          }
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  /// The standing policy for an app key (package name preferred, else the
  /// display label the caller has). Defaults to [AppGuardrailMode.ask].
  AppGuardrailMode policyFor(String appKey) =>
      _policies[appKey] ?? AppGuardrailMode.ask;

  Future<void> setPolicy(String appKey, AppGuardrailMode mode) async {
    await init();
    if (mode == AppGuardrailMode.ask) {
      _policies.remove(appKey);
    } else {
      _policies[appKey] = mode;
    }
    await _persistPolicies();
    notifyListeners();
  }

  Future<void> removePolicy(String appKey) async {
    await init();
    _policies.remove(appKey);
    await _persistPolicies();
    notifyListeners();
  }

  /// Pure policy decision for [goal] (optionally scoped to an app).
  /// Does not write to the audit log — see [confirmIfNeeded] for that.
  GuardrailAssessment evaluate({
    required String goal,
    String? appKey,
    String? appLabel,
  }) {
    final key = (appKey != null && appKey.trim().isNotEmpty)
        ? appKey.trim()
        : (appLabel != null && appLabel.trim().isNotEmpty
            ? appLabel.trim()
            : 'unknown');
    final label = (appLabel != null && appLabel.trim().isNotEmpty)
        ? appLabel.trim()
        : key;

    final risk = SecurityAlertService.instance.evaluateActionRisk(goal);
    final policy = policyFor(key);

    final GuardrailDecision decision;
    final String reason;
    if (!risk.requiresConfirmation) {
      decision = GuardrailDecision.allow;
      reason = risk.reason;
    } else if (policy == AppGuardrailMode.block) {
      decision = GuardrailDecision.block;
      reason =
          'Blocked by your guardrail policy for $label. ${risk.reason}';
    } else if (policy == AppGuardrailMode.allow) {
      decision = GuardrailDecision.allow;
      reason =
          'Allowed by your standing guardrail policy for $label. ${risk.reason}';
    } else {
      decision = GuardrailDecision.confirm;
      reason = risk.reason;
    }

    return GuardrailAssessment(
      decision: decision,
      riskLevel: risk.riskLevel,
      reason: reason,
      appKey: key,
      appLabel: label,
    );
  }

  /// Evaluates [goal] and, when confirmation is required, asks the user in
  /// a dialog (Allow once / Always allow this app / Block this app / Cancel).
  /// Returns true only when the action may proceed. Every outcome is
  /// recorded in the audit log. When no dialog can be shown (no context),
  /// falls back to refusing high-risk actions — never silently allows them.
  Future<bool> confirmIfNeeded(
    BuildContext? context, {
    required String goal,
    String? appKey,
    String? appLabel,
  }) async {
    await init();
    final assessment = evaluate(goal: goal, appKey: appKey, appLabel: appLabel);

    if (assessment.decision == GuardrailDecision.allow) {
      await _record(assessment, goal);
      return true;
    }
    if (assessment.decision == GuardrailDecision.block) {
      await _record(assessment, goal);
      return false;
    }

    // decision == confirm
    if (context == null || !context.mounted) {
      await _record(assessment, goal);
      return false;
    }

    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.shield_outlined),
        title: Text('Confirm action in ${assessment.appLabel}'),
        content: Text(
          'PapyJarvis wants to run a high-risk action:\n\n'
          '"$goal"\n\n'
          '${assessment.reason}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('cancel'),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('block'),
            child: const Text('Block this app'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('allow_always'),
            child: const Text('Always allow'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('allow_once'),
            child: const Text('Allow once'),
          ),
        ],
      ),
    );

    switch (choice) {
      case 'allow_once':
        await _record(assessment, goal);
        return true;
      case 'allow_always':
        await setPolicy(assessment.appKey, AppGuardrailMode.allow);
        await _record(assessment, goal);
        return true;
      case 'block':
        await setPolicy(assessment.appKey, AppGuardrailMode.block);
        await _record(
          GuardrailAssessment(
            decision: GuardrailDecision.block,
            riskLevel: assessment.riskLevel,
            reason: 'Blocked by user at the confirmation prompt.',
            appKey: assessment.appKey,
            appLabel: assessment.appLabel,
          ),
          goal,
        );
        return false;
      default:
        await _record(
          GuardrailAssessment(
            decision: GuardrailDecision.block,
            riskLevel: assessment.riskLevel,
            reason: 'Cancelled by user at the confirmation prompt.',
            appKey: assessment.appKey,
            appLabel: assessment.appLabel,
          ),
          goal,
        );
        return false;
    }
  }

  Future<void> _record(GuardrailAssessment assessment, String goal) async {
    final entry = AuditEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      at: DateTime.now(),
      appKey: assessment.appKey,
      appLabel: assessment.appLabel,
      action: goal,
      decision: assessment.decision,
      reason: assessment.reason,
    );
    _auditLog.insert(0, entry);
    if (_auditLog.length > _maxAuditEntries) {
      _auditLog.removeRange(_maxAuditEntries, _auditLog.length);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _auditKey,
      jsonEncode(_auditLog.map((e) => e.toJson()).toList()),
    );
    notifyListeners();
  }

  Future<void> clearAuditLog() async {
    await init();
    _auditLog.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_auditKey);
    notifyListeners();
  }

  Future<void> _persistPolicies() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _policiesKey,
      jsonEncode(
        _policies.map((key, mode) => MapEntry(key, mode.storageValue)),
      ),
    );
  }
}
