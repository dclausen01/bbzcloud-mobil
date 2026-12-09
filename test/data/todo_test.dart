import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/data/models/todo.dart';

Todo todo(
  int id, {
  bool done = false,
  int sort = 0,
  DateTime? due,
  TodoPriority priority = TodoPriority.normal,
  String folder = kDefaultTodoFolder,
  DateTime? reminder,
}) =>
    Todo(
      id: id,
      text: 'Aufgabe $id',
      completed: done,
      createdAt: DateTime(2026, 1, 1).add(Duration(minutes: id)),
      folder: folder,
      priority: priority,
      sortOrder: sort,
      dueDate: due,
      reminderAt: reminder,
    );

void main() {
  final now = DateTime(2026, 12, 9, 10, 30);

  group('Fälligkeit', () {
    test('heute fällig ist nicht überfällig', () {
      final t = todo(1, due: DateTime(2026, 12, 9));
      expect(t.isDueTodayAt(now), isTrue);
      expect(t.isOverdueAt(now), isFalse);
    });

    test('gestern fällig ist überfällig, erledigt nicht', () {
      final t = todo(1, due: DateTime(2026, 12, 8));
      expect(t.isOverdueAt(now), isTrue);
      expect(t.copyWith(completed: true).isOverdueAt(now), isFalse);
    });

    test('Erinnerung steht nur aus, wenn offen und in der Zukunft', () {
      final t = todo(1, reminder: DateTime(2026, 12, 9, 11));
      expect(t.hasPendingReminderAt(now), isTrue);
      expect(t.hasPendingReminderAt(DateTime(2026, 12, 9, 12)), isFalse);
      expect(t.copyWith(completed: true).hasPendingReminderAt(now), isFalse);
      expect(t.copyWith(clearReminder: true).reminderAt, isNull);
    });

    test('Benachrichtigungs-ID passt in 31 Bit', () {
      final t = todo(DateTime(2026, 12, 9).millisecondsSinceEpoch);
      expect(t.notificationId, inInclusiveRange(0, 0x7fffffff));
    });
  });

  group('reorderVisibleTodos', () {
    test('verschiebt nur sichtbare, erledigte bleiben erhalten', () {
      final all = [
        todo(1, sort: 0),
        todo(2, sort: 1, done: true),
        todo(3, sort: 2),
        todo(4, sort: 3, done: true),
        todo(5, sort: 4),
      ];
      // Sichtbar sind die offenen (1, 3, 5); 5 kommt nach vorn.
      final result = reorderVisibleTodos(all, [5, 1, 3]);

      expect(result.length, all.length);
      final order = sortTodos(result, TodoSortOrder.manual, now)
          .map((t) => t.id)
          .toList();
      expect(order, [5, 2, 1, 4, 3]);
      expect(result.map((t) => t.sortOrder).toSet(), {0, 1, 2, 3, 4});
    });

    test('unbekannte IDs werden ignoriert', () {
      final all = [todo(1, sort: 0), todo(2, sort: 1)];
      final result = reorderVisibleTodos(all, [2, 99, 1]);
      expect(
        sortTodos(result, TodoSortOrder.manual, now).map((t) => t.id),
        [2, 1],
      );
    });
  });

  group('sortTodos', () {
    test('nach Priorität: überfällig zählt als dringend', () {
      final list = [
        todo(1, priority: TodoPriority.high),
        todo(2, priority: TodoPriority.low, due: DateTime(2026, 12, 1)),
        todo(3, priority: TodoPriority.urgent),
      ];
      final ids = sortTodos(list, TodoSortOrder.priority, now).map((t) => t.id);
      expect(ids, [2, 3, 1]);
    });

    test('nach Fälligkeit: ohne Datum ans Ende', () {
      final list = [
        todo(1),
        todo(2, due: DateTime(2026, 12, 20)),
        todo(3, due: DateTime(2026, 12, 10)),
      ];
      final ids = sortTodos(list, TodoSortOrder.dueDate, now).map((t) => t.id);
      expect(ids, [3, 2, 1]);
    });
  });

  group('Ordner', () {
    test('Namen werden geprüft', () {
      expect(validateFolderName('  ', ['Standard']), isNotNull);
      expect(validateFolderName('standard', ['Standard']), isNotNull);
      expect(validateFolderName('x' * 31, ['Standard']), isNotNull);
      expect(validateFolderName('Schule', ['Standard']), isNull);
    });

    test('gespeicherter Stand: unbekannter Ordner fällt auf Standard', () {
      final state = TodoState.fromMap({
        'todos': [todo(1, reminder: DateTime(2026, 12, 24, 8)).toMap()],
        'folders': ['Schule'],
        'selectedFolder': 'Weg',
        'sortOrder': 99,
      });
      expect(state.folders, ['Standard', 'Schule']);
      expect(state.selectedFolder, 'Standard');
      expect(state.sortOrder, TodoSortOrder.priority);
      expect(state.todos.single.reminderAt, DateTime(2026, 12, 24, 8));
    });
  });
}
