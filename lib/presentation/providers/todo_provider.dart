/// BBZ Cloud Mobile - Aufgaben (Zustand)
///
/// Die Aufgaben liegen als JSON in SharedPreferences. Jede Änderung wartet
/// erst auf das Laden: Sonst überschreibt der geladene Stand eine Aufgabe,
/// die direkt nach dem Start angelegt wurde. Danach ändern sich die Daten
/// sofort (ohne `await`), denn Ziehen und Wegwischen in Listen brauchen den
/// neuen Stand im selben Frame.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bbzcloud_mobil/core/utils/app_logger.dart';
import 'package:bbzcloud_mobil/data/models/todo.dart';
import 'package:bbzcloud_mobil/services/reminder_service.dart';

const String kTodoStorageKey = 'bbzcloud_todos';

class TodoNotifier extends StateNotifier<TodoState> {
  TodoNotifier({TodoReminderScheduler? reminders, DateTime Function()? clock})
      : _reminders = reminders ?? ReminderService.instance,
        _clock = clock ?? DateTime.now,
        super(TodoState.initial()) {
    _loaded = _load();
  }

  final TodoReminderScheduler _reminders;
  final DateTime Function() _clock;
  late final Future<void> _loaded;
  bool _isLoaded = false;

  /// Wartet, bis der gespeicherte Stand geladen ist.
  Future<void> get ready => _loaded;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(kTodoStorageKey);
      if (jsonString != null && mounted) {
        final map = json.decode(jsonString) as Map<String, dynamic>;
        state = TodoState.fromMap(map);
        logger.info('${state.todos.length} Aufgaben geladen');
      }
    } catch (error, stackTrace) {
      logger.error('Aufgaben konnten nicht geladen werden', error, stackTrace);
    }
    _isLoaded = true;
    if (mounted) unawaited(_reminders.sync(state.todos));
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kTodoStorageKey, json.encode(state.toMap()));
    } catch (error, stackTrace) {
      logger.error('Aufgaben konnten nicht gespeichert werden', error,
          stackTrace);
    }
  }

  Todo? _byId(int id) {
    for (final t in state.todos) {
      if (t.id == id) return t;
    }
    return null;
  }

  void _replace(Todo updated) {
    state = state.copyWith(
      todos: [
        for (final t in state.todos) t.id == updated.id ? updated : t,
      ],
    );
  }

  /// Legt eine Aufgabe an (im gewählten Ordner, wenn keiner angegeben ist).
  Future<Todo?> addTodo(
    String text, {
    TodoPriority priority = TodoPriority.normal,
    DateTime? dueDate,
    DateTime? reminderAt,
    String? folder,
  }) async {
    if (!_isLoaded) await _loaded;
    if (text.trim().isEmpty) return null;

    final now = _clock();
    var id = now.millisecondsSinceEpoch;
    while (_byId(id) != null) {
      id++;
    }
    final maxSort = state.todos.fold<int>(
      -1,
      (m, t) => t.sortOrder > m ? t.sortOrder : m,
    );
    final target = folder != null && state.folders.contains(folder)
        ? folder
        : state.selectedFolder;

    final todo = Todo(
      id: id,
      text: text.trim(),
      completed: false,
      createdAt: now,
      folder: target,
      priority: priority,
      sortOrder: maxSort + 1,
      dueDate: dueDate,
      reminderAt: reminderAt,
    );
    state = state.copyWith(todos: [...state.todos, todo]);
    await _save();
    await _reminders.schedule(todo);
    return todo;
  }

  /// Übernimmt eine bearbeitete Aufgabe (gleiche `id`).
  Future<void> updateTodo(Todo updated) async {
    if (!_isLoaded) await _loaded;
    final old = _byId(updated.id);
    if (old == null || updated.text.trim().isEmpty) return;
    final todo = updated.copyWith(text: updated.text.trim());
    _replace(todo);
    await _save();
    await _reminders.schedule(todo);
  }

  Future<void> toggleTodo(int id) async {
    if (!_isLoaded) await _loaded;
    final old = _byId(id);
    if (old == null) return;
    final todo = old.copyWith(completed: !old.completed);
    _replace(todo);
    await _save();
    // Erledigt: Erinnerung weg. Wieder offen: Erinnerung wieder planen.
    await _reminders.schedule(todo);
  }

  Future<void> updateTodoPriority(int id, TodoPriority priority) async {
    if (!_isLoaded) await _loaded;
    final old = _byId(id);
    if (old == null) return;
    _replace(old.copyWith(priority: priority));
    await _save();
  }

  Future<void> updateTodoDueDate(int id, DateTime? dueDate) async {
    if (!_isLoaded) await _loaded;
    final old = _byId(id);
    if (old == null) return;
    _replace(old.copyWith(dueDate: dueDate, clearDueDate: dueDate == null));
    await _save();
  }

  Future<void> moveTodo(int id, String folder) async {
    if (!_isLoaded) await _loaded;
    final old = _byId(id);
    if (old == null || !state.folders.contains(folder)) return;
    _replace(old.copyWith(folder: folder));
    await _save();
  }

  /// Neue Reihenfolge der sichtbaren Aufgaben im gewählten Ordner. Nicht
  /// sichtbare Aufgaben (z. B. erledigte) behalten ihren Platz.
  Future<void> reorderVisible(List<int> visibleIds) async {
    if (!_isLoaded) await _loaded;
    final folder = state.selectedFolder;
    final inFolder = state.todos.where((t) => t.folder == folder).toList();
    final reordered = reorderVisibleTodos(inFolder, visibleIds);
    final byId = {for (final t in reordered) t.id: t};
    state = state.copyWith(
      todos: [for (final t in state.todos) byId[t.id] ?? t],
    );
    await _save();
  }

  /// Löscht eine Aufgabe und gibt sie zurück (für „Rückgängig“).
  Future<Todo?> deleteTodo(int id) async {
    if (!_isLoaded) await _loaded;
    final old = _byId(id);
    if (old == null) return null;
    state = state.copyWith(
      todos: state.todos.where((t) => t.id != id).toList(),
    );
    await _save();
    await _reminders.cancel(old);
    return old;
  }

  /// Stellt eine gelöschte Aufgabe wieder her.
  Future<void> restoreTodo(Todo todo) async {
    if (!_isLoaded) await _loaded;
    if (_byId(todo.id) != null) return;
    final folder =
        state.folders.contains(todo.folder) ? todo.folder : kDefaultTodoFolder;
    final restored = todo.copyWith(folder: folder);
    state = state.copyWith(todos: [...state.todos, restored]);
    await _save();
    await _reminders.schedule(restored);
  }

  /// Löscht die erledigten Aufgaben im gewählten Ordner.
  Future<int> clearCompleted() async {
    if (!_isLoaded) await _loaded;
    final folder = state.selectedFolder;
    final done =
        state.todos.where((t) => t.folder == folder && t.completed).toList();
    if (done.isEmpty) return 0;
    state = state.copyWith(
      todos: state.todos
          .where((t) => !(t.folder == folder && t.completed))
          .toList(),
    );
    await _save();
    for (final t in done) {
      await _reminders.cancel(t);
    }
    return done.length;
  }

  /// Legt einen Ordner an und wählt ihn. Gibt eine Fehlermeldung zurück
  /// oder null.
  Future<String?> addFolder(String name) async {
    if (!_isLoaded) await _loaded;
    final error = validateFolderName(name, state.folders);
    if (error != null) return error;
    final folder = name.trim();
    state = state.copyWith(
      folders: [...state.folders, folder],
      selectedFolder: folder,
    );
    await _save();
    return null;
  }

  /// Löscht einen Ordner, seine Aufgaben kommen nach „Standard“.
  Future<void> deleteFolder(String folder) async {
    if (!_isLoaded) await _loaded;
    if (folder == kDefaultTodoFolder || !state.folders.contains(folder)) {
      return;
    }
    state = state.copyWith(
      todos: [
        for (final t in state.todos)
          t.folder == folder ? t.copyWith(folder: kDefaultTodoFolder) : t,
      ],
      folders: state.folders.where((f) => f != folder).toList(),
      selectedFolder: state.selectedFolder == folder
          ? kDefaultTodoFolder
          : state.selectedFolder,
    );
    await _save();
  }

  Future<void> selectFolder(String folder) async {
    if (!_isLoaded) await _loaded;
    if (!state.folders.contains(folder) || state.selectedFolder == folder) {
      return;
    }
    state = state.copyWith(selectedFolder: folder);
    await _save();
  }

  Future<void> setSortOrder(TodoSortOrder sortOrder) async {
    if (!_isLoaded) await _loaded;
    if (state.sortOrder == sortOrder) return;
    // Beim Wechsel zur eigenen Reihenfolge die bisher sichtbare Reihenfolge
    // übernehmen, statt auf eine alte zu springen.
    if (sortOrder == TodoSortOrder.manual) {
      final now = _clock();
      final updated = <int, Todo>{};
      for (final folder in state.folders) {
        final list = sortTodos(
          state.todos.where((t) => t.folder == folder).toList(),
          state.sortOrder,
          now,
        );
        for (var i = 0; i < list.length; i++) {
          updated[list[i].id] = list[i].copyWith(sortOrder: i);
        }
      }
      state = state.copyWith(
        todos: [for (final t in state.todos) updated[t.id] ?? t],
      );
    }
    state = state.copyWith(sortOrder: sortOrder);
    await _save();
  }
}

final todoProvider = StateNotifierProvider<TodoNotifier, TodoState>((ref) {
  return TodoNotifier();
});

/// Offene Aufgaben im gewählten Ordner, sortiert.
final openTodosProvider = Provider<List<Todo>>((ref) {
  final state = ref.watch(todoProvider);
  return state
      .folderTodos(DateTime.now())
      .where((t) => !t.completed)
      .toList();
});

/// Erledigte Aufgaben im gewählten Ordner, sortiert.
final completedTodosProvider = Provider<List<Todo>>((ref) {
  final state = ref.watch(todoProvider);
  return state.folderTodos(DateTime.now()).where((t) => t.completed).toList();
});

/// Offene Aufgaben, die heute fällig oder überfällig sind (alle Ordner).
final dueTodoCountProvider = Provider<int>((ref) {
  final now = DateTime.now();
  return ref
      .watch(todoProvider)
      .todos
      .where((t) => t.isOverdueAt(now) || t.isDueTodayAt(now))
      .length;
});
