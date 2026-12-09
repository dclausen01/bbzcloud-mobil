/// BBZ Cloud Mobile - Aufgabe anlegen oder bearbeiten
///
/// Wird als Bottom Sheet gezeigt und gibt ein [TodoEditResult] zurück
/// (oder null bei „Abbrechen“).
library;

import 'package:flutter/material.dart';

import 'package:bbzcloud_mobil/core/utils/date_labels.dart';
import 'package:bbzcloud_mobil/data/models/todo.dart';

class TodoEditResult {
  const TodoEditResult({
    required this.text,
    required this.priority,
    required this.dueDate,
    required this.reminderAt,
    required this.folder,
  }) : delete = false;

  const TodoEditResult.delete()
      : text = '',
        priority = TodoPriority.normal,
        dueDate = null,
        reminderAt = null,
        folder = '',
        delete = true;

  final String text;
  final TodoPriority priority;
  final DateTime? dueDate;
  final DateTime? reminderAt;
  final String folder;
  final bool delete;
}

/// Zeigt den Editor. [todo] null = neue Aufgabe in [folder].
Future<TodoEditResult?> showTodoEditor(
  BuildContext context, {
  Todo? todo,
  required List<String> folders,
  required String folder,
}) {
  return showModalBottomSheet<TodoEditResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) =>
        TodoEditorSheet(todo: todo, folders: folders, folder: folder),
  );
}

class TodoEditorSheet extends StatefulWidget {
  const TodoEditorSheet({
    super.key,
    this.todo,
    required this.folders,
    required this.folder,
    this.clock = DateTime.now,
  });

  final Todo? todo;
  final List<String> folders;
  final String folder;
  final DateTime Function() clock;

  @override
  State<TodoEditorSheet> createState() => _TodoEditorSheetState();
}

class _TodoEditorSheetState extends State<TodoEditorSheet> {
  late final TextEditingController _text =
      TextEditingController(text: widget.todo?.text ?? '');
  late TodoPriority _priority = widget.todo?.priority ?? TodoPriority.normal;
  late DateTime? _due = widget.todo?.dueDate;
  late DateTime? _reminder = widget.todo?.reminderAt;
  late String _folder = widget.folders.contains(widget.todo?.folder)
      ? widget.todo!.folder
      : widget.folder;

  bool get _isNew => widget.todo == null;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  DateTime get _today {
    final n = widget.clock();
    return DateTime(n.year, n.month, n.day);
  }

  void _save() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    Navigator.pop(
      context,
      TodoEditResult(
        text: text,
        priority: _priority,
        dueDate: _due,
        reminderAt: _reminder,
        folder: _folder,
      ),
    );
  }

  Future<void> _pickDue() async {
    final today = _today;
    var first = today.subtract(const Duration(days: 365));
    if (_due != null && _due!.isBefore(first)) first = _due!;
    final date = await showDatePicker(
      context: context,
      initialDate: _due ?? today,
      firstDate: first,
      lastDate: today.add(const Duration(days: 365 * 5)),
      helpText: 'Fällig am',
    );
    if (date != null && mounted) setState(() => _due = date);
  }

  Future<void> _pickReminder() async {
    final today = _today;
    final now = widget.clock();
    var initialDay = _reminder ?? _due ?? today;
    if (initialDay.isBefore(today)) initialDay = today;
    final date = await showDatePicker(
      context: context,
      initialDate: initialDay,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365 * 5)),
      helpText: 'Erinnern am',
    );
    if (date == null || !mounted) return;

    // Vorschlag: bisherige Uhrzeit, heute die nächste volle Stunde, sonst 8 Uhr.
    final TimeOfDay suggested;
    if (_reminder != null) {
      suggested = TimeOfDay.fromDateTime(_reminder!);
    } else if (isSameDay(date, now)) {
      suggested = TimeOfDay(hour: (now.hour + 1).clamp(0, 23), minute: 0);
    } else {
      suggested = const TimeOfDay(hour: 8, minute: 0);
    }
    final time = await showTimePicker(
      context: context,
      initialTime: suggested,
      helpText: 'Uhrzeit der Erinnerung',
    );
    if (time == null || !mounted) return;
    setState(() {
      _reminder =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = widget.clock();
    final today = _today;
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final dueIsQuick = isSameDay(_due, today) || isSameDay(_due, tomorrow);
    final reminderPast = _reminder != null && !_reminder!.isAfter(now);

    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            text,
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isNew ? 'Neue Aufgabe' : 'Aufgabe bearbeiten',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _text,
              autofocus: _isNew,
              minLines: 1,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              decoration: const InputDecoration(hintText: 'Was ist zu tun?'),
            ),
            const SizedBox(height: 20),
            label('Priorität'),
            SegmentedButton<TodoPriority>(
              showSelectedIcon: false,
              segments: [
                for (final p in TodoPriority.values)
                  ButtonSegment(
                    value: p,
                    label: Text(p.displayName, maxLines: 1, softWrap: false),
                  ),
              ],
              selected: {_priority},
              onSelectionChanged: (s) => setState(() => _priority = s.first),
            ),
            const SizedBox(height: 20),
            label('Fällig'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Heute'),
                  selected: isSameDay(_due, today),
                  onSelected: (on) => setState(() => _due = on ? today : null),
                ),
                ChoiceChip(
                  label: const Text('Morgen'),
                  selected: isSameDay(_due, tomorrow),
                  onSelected: (on) =>
                      setState(() => _due = on ? tomorrow : null),
                ),
                if (_due != null && !dueIsQuick)
                  InputChip(
                    avatar: const Icon(Icons.event, size: 18),
                    label: Text(formatDayLabel(_due!, now)),
                    onPressed: _pickDue,
                    onDeleted: () => setState(() => _due = null),
                    deleteButtonTooltipMessage: 'Fälligkeit entfernen',
                  )
                else
                  ActionChip(
                    avatar: const Icon(Icons.event, size: 18),
                    label: const Text('Datum …'),
                    onPressed: _pickDue,
                  ),
              ],
            ),
            const SizedBox(height: 20),
            label('Erinnerung'),
            Align(
              alignment: Alignment.centerLeft,
              child: _reminder != null
                  ? InputChip(
                      avatar: Icon(
                        Icons.notifications_active_outlined,
                        size: 18,
                        color: reminderPast ? scheme.error : null,
                      ),
                      label: Text(formatDayTimeLabel(_reminder!, now)),
                      onPressed: _pickReminder,
                      onDeleted: () => setState(() => _reminder = null),
                      deleteButtonTooltipMessage: 'Erinnerung entfernen',
                    )
                  : ActionChip(
                      avatar: const Icon(Icons.notifications_none, size: 18),
                      label: const Text('Erinnern …'),
                      onPressed: _pickReminder,
                    ),
            ),
            if (reminderPast)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Dieser Zeitpunkt ist vorbei, es kommt keine '
                  'Benachrichtigung mehr.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ),
            if (widget.folders.length > 1) ...[
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                initialValue: _folder,
                decoration: const InputDecoration(
                  labelText: 'Ordner',
                  prefixIcon: Icon(Icons.folder_outlined),
                ),
                items: [
                  for (final f in widget.folders)
                    DropdownMenuItem(value: f, child: Text(f)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _folder = v);
                },
              ),
            ],
            const SizedBox(height: 24),
            Row(
              children: [
                if (!_isNew)
                  TextButton.icon(
                    onPressed: () =>
                        Navigator.pop(context, const TodoEditResult.delete()),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Löschen'),
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.error,
                    ),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Abbrechen'),
                ),
                const SizedBox(width: 8),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _text,
                  builder: (context, value, _) => FilledButton(
                    onPressed: value.text.trim().isEmpty ? null : _save,
                    child: Text(_isNew ? 'Hinzufügen' : 'Speichern'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
