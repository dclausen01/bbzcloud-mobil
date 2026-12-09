/// BBZ Cloud Mobile - Aufgaben
library;

import 'package:flutter/material.dart';

/// Prioritäten. `level` wird gespeichert, die Farben nicht.
enum TodoPriority {
  urgent(1, 'Dringend', Color(0xFFD32F2F)),
  high(2, 'Hoch', Color(0xFFF57C00)),
  normal(3, 'Normal', Color(0xFF1E88E5)),
  low(4, 'Niedrig', Color(0xFF9E9E9E));

  final int level;
  final String displayName;
  final Color color;

  const TodoPriority(this.level, this.displayName, this.color);

  static TodoPriority fromLevel(int level) {
    return TodoPriority.values.firstWhere(
      (p) => p.level == level,
      orElse: () => TodoPriority.normal,
    );
  }
}

/// Sortierung. Der Index wird gespeichert: neue Werte nur hinten anfügen.
enum TodoSortOrder {
  priority('Nach Priorität'),
  createdDate('Neueste zuerst'),
  manual('Eigene Reihenfolge'),
  dueDate('Nach Fälligkeit');

  final String displayName;
  const TodoSortOrder(this.displayName);
}

const String kDefaultTodoFolder = 'Standard';
const int kMaxFolderNameLength = 30;

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

class Todo {
  final int id;
  final String text;
  final bool completed;
  final DateTime createdAt;
  final String folder;
  final TodoPriority priority;
  final int sortOrder;

  /// Fälligkeitstag. Die Uhrzeit spielt keine Rolle.
  final DateTime? dueDate;

  /// Zeitpunkt der Erinnerung (lokale Benachrichtigung).
  final DateTime? reminderAt;

  const Todo({
    required this.id,
    required this.text,
    required this.completed,
    required this.createdAt,
    required this.folder,
    this.priority = TodoPriority.normal,
    this.sortOrder = 0,
    this.dueDate,
    this.reminderAt,
  });

  /// Überfällig erst ab dem Tag nach dem Fälligkeitstag. Bis 1.3 galt eine
  /// heute fällige Aufgabe schon ab Mitternacht als überfällig.
  bool isOverdueAt(DateTime now) =>
      dueDate != null && !completed && _day(dueDate!).isBefore(_day(now));

  bool isDueTodayAt(DateTime now) =>
      dueDate != null && !completed && _day(dueDate!) == _day(now);

  bool get isOverdue => isOverdueAt(DateTime.now());
  bool get isDueToday => isDueTodayAt(DateTime.now());

  /// Erinnerung, die noch kommt.
  bool hasPendingReminderAt(DateTime now) =>
      reminderAt != null && !completed && reminderAt!.isAfter(now);

  /// Überfällige und heute fällige Aufgaben rücken nach oben.
  TodoPriority get effectivePriority {
    if (isOverdue || isDueToday) return TodoPriority.urgent;
    return priority;
  }

  /// Kennung der Benachrichtigung (muss in 31 Bit passen).
  int get notificationId => id.remainder(0x7fffffff);

  factory Todo.fromMap(Map<String, dynamic> map) {
    DateTime? date(Object? v) =>
        v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;
    return Todo(
      id: map['id'] as int,
      text: map['text'] as String,
      completed: (map['completed'] as int) == 1,
      createdAt: DateTime.parse(map['created_at'] as String),
      folder: map['folder'] as String? ?? kDefaultTodoFolder,
      priority: TodoPriority.fromLevel(map['priority'] as int? ?? 3),
      sortOrder: map['sort_order'] as int? ?? 0,
      dueDate: date(map['due_date']),
      reminderAt: date(map['reminder_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'text': text,
      'completed': completed ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
      'folder': folder,
      'priority': priority.level,
      'sort_order': sortOrder,
      'due_date': dueDate?.toIso8601String(),
      'reminder_at': reminderAt?.toIso8601String(),
    };
  }

  Todo copyWith({
    int? id,
    String? text,
    bool? completed,
    DateTime? createdAt,
    String? folder,
    TodoPriority? priority,
    int? sortOrder,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? reminderAt,
    bool clearReminder = false,
  }) {
    return Todo(
      id: id ?? this.id,
      text: text ?? this.text,
      completed: completed ?? this.completed,
      createdAt: createdAt ?? this.createdAt,
      folder: folder ?? this.folder,
      priority: priority ?? this.priority,
      sortOrder: sortOrder ?? this.sortOrder,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      reminderAt: clearReminder ? null : (reminderAt ?? this.reminderAt),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Todo && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

/// Sortiert die Aufgaben eines Ordners.
List<Todo> sortTodos(List<Todo> todos, TodoSortOrder order, DateTime now) {
  final list = List<Todo>.of(todos);
  int byDue(Todo a, Todo b) {
    if (a.dueDate != null && b.dueDate != null) {
      return a.dueDate!.compareTo(b.dueDate!);
    }
    if (a.dueDate != null) return -1;
    if (b.dueDate != null) return 1;
    return 0;
  }

  int effective(Todo t) =>
      (t.isOverdueAt(now) || t.isDueTodayAt(now))
          ? TodoPriority.urgent.level
          : t.priority.level;

  switch (order) {
    case TodoSortOrder.priority:
      list.sort((a, b) {
        final p = effective(a).compareTo(effective(b));
        if (p != 0) return p;
        final d = byDue(a, b);
        if (d != 0) return d;
        return b.createdAt.compareTo(a.createdAt);
      });
    case TodoSortOrder.dueDate:
      list.sort((a, b) {
        final d = byDue(a, b);
        if (d != 0) return d;
        return effective(a).compareTo(effective(b));
      });
    case TodoSortOrder.createdDate:
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    case TodoSortOrder.manual:
      list.sort((a, b) {
        final s = a.sortOrder.compareTo(b.sortOrder);
        return s != 0 ? s : a.id.compareTo(b.id);
      });
  }
  return list;
}

/// Neue Reihenfolge für einen Ordner, wenn nur ein Teil der Aufgaben zu
/// sehen ist (z. B. nur die offenen).
///
/// [folderTodos] sind alle Aufgaben des Ordners, [visibleIds] die sichtbaren
/// in ihrer neuen Reihenfolge. Die sichtbaren Aufgaben tauschen nur
/// untereinander die Plätze, die übrigen bleiben, wo sie sind. Das Ergebnis
/// enthält alle Aufgaben des Ordners mit fortlaufender `sortOrder`.
List<Todo> reorderVisibleTodos(List<Todo> folderTodos, List<int> visibleIds) {
  final ordered = sortTodos(folderTodos, TodoSortOrder.manual, DateTime.now());
  final byId = {for (final t in ordered) t.id: t};
  final ids = visibleIds.where(byId.containsKey).toList();
  final idSet = ids.toSet();
  final queue = ids.iterator;
  final result = <Todo>[];
  for (final t in ordered) {
    if (idSet.contains(t.id)) {
      queue.moveNext();
      result.add(byId[queue.current]!);
    } else {
      result.add(t);
    }
  }
  return [
    for (var i = 0; i < result.length; i++) result[i].copyWith(sortOrder: i),
  ];
}

/// Prüft einen neuen Ordnernamen. Gibt eine Fehlermeldung zurück oder null.
String? validateFolderName(String name, List<String> existing) {
  final n = name.trim();
  if (n.isEmpty) return 'Bitte einen Namen eingeben';
  if (n.length > kMaxFolderNameLength) {
    return 'Höchstens $kMaxFolderNameLength Zeichen';
  }
  if (existing.any((f) => f.toLowerCase() == n.toLowerCase())) {
    return 'Diesen Ordner gibt es schon';
  }
  return null;
}

class TodoState {
  final List<Todo> todos;
  final List<String> folders;
  final String selectedFolder;
  final TodoSortOrder sortOrder;

  const TodoState({
    required this.todos,
    required this.folders,
    required this.selectedFolder,
    this.sortOrder = TodoSortOrder.priority,
  });

  factory TodoState.initial() {
    return const TodoState(
      todos: [],
      folders: [kDefaultTodoFolder],
      selectedFolder: kDefaultTodoFolder,
      sortOrder: TodoSortOrder.priority,
    );
  }

  factory TodoState.fromMap(Map<String, dynamic> map) {
    var sortOrder = TodoSortOrder.priority;
    final index = map['sortOrder'];
    if (index is int && index >= 0 && index < TodoSortOrder.values.length) {
      sortOrder = TodoSortOrder.values[index];
    }

    final folders =
        (map['folders'] as List<dynamic>?)?.cast<String>().toList() ??
            [kDefaultTodoFolder];
    if (!folders.contains(kDefaultTodoFolder)) {
      folders.insert(0, kDefaultTodoFolder);
    }
    final selected = map['selectedFolder'] as String?;

    return TodoState(
      todos: (map['todos'] as List<dynamic>?)
              ?.map((e) => Todo.fromMap(e as Map<String, dynamic>))
              .toList() ??
          [],
      folders: folders,
      selectedFolder: selected != null && folders.contains(selected)
          ? selected
          : kDefaultTodoFolder,
      sortOrder: sortOrder,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'todos': todos.map((e) => e.toMap()).toList(),
      'folders': folders,
      'selectedFolder': selectedFolder,
      'sortOrder': sortOrder.index,
    };
  }

  /// Aufgaben im gewählten Ordner, sortiert.
  List<Todo> folderTodos(DateTime now) => sortTodos(
        todos.where((t) => t.folder == selectedFolder).toList(),
        sortOrder,
        now,
      );

  TodoState copyWith({
    List<Todo>? todos,
    List<String>? folders,
    String? selectedFolder,
    TodoSortOrder? sortOrder,
  }) {
    return TodoState(
      todos: todos ?? this.todos,
      folders: folders ?? this.folders,
      selectedFolder: selectedFolder ?? this.selectedFolder,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }
}
