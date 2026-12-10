import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/services/login/login_scripts.dart';

void main() {
  AppDefinition app(String id) => AppCatalog.all.firstWhere((a) => a.id == id);

  test('WebUntis: Handy-Viewport statt CSS-zoom, Banner weg', () {
    final js = PageTweaks.forApp(app('webuntis')).single;
    expect(js, contains('mobile-banner'));
    expect(js, contains('Im Browser öffnen'));
    // CSS-zoom verschob vh-Höhen (Stundenplan federte zurück).
    expect(js, isNot(contains('zoom')));
    // Feste Layoutbreite auf dem Handy, Tablets bleiben unverändert.
    expect(js, contains('const phoneWidth = 600;'));
    expect(js, contains("'width=' + width + ', initial-scale='"));
    expect(js, contains('if (short < phoneWidth)'));
    expect(js, contains('MutationObserver'));
  });

  test('Apps ohne Anpassung bekommen kein Skript', () {
    expect(PageTweaks.forApp(app('moodle')), isEmpty);
    expect(PageTweaks.forApp(null), isEmpty);
  });
}
