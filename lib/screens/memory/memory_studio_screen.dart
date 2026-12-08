import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/conversational_memory_service.dart';
import '../../services/hermes_evolution_service.dart';

/// Memory Studio: see and edit everything PapyJarvis remembers.
///
/// - SOUL.md / USER.md / AGENT.md (the Hermes tri-partite context) can be
///   read, edited, saved and reset.
/// - Learned facts can be added, edited and deleted one by one.
/// - "Evolve context" re-synthesises the markdown files from facts,
///   routines and the current personality (the same Hermes loop the
///   voice command "self evolve" runs).
class MemoryStudioScreen extends StatefulWidget {
  const MemoryStudioScreen({super.key});

  @override
  State<MemoryStudioScreen> createState() => _MemoryStudioScreenState();
}

class _MemoryStudioScreenState extends State<MemoryStudioScreen> {
  final _hermes = HermesEvolutionService.instance;
  final _memory = ConversationalMemoryService.instance;
  final _factController = TextEditingController();

  final _soulController = TextEditingController();
  final _userController = TextEditingController();
  final _agentController = TextEditingController();

  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _factController.dispose();
    _soulController.dispose();
    _userController.dispose();
    _agentController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await _hermes.init();
    await _memory.init();
    if (!mounted) return;
    setState(() {
      _syncControllersFromHermes();
      _loaded = true;
    });
  }

  void _syncControllersFromHermes() {
    _soulController.text = _hermes.soulMd;
    _userController.text = _hermes.userMd;
    _agentController.text = _hermes.agentMd;
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Memory Studio')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListenableBuilder(
              listenable: _memory,
              builder: (context, _) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                  children: [
                    _sectionTitle(theme, 'Learned facts'),
                    _addFactRow(theme),
                    const SizedBox(height: 8),
                    if (_memory.facts.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'PapyJarvis has not learned any facts yet. '
                            'Say “remember that …” out loud, or add one above.',
                          ),
                        ),
                      )
                    else
                      for (final fact in _memory.facts)
                        Card(
                          child: ListTile(
                            leading: Icon(
                              Icons.psychology_outlined,
                              color: theme.colorScheme.primary,
                            ),
                            title: Text(fact.fact),
                            subtitle: Text(
                              '${fact.category} • ${DateFormat('MMM d, yyyy').format(fact.createdAt)}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Edit fact',
                                  icon: const Icon(Icons.edit_outlined, size: 20),
                                  onPressed: () => _editFact(fact),
                                ),
                                IconButton(
                                  tooltip: 'Delete fact',
                                  icon: const Icon(Icons.delete_outline, size: 20),
                                  color: theme.colorScheme.error,
                                  onPressed: () => _deleteFact(fact),
                                ),
                              ],
                            ),
                          ),
                        ),
                    const SizedBox(height: 28),
                    _sectionTitle(theme, 'Hermes context documents'),
                    _docEditor(
                      theme,
                      title: 'SOUL.md — identity & guardrails',
                      controller: _soulController,
                      onSave: () async {
                        await _hermes.updateSoul(_soulController.text);
                        _snack('SOUL.md saved.');
                      },
                      onReset: () async {
                        await _hermes.resetSoul();
                        setState(() => _soulController.text = _hermes.soulMd);
                        _snack('SOUL.md reset to default.');
                      },
                    ),
                    const SizedBox(height: 12),
                    _docEditor(
                      theme,
                      title: 'USER.md — operator profile & habits',
                      controller: _userController,
                      onSave: () async {
                        await _hermes.updateUser(_userController.text);
                        _snack('USER.md saved.');
                      },
                      onReset: () async {
                        await _hermes.resetUser();
                        setState(() => _userController.text = _hermes.userMd);
                        _snack('USER.md reset to default.');
                      },
                    ),
                    const SizedBox(height: 12),
                    _docEditor(
                      theme,
                      title: 'AGENT.md — protocols & tools',
                      controller: _agentController,
                      onSave: () async {
                        await _hermes.updateAgent(_agentController.text);
                        _snack('AGENT.md saved.');
                      },
                      onReset: () async {
                        await _hermes.resetAgent();
                        setState(() => _agentController.text = _hermes.agentMd);
                        _snack('AGENT.md reset to default.');
                      },
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: const Text('Evolve context now'),
                      onPressed: () async {
                        await _hermes.evolveContext();
                        if (!mounted) return;
                        setState(_syncControllersFromHermes);
                        _snack('Hermes context evolved from current memory.');
                      },
                    ),
                    const SizedBox(height: 28),
                    _sectionTitle(theme, 'Privacy'),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Everything above lives only on this device. Wiping it removes PapyJarvis’s learned facts, conversation history and Hermes documents — a fresh start.',
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              icon: Icon(
                                Icons.delete_forever_outlined,
                                color: theme.colorScheme.error,
                              ),
                              label: Text(
                                'Wipe all PapyJarvis memory',
                                style: TextStyle(color: theme.colorScheme.error),
                              ),
                              onPressed: _confirmWipeAll,
                            ),
                          ],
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

  Widget _addFactRow(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _factController,
                decoration: const InputDecoration(
                  labelText: 'Teach PapyJarvis a fact',
                  hintText: 'My daughter’s piano lesson is on Thursdays',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => _addFact(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _addFact,
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addFact() async {
    final text = _factController.text.trim();
    if (text.isEmpty) return;
    await _memory.addFact(text);
    _factController.clear();
    _snack('Fact saved.');
  }

  Future<void> _editFact(MemoryFact fact) async {
    final controller = TextEditingController(text: fact.fact);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit fact'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      await _memory.updateFact(fact.id, controller.text);
      _snack('Fact updated.');
    }
    controller.dispose();
  }

  Future<void> _deleteFact(MemoryFact fact) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this fact?'),
        content: Text('“${fact.fact}”\n\nPapyJarvis will no longer remember it.'),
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
      await _memory.deleteFact(fact.id);
      _snack('Fact deleted.');
    }
  }

  Widget _docEditor(
    ThemeData theme, {
    required String title,
    required TextEditingController controller,
    required Future<void> Function() onSave,
    required Future<void> Function() onReset,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              minLines: 6,
              maxLines: 12,
              style: const TextStyle(fontSize: 12.5),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Save'),
                  onPressed: onSave,
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Reset'),
                  onPressed: () => _confirmReset(title, onReset),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmReset(String title, Future<void> Function() onReset) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Reset $title?'),
        content: const Text('Your edits to this document will be replaced with the built-in default.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) await onReset();
  }

  Future<void> _confirmWipeAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Wipe all PapyJarvis memory?'),
        content: const Text(
          'This deletes every learned fact, the conversation history and resets SOUL.md, USER.md and AGENT.md. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Wipe everything'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _memory.wipeAll();
    await _hermes.resetAll();
    if (!mounted) return;
    setState(_syncControllersFromHermes);
    _snack('All PapyJarvis memory wiped.');
  }
}
