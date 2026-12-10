import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/services/login/login_scripts.dart';

void main() {
  AppDefinition app(String id) => AppCatalog.all.firstWhere((a) => a.id == id);

  test('WebUntis: Banner weg, aber kein eigener Zoom', () {
    final js = PageTweaks.forApp(app('webuntis')).single;
    expect(js, contains('mobile-banner'));
    expect(js, contains('Im Browser öffnen'));
    // CSS-zoom verschob Scrollbereiche (Stundenplan federte zurück), ein
    // schmalerer Viewport machte aus der Seitenleiste eine Vollbildseite.
    expect(js, isNot(contains('zoom')));
    expect(js, isNot(contains('viewport')));
  });

  test('Apps ohne Anpassung bekommen kein Skript', () {
    expect(PageTweaks.forApp(app('moodle')), isEmpty);
    expect(PageTweaks.forApp(null), isEmpty);
  });
}
