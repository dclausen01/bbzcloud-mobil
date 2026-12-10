import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/data/models/credentials.dart';
import 'package:bbzcloud_mobil/services/login/login_scripts.dart';

void main() {
  test('Zusatz-Passwörter fallen auf das Hauptpasswort zurück', () {
    const c = Credentials(email: 'a@bbz-rd-eck.de', password: 'main');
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
