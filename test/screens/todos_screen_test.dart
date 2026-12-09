import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bbzcloud_mobil/presentation/providers/todo_provider.dart';
import 'package:bbzcloud_mobil/presentation/screens/todos_screen.dart';

import '../providers/todo_provider_test.dart' show FakeReminders;

void main() {
  testWidgets('anlegen, abhaken, löschen und zurückholen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final notifier = TodoNotifier(reminders: FakeReminders());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [todoProvider.overrideWith((ref) => notifier)],
        child: const MaterialApp(home: TodosScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Noch keine Aufgaben'), findsOneWidget);

    // Anlegen über das Bottom Sheet.
    await tester.tap(find.text('Aufgabe'));
    await tester.pumpAndSettle();
    expect(find.text('Neue Aufgabe'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Milch kaufen');
    await tester.pump(); // Knopf wird mit Text aktiv
    await tester.tap(find.text('Hinzufügen'));
    await tester.pumpAndSettle();
    expect(find.text('Milch kaufen'), findsOneWidget);
    expect(find.text('Noch keine Aufgaben'), findsNothing);

    // Abhaken: wandert unter „Erledigt“ (zugeklappt).
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('Erledigt (1)'), findsOneWidget);
    expect(find.text('Milch kaufen'), findsNothing);
    expect(find.text('Alles erledigt'), findsOneWidget);

    await tester.tap(find.text('Erledigt (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Milch kaufen'), findsOneWidget);

    // Nach links wischen löscht, „Rückgängig“ holt zurück.
    await tester.drag(find.text('Milch kaufen'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(notifier.state.todos, isEmpty);
    expect(find.text('Aufgabe gelöscht'), findsOneWidget);

    await tester.tap(find.text('Rückgängig'));
    await tester.pumpAndSettle();
    expect(notifier.state.todos.single.text, 'Milch kaufen');
    expect(notifier.state.todos.single.completed, isTrue);
  });

  testWidgets('neuer Ordner über den Chip', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final notifier = TodoNotifier(reminders: FakeReminders());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [todoProvider.overrideWith((ref) => notifier)],
        child: const MaterialApp(home: TodosScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ordner'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Standard');
    await tester.tap(find.text('Anlegen'));
    await tester.pumpAndSettle();
    expect(find.text('Diesen Ordner gibt es schon'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Schule');
    await tester.tap(find.text('Anlegen'));
    await tester.pumpAndSettle();
    expect(notifier.state.selectedFolder, 'Schule');
    expect(find.widgetWithText(ChoiceChip, 'Schule'), findsOneWidget);
  });
}
