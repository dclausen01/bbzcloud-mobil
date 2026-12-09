import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bbzcloud_mobil/data/models/todo.dart';
import 'package:bbzcloud_mobil/presentation/providers/todo_provider.dart';
import 'package:bbzcloud_mobil/services/reminder_service.dart';

/// Merkt sich, was geplant und aufgehoben wurde.
class FakeReminders implements TodoReminderScheduler {
  final scheduled = <int, Todo>{};
  final log = <String>[];

  @override
  Future<void> schedule(Todo todo) async {
    if (todo.hasPendingReminderAt(DateTime.now())) {
      scheduled[todo.id] = todo;
      log.add('schedule ${todo.id}');
    } else {
      await cancel(todo);
    }
  }

  @override
  Future<void> cancel(Todo todo) async {
    scheduled.remove(todo.id);
    log.add('cancel ${todo.id}');
  }

  @override
  Future<void> sync(Iterable<Todo> todos) async {
    log.add('sync ${todos.length}');
  }

  @override
  Future<void> cancelAll() async => scheduled.clear();
}

Future<Map<String, dynamic>> stored() async {
  final prefs = await SharedPreferences.getInstance();
  return json.decode(prefs.getString(kTodoStorageKey)!) as Map<String, dynamic>;
}

void main() {
  late FakeReminders reminders;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    reminders = FakeReminders();
  });

  test('Anlegen direkt nach dem Start überschreibt nichts', () async {
    final existing = Todo(
      id: 1,
      text: 'Alt',
      completed: false,
      createdAt: DateTime(2026, 1, 1),
      folder: kDefaultTodoFolder,
    );
    SharedPreferences.setMockInitialValues({
      kTodoStorageKey: json.encode({
        'todos': [existing.toMap()],
        'folders': [kDefaultTodoFolder],
        'selectedFolder': kDefaultTodoFolder,
      }),
    });
    final n = TodoNotifier(reminders: reminders);
    // Kein await auf ready: so schnell wie ein Tipp nach dem Start.
    await n.addTodo('Neu');
    expect(n.state.todos.map((t) => t.text), ['Alt', 'Neu']);
    expect(reminders.log.first, 'sync 1');
  });

  test('Erinnerung: planen, beim Abhaken aufheben, beim Öffnen neu', () async {
    final n = TodoNotifier(reminders: reminders);
    await n.ready;
    final at = DateTime.now().add(const Duration(days: 1));
    final t = (await n.addTodo('Abgabe', reminderAt: at))!;
    expect(reminders.scheduled.keys, [t.id]);

    await n.toggleTodo(t.id);
    expect(reminders.scheduled, isEmpty);

    await n.toggleTodo(t.id);
    expect(reminders.scheduled.keys, [t.id]);

    await n.updateTodo(n.state.todos.single.copyWith(clearReminder: true));
    expect(reminders.scheduled, isEmpty);
  });

  test('Umsortieren mit ausgeblendeten Erledigten verliert nichts', () async {
    final n = TodoNotifier(reminders: reminders);
    await n.ready;
    final a = (await n.addTodo('A'))!;
    final b = (await n.addTodo('B'))!;
    final c = (await n.addTodo('C'))!;
    await n.toggleTodo(b.id);
    await n.setSortOrder(TodoSortOrder.manual);

    // Sichtbar sind nur die offenen: C vor A.
    await n.reorderVisible([c.id, a.id]);

    expect(n.state.todos.length, 3);
    final order = n.state
        .folderTodos(DateTime.now())
        .map((t) => t.text)
        .toList();
    expect(order, ['C', 'B', 'A']);
    expect((await stored())['todos'], hasLength(3));
  });

  test('Löschen und Rückgängig', () async {
    final n = TodoNotifier(reminders: reminders);
    await n.ready;
    final t = (await n.addTodo(
      'Weg damit',
      reminderAt: DateTime.now().add(const Duration(hours: 2)),
    ))!;
    final deleted = await n.deleteTodo(t.id);
    expect(n.state.todos, isEmpty);
    expect(reminders.scheduled, isEmpty);

    await n.restoreTodo(deleted!);
    expect(n.state.todos.single.text, 'Weg damit');
    expect(reminders.scheduled.keys, [t.id]);
  });

  test('Ordner: anlegen, Aufgaben verschieben, löschen', () async {
    final n = TodoNotifier(reminders: reminders);
    await n.ready;
    expect(await n.addFolder('Schule'), isNull);
    expect(await n.addFolder('schule'), isNotNull);
    expect(n.state.selectedFolder, 'Schule');

    final t = (await n.addTodo('Referat'))!;
    expect(t.folder, 'Schule');

    await n.deleteFolder('Schule');
    expect(n.state.folders, [kDefaultTodoFolder]);
    expect(n.state.selectedFolder, kDefaultTodoFolder);
    expect(n.state.todos.single.folder, kDefaultTodoFolder);
  });

  test('Erledigte löschen betrifft nur den gewählten Ordner', () async {
    final n = TodoNotifier(reminders: reminders);
    await n.ready;
    final a = (await n.addTodo('A'))!;
    await n.toggleTodo(a.id);
    await n.addFolder('Privat');
    final b = (await n.addTodo('B'))!;
    await n.toggleTodo(b.id);

    expect(await n.clearCompleted(), 1);
    expect(n.state.todos.map((t) => t.text), ['A']);
  });
}
