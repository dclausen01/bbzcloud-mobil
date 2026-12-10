/// BBZ Cloud Mobile - Zugangsdaten
///
/// Für die Zusatz-Passwörter gilt: `null` heißt "wie das Hauptpasswort".
/// So veraltet keine Kopie, wenn sich das Hauptpasswort ändert. Ausnahmen:
/// BigBlueButton (eigenes Konto) und WebUntis bei Lehrkräften (eigenes
/// Passwort) – dort gibt es keinen Rückgriff auf das Hauptpasswort.
library;

import 'package:bbzcloud_mobil/core/constants/app_config.dart';

class Credentials {
  const Credentials({
    this.email,
    this.password,
    this.securityPassword,
    this.bbbPassword,
    this.webuntisUsername,
    this.webuntisPassword,
    this.schulportalUsername,
    this.schulportalPassword,
  });

  /// Schul-E-Mail (Moodle, Nextcloud, Outlook/ADFS, Handbuch, BBB, Intranet,
  /// Chat).
  final String? email;

  /// Hauptpasswort.
  final String? password;

  /// Verschlüsselungskennwort des Chats. `null` = Hauptpasswort.
  final String? securityPassword;

  /// BigBlueButton (eigenes Konto, wie in der Desktop-App). Ohne dieses
  /// Passwort keine automatische Anmeldung – das Schulpasswort wird dort
  /// abgelehnt.
  final String? bbbPassword;

  /// WebUntis-Benutzername (Lehrkräfte: Kürzel). Ohne Benutzernamen keine
  /// automatische Anmeldung bei WebUntis und in der NotenApp.
  final String? webuntisUsername;

  /// WebUntis. Schüler:innen: `null` = Hauptpasswort. Lehrkräfte haben in
  /// WebUntis ein eigenes Passwort, ohne das gibt es keine automatische
  /// Anmeldung.
  final String? webuntisPassword;

  /// Schulportal SH (eigene Zugangsdaten). Ohne Benutzernamen keine
  /// automatische Anmeldung.
  final String? schulportalUsername;

  /// Schulportal SH. `null` = Hauptpasswort.
  final String? schulportalPassword;

  /// Lehrkraft (an der E-Mail-Adresse erkannt).
  bool get isTeacher => UserRole.forEmail(email ?? '') == UserRole.teacher;

  bool get hasBasicCredentials => _has(email);
  bool get hasAllCredentials => _has(email) && _has(password);

  String? get effectiveSecurityPassword => _or(securityPassword, password);
  String? get effectiveWebuntisPassword => isTeacher
      ? (_has(webuntisPassword) ? webuntisPassword : null)
      : _or(webuntisPassword, password);
  String? get effectiveSchulportalPassword =>
      _or(schulportalPassword, password);

  bool get hasBbbLogin => _has(email) && _has(bbbPassword);
  bool get hasWebuntisLogin =>
      _has(webuntisUsername) && _has(effectiveWebuntisPassword);
  bool get hasSchulportalLogin =>
      _has(schulportalUsername) && _has(effectiveSchulportalPassword);

  static bool _has(String? v) => v != null && v.isNotEmpty;
  static String? _or(String? own, String? main) => _has(own) ? own : main;

  /// Kopie mit geänderten Werten. Zum Leeren eines Feldes ein neues
  /// [Credentials]-Objekt bauen.
  Credentials copyWith({
    String? email,
    String? password,
    String? securityPassword,
    String? bbbPassword,
    String? webuntisUsername,
    String? webuntisPassword,
    String? schulportalUsername,
    String? schulportalPassword,
  }) {
    return Credentials(
      email: email ?? this.email,
      password: password ?? this.password,
      securityPassword: securityPassword ?? this.securityPassword,
      bbbPassword: bbbPassword ?? this.bbbPassword,
      webuntisUsername: webuntisUsername ?? this.webuntisUsername,
      webuntisPassword: webuntisPassword ?? this.webuntisPassword,
      schulportalUsername: schulportalUsername ?? this.schulportalUsername,
      schulportalPassword: schulportalPassword ?? this.schulportalPassword,
    );
  }

  factory Credentials.empty() => const Credentials();

  @override
  String toString() =>
      'Credentials(email: ${_has(email) ? '***' : '-'}, '
      'password: ${_has(password) ? '***' : '-'})';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Credentials &&
        other.email == email &&
        other.password == password &&
        other.securityPassword == securityPassword &&
        other.bbbPassword == bbbPassword &&
        other.webuntisUsername == webuntisUsername &&
        other.webuntisPassword == webuntisPassword &&
        other.schulportalUsername == schulportalUsername &&
        other.schulportalPassword == schulportalPassword;
  }

  @override
  int get hashCode => Object.hash(
    email,
    password,
    securityPassword,
    bbbPassword,
    webuntisUsername,
    webuntisPassword,
    schulportalUsername,
    schulportalPassword,
  );
}
