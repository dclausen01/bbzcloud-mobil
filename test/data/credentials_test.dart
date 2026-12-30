import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/data/models/credentials.dart';
import 'package:bbzcloud_mobil/services/login/login_scripts.dart';

void main() {
  test('Zusatz-Passwörter fallen auf das Hauptpasswort zurück', () {
    const c = Credentials(email: 'schueler@example.de', password: 'main');
    expect(c.effectiveSecurityPassword, 'main');
    expect(c.effectiveWebuntisPassword, 'main');
    expect(c.effectiveSchulportalPassword, 'main');
  });

  test('eigene Passwörter haben Vorrang', () {
    const c = Credentials(
      password: 'main',
      bbbPassword: 'bbb',
      securityPassword: 'sec',
    );
    expect(c.effectiveSecurityPassword, 'sec');
  });

  test('BigBlueButton nur mit eigenem Passwort', () {
    const without = Credentials(email: 'a@bbz-rd-eck.de', password: 'main');
    expect(without.hasBbbLogin, isFalse);
    expect(LoginScripts.build(LoginKind.bbb, without), isNull);

    const withBbb = Credentials(
      email: 'a@bbz-rd-eck.de',
      password: 'main',
      bbbPassword: 'bbb',
    );
    expect(withBbb.hasBbbLogin, isTrue);
    expect(
      LoginScripts.build(LoginKind.bbb, withBbb)!.arguments(after: false)['p'],
      'bbb',
    );
  });

  test('Handbuch: ADFS mit Schul-E-Mail und Schulpasswort', () {
    const c = Credentials(email: 'a@bbz-rd-eck.de', password: 'main');
    expect(AppCatalog.byId('handbuch')!.login, LoginKind.adfs);
    // Twonote: LDAP wie Moodle, E-Mail klein geschrieben.
    final t = LoginScripts.build(LoginKind.twonote, c)!.arguments(after: false);
    final m = LoginScripts.build(LoginKind.moodle, c)!.arguments(after: false);
    expect(t['u'], m['u']);
    expect(t['p'], m['p']);
    final s = LoginScripts.build(LoginKind.adfs, c)!;
    expect(s.arguments(after: false), containsPair('u', 'a@bbz-rd-eck.de'));
    expect(s.arguments(after: false), containsPair('p', 'main'));
    expect(s.body, contains('#userNameInput'));
    // Kein Nextcloud-SAML-Knopf auf fremden Seiten.
    expect(s.body, isNot(contains('user_saml')));
  });

  test('WebUntis: Lehrkräfte brauchen ein eigenes Passwort', () {
    const teacher = Credentials(
      email: 'lehrer@bbz-rd-eck.de',
      password: 'main',
      webuntisUsername: 'MUS',
    );
    expect(teacher.isTeacher, isTrue);
    expect(teacher.effectiveWebuntisPassword, isNull);
    expect(teacher.hasWebuntisLogin, isFalse);
    expect(LoginScripts.build(LoginKind.webuntis, teacher), isNull);

    final withOwn = teacher.copyWith(webuntisPassword: 'untis');
    expect(withOwn.hasWebuntisLogin, isTrue);
    expect(
      LoginScripts.build(
        LoginKind.webuntis,
        withOwn,
      )!.arguments(after: false)['p'],
      'untis',
    );
  });

  test('WebUntis und Schulportal nur mit Benutzername', () {
    const without = Credentials(email: 'a@b.de', password: 'main');
    expect(without.hasWebuntisLogin, isFalse);
    expect(without.hasSchulportalLogin, isFalse);

    const withUser = Credentials(
      email: 'a@b.de',
      password: 'main',
      webuntisUsername: 'MUS',
      schulportalUsername: 'mmuster',
    );
    expect(withUser.hasWebuntisLogin, isTrue);
    expect(withUser.hasSchulportalLogin, isTrue);
  });
}
