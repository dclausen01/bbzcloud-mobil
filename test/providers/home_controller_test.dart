import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/data/models/launcher_app.dart';
import 'package:bbzcloud_mobil/presentation/providers/home_provider.dart';

LauncherApp app(String id) => LauncherApp.builtIn(AppCatalog.byId(id)!);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('startet im Chat ohne offene Apps', () {
    final home = HomeController();
    expect(home.tab, HomeTab.chat);
    expect(home.chatVisible, isTrue);
    expect(home.openApps, isEmpty);
  });

  test('App öffnen holt sie nach vorne, Ausblenden hält sie offen', () {
    final home = HomeController()..selectTab(HomeTab.apps);
    home.openApp(app('moodle'));
    expect(home.foregroundAppId, 'moodle');
    expect(home.chatVisible, isFalse);

    home.hideApp();
    expect(home.foregroundAppId, isNull);
    expect(home.tab, HomeTab.apps, reason: 'zurück zum vorherigen Bereich');
    expect(home.isOpen('moodle'), isTrue);
  });

  test('erneutes Öffnen legt keine zweite WebView an', () {
    final home = HomeController();
    home.openApp(app('moodle'));
    final first = home.openApps.single;
    home.hideApp();
    home.openApp(app('moodle'));
    expect(home.openApps.single, same(first));
  });

  test('schließt die am längsten unbenutzte App, wenn zu viele offen sind', () {
    final home = HomeController(maxOpenApps: 3);
    home.openApp(app('moodle'));
    home.openApp(app('webuntis'));
    home.openApp(app('nextcloud'));
    // Moodle wieder benutzt -> WebUntis ist jetzt am längsten unbenutzt.
    home.showApp('moodle');
    home.openApp(app('wiki'));

    expect(home.openApps.map((c) => c.id), ['moodle', 'nextcloud', 'wiki']);
    expect(home.foregroundAppId, 'wiki');
  });

  test('Bereich wechseln blendet die App aus', () {
    final home = HomeController();
    home.openApp(app('moodle'));
    home.selectTab(HomeTab.todos);
    expect(home.foregroundAppId, isNull);
    expect(home.tab, HomeTab.todos);
    expect(home.isOpen('moodle'), isTrue);

    home.showChat();
    expect(home.chatVisible, isTrue);
  });

  test('Schließen entfernt die App', () {
    final home = HomeController();
    home.openApp(app('moodle'));
    home.openApp(app('wiki'));
    home.closeApp('wiki');
    expect(home.foregroundAppId, isNull);
    expect(home.openApps.map((c) => c.id), ['moodle']);

    home.closeAll();
    expect(home.openApps, isEmpty);
  });

  test('meldet Änderungen', () {
    final home = HomeController();
    var calls = 0;
    home.addListener(() => calls++);
    home.selectTab(HomeTab.apps);
    home.selectTab(HomeTab.apps); // keine Änderung
    home.openApp(app('moodle'));
    expect(calls, 2);
  });
}
