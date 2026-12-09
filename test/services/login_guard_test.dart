import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/services/login/login_guard.dart';

void main() {
  test('stoppt nach maxSubmits erfolglosen Anmeldungen', () async {
    final g = LoginGuard(maxSubmits: 3);
    for (var i = 0; i < 5; i++) {
      await g.run((_) async => LoginOutcome.submitted);
    }
    expect(g.state, LoginGuardState.stopped);
    expect(g.submits, 3);
    expect(g.mayAttempt, isFalse);
  });

  test('Zähler fällt zurück, wenn die Maske verschwindet', () async {
    final g = LoginGuard(maxSubmits: 3);
    await g.run((_) async => LoginOutcome.submitted);
    await g.run((_) async => LoginOutcome.submitted);
    await g.run((_) async => LoginOutcome.none);
    expect(g.submits, 0);
    await g.run((_) async => LoginOutcome.submitted);
    expect(g.state, LoginGuardState.ready);
  });

  test('abgelehnte Zugangsdaten stoppen sofort', () async {
    final g = LoginGuard();
    await g.run((_) async => LoginOutcome.invalid);
    expect(g.state, LoginGuardState.rejected);
    var called = false;
    await g.run((_) async {
      called = true;
      return LoginOutcome.submitted;
    });
    expect(called, isFalse);
  });

  test('Zwischenschritte und Tippen zählen nicht', () async {
    final g = LoginGuard(maxSubmits: 1);
    await g.run((_) async => LoginOutcome.step);
    await g.run((_) async => LoginOutcome.busy);
    await g.run((_) async => LoginOutcome.retry);
    expect(g.state, LoginGuardState.ready);
    expect(g.submits, 0);
  });

  test('submittedBefore wird an das Skript gereicht', () async {
    final g = LoginGuard(maxSubmits: 5);
    final seen = <bool>[];
    await g.run((after) async {
      seen.add(after);
      return LoginOutcome.submitted;
    });
    await g.run((after) async {
      seen.add(after);
      return LoginOutcome.none;
    });
    expect(seen, [false, true]);
  });

  test('Sperrzeit nach Erfolg (WebUntis)', () async {
    var now = DateTime(2026, 1, 1, 8);
    final g = LoginGuard(
      maxSubmits: 5,
      cooldownAfterSuccess: const Duration(minutes: 3),
      clock: () => now,
    );
    await g.run((_) async => LoginOutcome.success);
    expect(g.inCooldown, isTrue);
    expect(g.mayAttempt, isFalse);
    now = now.add(const Duration(minutes: 4));
    expect(g.mayAttempt, isTrue);
  });

  test(
    'gleichzeitige Auslöser laufen nacheinander, einer wird nachgeholt',
    () async {
      final g = LoginGuard(maxSubmits: 5);
      var runs = 0;
      Future<LoginOutcome> attempt(bool _) async {
        runs++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return LoginOutcome.none;
      }

      await Future.wait([g.run(attempt), g.run(attempt), g.run(attempt)]);
      expect(runs, 2);
    },
  );

  test('reset hebt den Stopp auf', () async {
    final g = LoginGuard(maxSubmits: 1);
    await g.run((_) async => LoginOutcome.submitted);
    expect(g.state, LoginGuardState.stopped);
    g.reset();
    expect(g.state, LoginGuardState.ready);
    expect(g.mayAttempt, isTrue);
  });

  test(
    'Obergrenze pro Sitzung greift auch bei zwischenzeitlichem Erfolg',
    () async {
      final g = LoginGuard(maxSubmits: 3);
      for (var i = 0; i < LoginGuard.maxSubmitsPerSession; i++) {
        await g.run((_) async => LoginOutcome.submitted);
        await g.run((_) async => LoginOutcome.none);
      }
      expect(g.state, LoginGuardState.stopped);
    },
  );
}
