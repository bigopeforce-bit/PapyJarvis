import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/workflow_service.dart';

/// Visual builder for PapyJarvis routines (workflows).
///
/// Routines set volume, brightness and torch, and run when the user says
/// one of their trigger phrases. They can be exported as a portable
/// PapyJarvis skill pack (copied to the clipboard as JSON), shared with
/// anyone, and imported back on another phone.
class RoutineBuilderScreen extends StatefulWidget {
  const RoutineBuilderScreen({super.key});

  @override
  State<RoutineBuilderScreen> createState() => _RoutineBuilderScreenState();
}

class _RoutineBuilderScreenState extends State<RoutineBuilderScreen> {
  final _service = WorkflowService.instance;

  @override
  void initState() {
    super.initState();
    _service.init();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Routine Builder'),
        actions: [
          IconButton(
            tooltip: 'Import skill pack',
            icon: const Icon(Icons.download_rounded),
            onPressed: _showImportDialog,
          ),
          IconButton(
            tooltip: 'Export skill pack (copy JSON)',
            icon: const Icon(Icons.content_copy_rounded),
            onPressed: _exportPack,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('New routine'),
        onPressed: () => _openEditor(),
      ),
      body: ListenableBuilder(
        listenable: _service,
        builder: (context, _) {
          final workflows = _service.workflows;
          if (workflows.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No routines yet.\nTap “New routine” to build one — for example a “Morning” routine that raises brightness and volume when you say “good morning”.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    '${workflows.length} routines active. Say a trigger phrase like '
                    '“${workflows.first.triggerKeywords.isEmpty ? 'study mode' : workflows.first.triggerKeywords.first}” '
                    'and PapyJarvis runs it. Use the ⤓/⧉ actions to swap skill packs with other PapyJarvis users.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (final workflow in workflows) ...[
                _routineCard(workflow),
                const SizedBox(height: 10),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _routineCard(PapyJarvisWorkflow workflow) {
    final theme = Theme.of(context);
    final details = <String>[
      if (workflow.volume != null)
        'Volume ${(workflow.volume! * 100).round()}%',
      if (workflow.brightness != null)
        'Brightness ${(workflow.brightness! * 100).round()}%',
      if (workflow.torch != null) workflow.torch! ? 'Torch on' : 'Torch off',
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.alt_route_rounded, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    workflow.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Run now',
                  icon: const Icon(Icons.play_arrow_rounded),
                  onPressed: () => _runNow(workflow),
                ),
                IconButton(
                  tooltip: 'Edit',
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: () => _openEditor(workflow),
                ),
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline, size: 20),
                  color: theme.colorScheme.error,
                  onPressed: () => _confirmDelete(workflow),
                ),
              ],
            ),
            if (workflow.description.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(workflow.description,
                  style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 8),
            Text(
              'Say: ${workflow.triggerKeywords.isEmpty ? '—' : workflow.triggerKeywords.map((k) => '“$k”').join(', ')}',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.primary),
            ),
            if (details.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(details.join(' • '),
                    style: theme.textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _runNow(PapyJarvisWorkflow workflow) async {
    await _service.executeWorkflow(workflow);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          workflow.spokenConfirmation.isNotEmpty
              ? workflow.spokenConfirmation
              : '${workflow.name} running.',
        ),
      ),
    );
  }

  Future<void> _confirmDelete(PapyJarvisWorkflow workflow) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete “${workflow.name}”?'),
        content: const Text(
          'This routine will be removed. You can re-add it any time, or import it again from a skill pack.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _service.deleteWorkflow(workflow.id);
    }
  }

  Future<void> _exportPack() async {
    await _service.init();
    await Clipboard.setData(
      ClipboardData(text: _service.exportSkillPackJson()),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Skill pack copied to clipboard as JSON — paste it anywhere to share this PapyJarvis setup.',
        ),
      ),
    );
  }

  Future<void> _showImportDialog() async {
    final controller = TextEditingController();
    final imported = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Import skill pack'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: controller,
            maxLines: 8,
            decoration: const InputDecoration(
              labelText: 'Paste PapyJarvis skill-pack JSON',
              hintText: '{"format": "papyjarvis_skill_pack", ...}',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                final count =
                    await _service.importSkillPackJson(controller.text);
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop(true);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Imported $count routine(s).'),
                    ),
                  );
                }
              } catch (e) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(content: Text('Import failed: $e')),
                  );
                }
              }
            },
            child: const Text('Import'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (imported == true && mounted) setState(() {});
  }

  Future<void> _openEditor([PapyJarvisWorkflow? existing]) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _RoutineEditorScreen(existing: existing),
      ),
    );
  }
}

/// Create/edit form for a single routine.
class _RoutineEditorScreen extends StatefulWidget {
  final PapyJarvisWorkflow? existing;
  const _RoutineEditorScreen({this.existing});

  @override
  State<_RoutineEditorScreen> createState() => _RoutineEditorScreenState();
}

class _RoutineEditorScreenState extends State<_RoutineEditorScreen> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _triggersController = TextEditingController();
  final _confirmationController = TextEditingController();

  bool _useVolume = false;
  double _volumePercent = 50;
  bool _useBrightness = false;
  double _brightnessPercent = 50;
  String _torchMode = 'unchanged'; // unchanged | on | off

  @override
  void initState() {
    super.initState();
    final w = widget.existing;
    if (w != null) {
      _nameController.text = w.name;
      _descriptionController.text = w.description;
      _triggersController.text = w.triggerKeywords.join(', ');
      _confirmationController.text = w.spokenConfirmation;
      _useVolume = w.volume != null;
      _volumePercent = (w.volume ?? 0.5) * 100;
      _useBrightness = w.brightness != null;
      _brightnessPercent = (w.brightness ?? 0.5) * 100;
      _torchMode = w.torch == null ? 'unchanged' : (w.torch! ? 'on' : 'off');
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _triggersController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit routine' : 'New routine'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              labelText: 'Routine name',
              hintText: 'Morning Protocol',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descriptionController,
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _triggersController,
            decoration: const InputDecoration(
              labelText: 'Trigger phrases (comma-separated)',
              hintText: 'good morning, morning mode',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirmationController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Spoken confirmation (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Set volume'),
            subtitle: _useVolume
                ? Text('${_volumePercent.round()}%')
                : const Text('Leave volume unchanged'),
            value: _useVolume,
            onChanged: (v) => setState(() => _useVolume = v),
          ),
          if (_useVolume)
            Slider(
              value: _volumePercent,
              min: 0,
              max: 100,
              divisions: 20,
              label: '${_volumePercent.round()}%',
              onChanged: (v) => setState(() => _volumePercent = v),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Set brightness'),
            subtitle: _useBrightness
                ? Text('${_brightnessPercent.round()}%')
                : const Text('Leave brightness unchanged'),
            value: _useBrightness,
            onChanged: (v) => setState(() => _useBrightness = v),
          ),
          if (_useBrightness)
            Slider(
              value: _brightnessPercent,
              min: 0,
              max: 100,
              divisions: 20,
              label: '${_brightnessPercent.round()}%',
              onChanged: (v) => setState(() => _brightnessPercent = v),
            ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _torchMode,
            decoration: const InputDecoration(
              labelText: 'Flashlight / torch',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(value: 'unchanged', child: Text('Leave unchanged')),
              DropdownMenuItem(value: 'on', child: Text('Turn on')),
              DropdownMenuItem(value: 'off', child: Text('Turn off')),
            ],
            onChanged: (v) => setState(() => _torchMode = v ?? 'unchanged'),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            icon: const Icon(Icons.save_outlined),
            label: const Text('Save routine'),
            onPressed: _save,
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final triggers = _triggersController.text
        .split(',')
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty)
        .toList();
    if (name.isEmpty || triggers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Give the routine a name and at least one trigger phrase.'),
        ),
      );
      return;
    }

    final workflow = PapyJarvisWorkflow(
      id: widget.existing?.id ??
          'custom_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      triggerKeywords: triggers,
      description: _descriptionController.text.trim(),
      volume: _useVolume ? (_volumePercent / 100).clamp(0.0, 1.0) : null,
      brightness:
          _useBrightness ? (_brightnessPercent / 100).clamp(0.0, 1.0) : null,
      torch: _torchMode == 'on'
          ? true
          : _torchMode == 'off'
              ? false
              : null,
      spokenConfirmation: _confirmationController.text.trim(),
    );

    await WorkflowService.instance.learnWorkflow(workflow);
    if (mounted) Navigator.of(context).pop();
  }
}
