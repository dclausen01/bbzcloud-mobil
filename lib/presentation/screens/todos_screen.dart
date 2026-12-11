/// BBZ Cloud Mobile - Aufgaben
///
/// Offene Aufgaben oben, erledigte zusammengeklappt darunter. Ordner als
/// Chips, Sortierung im Menü. Antippen bearbeitet, nach rechts wischen
/// hakt ab, nach links wischen löscht (mit „Rückgängig“). In der eigenen
/// Reihenfolge lassen sich offene Aufgaben am Griff verschieben.
library;

import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/core/utils/date_labels.dart';
import 'package:bbzcloud_mobil/data/models/todo.dart';
import 'package:bbzcloud_mobil/presentation/providers/todo_provider.dart';
import 'package:bbzcloud_mobil/presentation/widgets/todo_editor_sheet.dart';
import 'package:bbzcloud_mobil/services/reminder_service.dart';

enum _Menu { newFolder, deleteFolder, clearCompleted }

class TodosScreen extends ConsumerStatefulWidget {
  const TodosScreen({super.key});

  @override
  ConsumerState<TodosScreen> createState() => _TodosScreenState();
}

class _TodosScreenState extends ConsumerState<TodosScreen> {
  // Eigener Messenger: Meldungen erscheinen über dem Knopf „Aufgabe“
  // statt verdeckt unter der äußeren Navigationsleiste.
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  bool _showCompleted = false;

  TodoNotifier get _notifier => ref.read(todoProvider.notifier);

  void _snack(String text, {SnackBarAction? action}) {
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Future<void> _checkReminderPermission(DateTime? reminderAt) async {
    if (reminderAt == null || !reminderAt.isAfter(DateTime.now())) return;
    final reminders = ReminderService.instance;
    if (!reminders.available) return;
    if (!await reminders.ensurePermission() && mounted) {
      _snack(
        'Benachrichtigungen sind ausgeschaltet. Erlaube sie in den '
        'Systemeinstellungen, damit die Erinnerung erscheint.',
      );
    }
  }

  Future<void> _add() async {
    final state = ref.read(todoProvider);
    final result = await showTodoEditor(
      context,
      folders: state.folders,
      folder: state.selectedFolder,
    );
    if (result == null || result.delete) return;
    await _notifier.addTodo(
      result.text,
      priority: result.priority,
      dueDate: result.dueDate,
      reminderAt: result.reminderAt,
      folder: result.folder,
    );
    await _checkReminderPermission(result.reminderAt);
  }

  Future<void> _edit(Todo todo) async {
    final state = ref.read(todoProvider);
    final result = await showTodoEditor(
      context,
      todo: todo,
      folders: state.folders,
      folder: state.selectedFolder,
    );
    if (result == null) return;
    if (result.delete) {
      await _delete(todo);
      return;
    }
    await _notifier.updateTodo(
      todo.copyWith(
        text: result.text,
        priority: result.priority,
        dueDate: result.dueDate,
        clearDueDate: result.dueDate == null,
        reminderAt: result.reminderAt,
        clearReminder: result.reminderAt == null,
        folder: result.folder,
      ),
    );
    if (result.reminderAt != todo.reminderAt) {
      await _checkReminderPermission(result.reminderAt);
    }
    if (mounted && result.folder != todo.folder) {
      _snack('Verschoben nach „${result.folder}“');
    }
  }

  Future<void> _delete(Todo todo) async {
    final deleted = await _notifier.deleteTodo(todo.id);
    if (deleted == null || !mounted) return;
    _snack(
      'Aufgabe gelöscht',
      action: SnackBarAction(
        label: 'Rückgängig',
        onPressed: () => _notifier.restoreTodo(deleted),
      ),
    );
  }

  void _toggle(Todo todo) {
    HapticFeedback.selectionClick();
    _notifier.toggleTodo(todo.id);
    if (!todo.completed) {
      _snack(
        'Erledigt',
        action: SnackBarAction(
          label: 'Rückgängig',
          onPressed: () => _notifier.toggleTodo(todo.id),
        ),
      );
    }
  }

  /// [newIndex] ist schon um das entfernte Element bereinigt
  /// (`onReorderItem`).
  void _reorder(List<Todo> open, int oldIndex, int newIndex) {
    final ids = open.map((t) => t.id).toList();
    ids.insert(newIndex, ids.removeAt(oldIndex));
    _notifier.reorderVisible(ids);
  }

  Future<void> _newFolder() async {
    final folders = ref.read(todoProvider).folders;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _FolderNameDialog(existing: folders),
    );
    if (name == null) return;
    final error = await _notifier.addFolder(name);
    if (error != null && mounted) _snack(error);
  }

  Future<void> _deleteFolder() async {
    final state = ref.read(todoProvider);
    final folder = state.selectedFolder;
    if (folder == kDefaultTodoFolder) return;
    final count = state.todos.where((t) => t.folder == folder).length;
    final ok = await _confirm(
      title: 'Ordner „$folder“ löschen?',
      body: count == 0
          ? 'Der Ordner ist leer.'
          : count == 1
          ? 'Die Aufgabe darin kommt in den Ordner „$kDefaultTodoFolder“.'
          : 'Die $count Aufgaben darin kommen in den Ordner '
                '„$kDefaultTodoFolder“.',
      action: 'Löschen',
    );
    if (ok) await _notifier.deleteFolder(folder);
  }

  Future<void> _clearCompleted() async {
    final count = ref.read(completedTodosProvider).length;
    if (count == 0) return;
    final ok = await _confirm(
      title: 'Erledigte Aufgaben löschen?',
      body: count == 1
          ? 'Eine erledigte Aufgabe wird gelöscht.'
          : '$count erledigte Aufgaben werden gelöscht.',
      action: 'Löschen',
    );
    if (!ok) return;
    await _notifier.clearCompleted();
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(todoProvider);
    final open = ref.watch(openTodosProvider);
    final done = ref.watch(completedTodosProvider);
    final manual = state.sortOrder == TodoSortOrder.manual;
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();

    final openCounts = <String, int>{};
    for (final t in state.todos) {
      if (!t.completed) openCounts[t.folder] = (openCounts[t.folder] ?? 0) + 1;
    }

    Widget item(Todo todo, int index) => _SwipeTodo(
      key: ValueKey(todo.id),
      todo: todo,
      onToggle: () => _toggle(todo),
      onDelete: () => _delete(todo),
      child: _TodoTile(
        todo: todo,
        now: now,
        dragIndex: manual && !todo.completed ? index : null,
        onToggle: () => _toggle(todo),
        onTap: () => _edit(todo),
      ),
    );

    return ScaffoldMessenger(
      key: _messenger,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Aufgaben'),
          actions: [
            PopupMenuButton<TodoSortOrder>(
              icon: const Icon(Icons.swap_vert),
              tooltip: 'Sortieren',
              onSelected: _notifier.setSortOrder,
              itemBuilder: (_) => [
                for (final o in TodoSortOrder.values)
                  CheckedPopupMenuItem(
                    value: o,
                    checked: o == state.sortOrder,
                    child: Text(o.displayName),
                  ),
              ],
            ),
            PopupMenuButton<_Menu>(
              tooltip: 'Weitere Optionen',
              onSelected: (m) => switch (m) {
                _Menu.newFolder => _newFolder(),
                _Menu.deleteFolder => _deleteFolder(),
                _Menu.clearCompleted => _clearCompleted(),
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: _Menu.newFolder,
                  child: ListTile(
                    leading: Icon(Icons.create_new_folder_outlined),
                    title: Text('Neuer Ordner'),
                  ),
                ),
                if (state.selectedFolder != kDefaultTodoFolder)
                  PopupMenuItem(
                    value: _Menu.deleteFolder,
                    child: ListTile(
                      leading: const Icon(Icons.folder_delete_outlined),
                      title: Text('„${state.selectedFolder}“ löschen'),
                    ),
                  ),
                PopupMenuItem(
                  value: _Menu.clearCompleted,
                  enabled: done.isNotEmpty,
                  child: const ListTile(
                    leading: Icon(Icons.playlist_remove),
                    title: Text('Erledigte löschen'),
                  ),
                ),
              ],
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _add,
          icon: const Icon(Icons.add),
          label: const Text('Aufgabe'),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: Column(
              children: [
                _FolderBar(
                  folders: state.folders,
                  selected: state.selectedFolder,
                  openCounts: openCounts,
                  onSelect: _notifier.selectFolder,
                  onAdd: _newFolder,
                ),
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      if (open.isEmpty)
                        SliverToBoxAdapter(
                          child: _EmptyState(allDone: done.isNotEmpty),
                        ),
                      SliverReorderableList(
                        itemCount: open.length,
                        onReorderItem: (a, b) => _reorder(open, a, b),
                        proxyDecorator: (child, index, animation) =>
                            AnimatedBuilder(
                              animation: animation,
                              builder: (context, child) => Material(
                                elevation: lerpDouble(
                                  0,
                                  6,
                                  Curves.easeInOut.transform(animation.value),
                                )!,
                                color: scheme.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(12),
                                child: child,
                              ),
                              child: child,
                            ),
                        itemBuilder: (context, i) => item(open[i], i),
                      ),
                      if (done.isNotEmpty)
                        SliverToBoxAdapter(
                          child: _CompletedHeader(
                            count: done.length,
                            expanded: _showCompleted,
                            onTap: () => setState(
                              () => _showCompleted = !_showCompleted,
                            ),
                          ),
                        ),
                      if (_showCompleted)
                        SliverList.builder(
                          itemCount: done.length,
                          itemBuilder: (context, i) => item(done[i], i),
                        ),
                      // Platz für den Knopf „Aufgabe“.
                      const SliverPadding(padding: EdgeInsets.only(bottom: 96)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FolderBar extends StatelessWidget {
  const _FolderBar({
    required this.folders,
    required this.selected,
    required this.openCounts,
    required this.onSelect,
    required this.onAdd,
  });

  final List<String> folders;
  final String selected;
  final Map<String, int> openCounts;
  final ValueChanged<String> onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          for (final f in folders)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(
                  (openCounts[f] ?? 0) > 0 ? '$f  ${openCounts[f]}' : f,
                ),
                selected: f == selected,
                onSelected: (_) => onSelect(f),
              ),
            ),
          ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: const Text('Ordner'),
            tooltip: 'Neuer Ordner',
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}

/// Wischen: nach rechts abhaken, nach links löschen.
class _SwipeTodo extends StatelessWidget {
  const _SwipeTodo({
    super.key,
    required this.todo,
    required this.onToggle,
    required this.onDelete,
    required this.child,
  });

  final Todo todo;
  final VoidCallback onToggle;
  final VoidCallback onDelete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget background(
      AlignmentGeometry alignment,
      Color color,
      Color onColor,
      IconData icon,
      String label,
    ) => Container(
      color: color,
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: onColor),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(color: onColor)),
        ],
      ),
    );

    return Dismissible(
      key: ValueKey('swipe-${todo.id}'),
      background: background(
        Alignment.centerLeft,
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
        todo.completed ? Icons.undo : Icons.check,
        todo.completed ? 'Wieder offen' : 'Erledigt',
      ),
      secondaryBackground: background(
        Alignment.centerRight,
        scheme.errorContainer,
        scheme.onErrorContainer,
        Icons.delete_outline,
        'Löschen',
      ),
      onDismissed: (direction) =>
          direction == DismissDirection.startToEnd ? onToggle() : onDelete(),
      child: child,
    );
  }
}

class _TodoTile extends StatelessWidget {
  const _TodoTile({
    required this.todo,
    required this.now,
    required this.dragIndex,
    required this.onToggle,
    required this.onTap,
  });

  final Todo todo;
  final DateTime now;

  /// Index für den Griff zum Verschieben, null = nicht verschiebbar.
  final int? dragIndex;
  final VoidCallback onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final overdue = todo.isOverdueAt(now);
    final dueToday = todo.isDueTodayAt(now);

    final meta = <Widget>[
      if (!todo.completed &&
          (todo.priority == TodoPriority.urgent ||
              todo.priority == TodoPriority.high))
        _Meta(
          icon: Icons.flag,
          color: todo.priority.color,
          text: todo.priority.displayName,
        ),
      if (todo.dueDate != null)
        _Meta(
          icon: overdue ? Icons.event_busy : Icons.event,
          color: overdue
              ? scheme.error
              : dueToday
              ? scheme.tertiary
              : null,
          text: overdue
              ? 'Überfällig · ${formatDayLabel(todo.dueDate!, now)}'
              : formatDayLabel(todo.dueDate!, now),
        ),
      if (todo.reminderAt != null && !todo.completed)
        _Meta(
          icon: todo.hasPendingReminderAt(now)
              ? Icons.notifications_active_outlined
              : Icons.notifications_off_outlined,
          text: formatDayTimeLabel(todo.reminderAt!, now),
        ),
    ];

    return ListTile(
      contentPadding: EdgeInsets.only(
        left: 8,
        right: dragIndex != null ? 0 : 16,
      ),
      leading: Checkbox(
        value: todo.completed,
        shape: const CircleBorder(),
        side: BorderSide(
          color: todo.completed ? scheme.outline : todo.priority.color,
          width: 2,
        ),
        onChanged: (_) => onToggle(),
        semanticLabel: todo.completed
            ? 'Wieder öffnen'
            : 'Als erledigt markieren',
      ),
      title: Text(
        todo.text,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: todo.completed
            ? TextStyle(
                decoration: TextDecoration.lineThrough,
                color: scheme.onSurfaceVariant,
              )
            : null,
      ),
      subtitle: meta.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(spacing: 12, runSpacing: 4, children: meta),
            ),
      trailing: dragIndex == null
          ? null
          : ReorderableDragStartListener(
              index: dragIndex!,
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Icon(Icons.drag_indicator, semanticLabel: 'Verschieben'),
              ),
            ),
      onTap: onTap,
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color ?? theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: c),
        const SizedBox(width: 4),
        Text(text, style: theme.textTheme.bodySmall?.copyWith(color: c)),
      ],
    );
  }
}

class _CompletedHeader extends StatelessWidget {
  const _CompletedHeader({
    required this.count,
    required this.expanded,
    required this.onTap,
  });

  final int count;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
        child: Row(
          children: [
            Text(
              'Erledigt ($count)',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            AnimatedRotation(
              turns: expanded ? 0.5 : 0,
              duration: const Duration(milliseconds: 200),
              child: Icon(
                Icons.expand_more,
                color: theme.colorScheme.onSurfaceVariant,
                semanticLabel: expanded ? 'Zuklappen' : 'Aufklappen',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.allDone});

  final bool allDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 48, 32, 24),
      child: Column(
        children: [
          Icon(
            allDone ? Icons.task_alt : Icons.checklist,
            size: 56,
            color: scheme.primary.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 16),
          Text(
            allDone ? 'Alles erledigt' : 'Noch keine Aufgaben',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Tippe auf „Aufgabe“, um eine neue anzulegen.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _FolderNameDialog extends StatefulWidget {
  const _FolderNameDialog({required this.existing});

  final List<String> existing;

  @override
  State<_FolderNameDialog> createState() => _FolderNameDialogState();
}

class _FolderNameDialogState extends State<_FolderNameDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final error = validateFolderName(_controller.text, widget.existing);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Neuer Ordner'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: kMaxFolderNameLength,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        decoration: InputDecoration(labelText: 'Name', errorText: _error),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Anlegen')),
      ],
    );
  }
}
