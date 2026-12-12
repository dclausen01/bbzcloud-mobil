import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/presentation/screens/app_screen.dart';
import 'package:bbzcloud_mobil/services/login/login_guard.dart';

void main() {
  final banner = find.byKey(const ValueKey('login-status-banner'));

  Future<LoginGuard> pumpBanner(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final guard = LoginGuard();
    addTearDown(guard.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              LoginStatusBanner(
                guard: guard,
                appTitle: 'NotenApp',
                onRetry: guard.reset,
              ),
              const Expanded(child: Placeholder()),
            ],
          ),
        ),
      ),
    );
    return guard;
  }

  testWidgets('unsichtbar, solange die Anmeldung läuft', (tester) async {
    await pumpBanner(tester, 1180);
    expect(banner, findsNothing);
  });

  testWidgets('Tablet: eine schmale Zeile mit beschrifteten Knöpfen', (
    tester,
  ) async {
    final guard = await pumpBanner(tester, 1180);
    guard.record(LoginOutcome.invalid);
    await tester.pump();

    expect(
      find.textContaining('NotenApp hat die Anmeldung abgelehnt'),
      findsOneWidget,
    );
    expect(find.text('Erneut versuchen'), findsOneWidget);
    expect(find.text('Zugangsdaten'), findsOneWidget);
    expect(tester.getSize(banner).height, lessThanOrEqualTo(48));
  });

  testWidgets('Handy: nur Symbole, höchstens zwei Zeilen Text', (tester) async {
    final guard = await pumpBanner(tester, 390);
    for (var i = 0; i < guard.maxSubmits; i++) {
      guard.record(LoginOutcome.submitted);
    }
    await tester.pump();

    expect(guard.state, LoginGuardState.stopped);
    expect(find.byTooltip('Erneut versuchen'), findsOneWidget);
    expect(find.byTooltip('Zugangsdaten'), findsOneWidget);
    expect(find.text('Erneut versuchen'), findsNothing);
    expect(tester.getSize(banner).height, lessThanOrEqualTo(48));
  });

  testWidgets('Ausblenden hält bis zum nächsten Stopp', (tester) async {
    final guard = await pumpBanner(tester, 1180);
    guard.record(LoginOutcome.invalid);
    await tester.pump();

    await tester.tap(find.byTooltip('Ausblenden'));
    await tester.pump();
    expect(banner, findsNothing);

    // „Erneut versuchen“ (hier: zurücksetzen), dann wieder abgelehnt.
    guard.reset();
    await tester.pump();
    guard.record(LoginOutcome.invalid);
    await tester.pump();
    expect(banner, findsOneWidget);
  });
}
