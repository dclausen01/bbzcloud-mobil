import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/core/constants/app_config.dart';

void main() {
  group('UserRole.forEmail', () {
    test('Lehrkraft bei @bbz-rd-eck.de', () {
      expect(UserRole.forEmail('max.muster@bbz-rd-eck.de'), UserRole.teacher);
      expect(UserRole.forEmail(' Max@BBZ-RD-ECK.DE '), UserRole.teacher);
    });

    test('sonst Schüler:in', () {
      expect(UserRole.forEmail('max@sus.bbz-rd-eck.de'), UserRole.student);
      expect(UserRole.forEmail('max@example.com'), UserRole.student);
    });
  });

  group('AppCatalog', () {
    test('IDs sind eindeutig', () {
      final ids = AppCatalog.all.map((a) => a.id).toList();
      expect(ids.toSet().length, ids.length);
    });

    test('Schüler:innen sehen nur Apps für alle', () {
      final ids = AppCatalog.forRole(UserRole.student).map((a) => a.id);
      expect(ids, containsAll(['moodle', 'webuntis', 'nextcloud', 'wiki']));
      expect(ids, isNot(contains('outlook')));
      expect(ids, isNot(contains('notenapp')));
      expect(ids, isNot(contains('schulportal')));
    });

    test('Lehrkräfte sehen zusätzlich die Lehrkräfte-Apps', () {
      final ids = AppCatalog.forRole(UserRole.teacher).map((a) => a.id);
      expect(
        ids,
        containsAll(['outlook', 'bbb', 'notenapp', 'taskcards', 'schulportal']),
      );
    });

    test('Anträge ist stillgelegt', () {
      for (final role in UserRole.values) {
        expect(
          AppCatalog.forRole(role).map((a) => a.id),
          isNot(contains('antraege')),
        );
      }
    });

    test('Apps mit Auto-Login haben erlaubte Domains', () {
      for (final app in AppCatalog.all.where((a) => a.hasAutoLogin)) {
        expect(app.loginDomains, isNotEmpty, reason: app.id);
        final host = Uri.parse(app.url).host;
        expect(
          app.loginDomains.any((d) => host == d || host.endsWith('.$d')),
          isTrue,
          reason: '${app.id}: $host',
        );
      }
    });

    test('alle URLs sind https', () {
      for (final app in AppCatalog.all) {
        expect(Uri.parse(app.url).scheme, 'https', reason: app.id);
      }
    });
  });
}
