import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/guardrail_service.dart';
import '../../services/settings_service.dart';

/// Guardrails & Audit Log.
///
/// Review PapyJarvis's per-app policies for high-risk actions (send, pay,
/// call, delete…) and the on-device audit trail of every guarded decision.
/// Policies set here are honoured by the voice/action pipeline and by
/// [GuardrailService.confirmIfNeeded] dialogs.
class GuardrailsScreen extends StatefulWidget {
  const GuardrailsScreen({super.key});

  @override
  State<GuardrailsScreen> createState() => _GuardrailsScreenState();
}

class _GuardrailsScreenState extends State<GuardrailsScreen> {
  final _guardrails = GuardrailService.instance;
  final _settings = SettingsService.instance;

  @override
  void initState() {
    super.initState();
    _guardrails.init();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Guardrails & Audit Log'),
        actions: [
          IconButton(
            tooltip: 'Clear audit log',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: _confirmClearAudit,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([_guardrails, _settings]),
        builder: (context, _) {
          final policies = _guardrails.policies;
          final audit = _guardrails.auditLog;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
            children: [
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.shield_outlined),
                      title: const Text('Confirm risky actions'),
                      subtitle: const Text(
                        'When off, PapyJarvis still blocks apps you set to “Always block”, but no longer asks first for send/pay/delete/call actions.',
                      ),
                      value: _settings.confirmRiskyActions,
                      onChanged: (v) =>
                          _settings.setConfirmRiskyActions(v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: _sectionTitle(theme, 'Per-app policies')),
                  TextButton.icon(
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add policy'),
                    onPressed: _showAddPolicyDialog,
                  ),
                ],
              ),
              if (policies.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No standing policies yet — the default applies everywhere: PapyJarvis asks before every high-risk action. '
                      'Grant standing trust (“Always allow”) or set a hard block (“Always block”) for specific apps or package names.',
                    ),
                  ),
                )
              else
                for (final entry in policies.entries)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        entry.value == AppGuardrailMode.block
                            ? Icons.block_rounded
                            : entry.value == AppGuardrailMode.allow
                                ? Icons.verified_user_outlined
                                : Icons.help_outline,
                        color: entry.value == AppGuardrailMode.block
                            ? theme.colorScheme.error
                            : theme.colorScheme.primary,
                      ),
                      title: Text(entry.key),
                      subtitle: Text(entry.value.label),
                      trailing: IconButton(
                        tooltip: 'Remove policy (back to “ask every time”)',
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () => _guardrails.removePolicy(entry.key),
                      ),
                      onTap: () => _showPolicyDialog(entry.key, entry.value),
                    ),
                  ),
              const SizedBox(height: 20),
              _sectionTitle(theme, 'Audit log (${audit.length})'),
              if (audit.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Nothing audited yet. Guarded actions — allowed after confirmation, blocked, or cancelled — will appear here.',
                    ),
                  ),
                )
              else
                for (final entry in audit)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        entry.decision == GuardrailDecision.block
                            ? Icons.block_rounded
                            : entry.decision == GuardrailDecision.confirm
                                ? Icons.help_outline
                                : Icons.check_circle_outline,
                        color: entry.decision == GuardrailDecision.block
                            ? theme.colorScheme.error
                            : entry.decision == GuardrailDecision.confirm
                                ? theme.colorScheme.primary
                                : Colors.green,
                      ),
                      title: Text(
                        entry.action,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${entry.appLabel} • ${DateFormat('MMM d, h:mm a').format(entry.at)}\n${entry.reason}',
                      ),
                      trailing: Chip(
                        label: Text(entry.decision.name.toUpperCase()),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
            color: theme.colorScheme.primary,
          ),
        ),
      );

  Future<void> _showPolicyDialog(String appKey, AppGuardrailMode current) async {
    var selected = current;
    final result = await showDialog<AppGuardrailMode>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Policy for $appKey'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final mode in AppGuardrailMode.values)
                ListTile(
                  leading: Icon(
                    selected == mode
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                  ),
                  title: Text(mode.label),
                  selected: selected == mode,
                  onTap: () => setDialogState(() => selected = mode),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(selected),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      await _guardrails.setPolicy(appKey, result);
    }
  }

  Future<void> _showAddPolicyDialog() async {
    final controller = TextEditingController();
    var selected = AppGuardrailMode.allow;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Add app policy'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'App label or package name',
                  hintText: 'WhatsApp or com.whatsapp',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              for (final mode in AppGuardrailMode.values)
                ListTile(
                  leading: Icon(
                    selected == mode
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                  ),
                  title: Text(mode.label),
                  selected: selected == mode,
                  onTap: () => setDialogState(() => selected = mode),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim().isNotEmpty),
              child: const Text('Save policy'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await _guardrails.setPolicy(controller.text.trim(), selected);
    }
    controller.dispose();
  }

  Future<void> _confirmClearAudit() async {
    if (_guardrails.auditLog.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear audit log?'),
        content: const Text(
          'The recorded guardrail decisions on this device will be deleted. Per-app policies are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _guardrails.clearAuditLog();
    }
  }
}
