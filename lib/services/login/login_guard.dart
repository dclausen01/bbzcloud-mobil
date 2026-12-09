/// BBZ Cloud Mobile - Login-Wächter
///
/// Schützt vor Kontosperren durch die automatische Anmeldung (Vorbild:
/// `submitAttempts` und `failedLogins` der Desktop-App 2.6):
///
/// * Pro App läuft immer nur ein Anmeldeversuch; Auslöser während eines
///   Versuchs werden einmal nachgeholt.
/// * Nur tatsächlich abgeschickte Anmeldungen zählen. Nach [maxSubmits]
///   Versuchen ohne Erfolg ist Schluss, bis die Person eingreift.
/// * Meldet die Seite falsche Zugangsdaten, wird sofort gestoppt.
/// * Optional eine Sperrzeit nach erfolgreicher Anmeldung (WebUntis,
///   schützt den Ablauf mit Bestätigungscode).
library;

import 'package:flutter/foundation.dart';

/// Ergebnis eines Anmeldeskripts.
enum LoginOutcome {
  /// Die Person tippt gerade – nichts angefasst.
  busy,

  /// Keine Anmeldemaske (angemeldet oder andere Seite).
  none,

  /// Zwischenschritt angeklickt (z. B. "BBZ ADFS", "Anmelden"), ohne
  /// Zugangsdaten zu senden.
  step,

  /// Zugangsdaten abgeschickt.
  submitted,

  /// Abgeschickt und die Anmeldemaske ist weg.
  success,

  /// Abgeschickt, aber die Anmeldemaske steht noch.
  still,

  /// Maske gefunden, aber nicht ausfüllbar – später erneut versuchen.
  retry,

  /// Die Seite meldet falsche Zugangsdaten.
  invalid,

  /// Skriptfehler.
  error;

  static LoginOutcome parse(Object? value) {
    if (value is String) {
      for (final o in LoginOutcome.values) {
        if (o.name == value) return o;
      }
    }
    return LoginOutcome.error;
  }

  bool get sentCredentials =>
      this == submitted || this == success || this == still;
}

enum LoginGuardState {
  /// Automatische Anmeldung aktiv.
  ready,

  /// Zu viele Versuche ohne Erfolg.
  stopped,

  /// Die Seite hat die Zugangsdaten abgelehnt.
  rejected,
}

class LoginGuard extends ChangeNotifier {
  LoginGuard({
    this.maxSubmits = 3,
    this.cooldownAfterSuccess,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  /// Höchstzahl abgeschickter Anmeldungen ohne Erfolg.
  final int maxSubmits;

  /// Pause nach einer erfolgreichen Anmeldung.
  final Duration? cooldownAfterSuccess;

  /// Obergrenze für die ganze Sitzung, auch wenn zwischendurch eine
  /// Anmeldung geklappt hat – gegen Schleifen, die keiner vorhersieht.
  static const int maxSubmitsPerSession = 10;

  final DateTime Function() _now;

  LoginGuardState _state = LoginGuardState.ready;
  int _submits = 0;
  int _sessionSubmits = 0;
  DateTime? _cooldownUntil;
  bool _inFlight = false;
  bool _rerun = false;

  LoginGuardState get state => _state;
  int get submits => _submits;
  bool get running => _inFlight;

  /// Wurde in dieser Runde schon abgeschickt? Dann ist eine
  /// Fehlermeldung auf der Seite unsere eigene.
  bool get submittedBefore => _submits > 0;

  bool get inCooldown {
    final until = _cooldownUntil;
    return until != null && _now().isBefore(until);
  }

  bool get mayAttempt =>
      _state == LoginGuardState.ready &&
      !inCooldown &&
      _submits < maxSubmits &&
      _sessionSubmits < maxSubmitsPerSession;

  /// Führt [attempt] aus, sofern erlaubt. Läuft schon ein Versuch, wird
  /// danach genau ein weiterer gestartet.
  Future<void> run(
    Future<LoginOutcome> Function(bool submittedBefore) attempt,
  ) async {
    if (_inFlight) {
      _rerun = true;
      return;
    }
    _inFlight = true;
    try {
      do {
        _rerun = false;
        if (!mayAttempt) break;
        LoginOutcome outcome;
        try {
          outcome = await attempt(submittedBefore);
        } catch (_) {
          outcome = LoginOutcome.error;
        }
        record(outcome);
      } while (_rerun);
    } finally {
      _inFlight = false;
    }
  }

  /// Wertet ein Ergebnis aus (öffentlich für Tests).
  @visibleForTesting
  void record(LoginOutcome outcome) {
    switch (outcome) {
      case LoginOutcome.none:
        // Maske weg: die letzte Anmeldung hat geklappt.
        _submits = 0;
      case LoginOutcome.submitted:
      case LoginOutcome.still:
        _countSubmit();
      case LoginOutcome.success:
        _countSubmit();
        _submits = 0;
        if (cooldownAfterSuccess != null) {
          _cooldownUntil = _now().add(cooldownAfterSuccess!);
        }
      case LoginOutcome.invalid:
        _state = LoginGuardState.rejected;
        notifyListeners();
      case LoginOutcome.busy:
      case LoginOutcome.step:
      case LoginOutcome.retry:
      case LoginOutcome.error:
        break;
    }
  }

  void _countSubmit() {
    _submits++;
    _sessionSubmits++;
    if (_submits >= maxSubmits || _sessionSubmits >= maxSubmitsPerSession) {
      _state = LoginGuardState.stopped;
      notifyListeners();
    }
  }

  /// Nach einer Aktion der Person (Zugangsdaten geändert, "Erneut
  /// versuchen"): alles zurück auf Anfang.
  void reset() {
    final changed = _state != LoginGuardState.ready;
    _state = LoginGuardState.ready;
    _submits = 0;
    _sessionSubmits = 0;
    _cooldownUntil = null;
    if (changed) notifyListeners();
  }
}
