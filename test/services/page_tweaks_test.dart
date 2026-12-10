import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/services/login/login_scripts.dart';

void main() {
  AppDefinition app(String id) => AppCatalog.all.firstWhere((a) => a.id == id);

  test('WebUntis wird über den Viewport vergrößert, nicht per CSS-zoom', () {
    final js = PageTweaks.forApp(app('webuntis')).single;
    // CSS-zoom verschob Scrollbereiche und vh-Höhen (Stundenplan federte
    // beim Hochscrollen zurück).
    expect(js, isNot(contains('zoom:')));
    expect(js, contains("const zoom = ${app('webuntis').pageZoom};"));
    expect(js, contains("'width=' + width + ', initial-scale=' + zoom"));
    expect(js, contains('MutationObserver'));
  });

  test('Apps ohne Anpassung bekommen kein Skript', () {
    expect(PageTweaks.forApp(app('moodle')), isEmpty);
    expect(PageTweaks.forApp(null), isEmpty);
  });
}
