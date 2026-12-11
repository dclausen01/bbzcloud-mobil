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

  group('geteilter Bildschirm', () {
    test('App neben den Chat stellen', () {
      final home = HomeController();
      home.openApp(app('webuntis'));
      home.showBeside('webuntis', tab: HomeTab.chat);

      expect(home.isSplit, isTrue);
      expect(home.sideAppId, 'webuntis');
      expect(home.foregroundAppId, isNull);
      expect(home.chatVisible, isTrue, reason: 'Chat in der ersten Hälfte');
      expect(home.focusedPane, SplitPane.secondary);
    });

    test('zweite App öffnen kommt in die erste Hälfte', () {
      final home = HomeController();
      home.openApp(app('webuntis'));
      home.showBeside('webuntis');
      home.openApp(app('moodle'));

      expect(home.sideAppId, 'webuntis');
      expect(home.foregroundAppId, 'moodle');
      expect(home.focusedPane, SplitPane.primary);
    });

    test('App aus der zweiten Hälfte antippen gibt ihr nur den Fokus', () {
      final home = HomeController();
      home.openApp(app('webuntis'));
      home.showBeside('webuntis');
      home.openApp(app('moodle'));

      home.showApp('webuntis');
      expect(home.foregroundAppId, 'moodle', reason: 'bleibt, wo sie ist');
      expect(home.sideAppId, 'webuntis');
      expect(home.focusedPane, SplitPane.secondary);

      home.selectTab(HomeTab.todos);
      expect(home.focusedPane, SplitPane.primary);
      expect(home.sideAppId, 'webuntis', reason: 'Leiste wirkt links');
    });

    test('aus der App-Liste daneben öffnen', () {
      final home = HomeController()..selectTab(HomeTab.apps);
      home.openBeside(app('nextcloud'));
      expect(home.isOpen('nextcloud'), isTrue);
      expect(home.sideAppId, 'nextcloud');
      expect(home.foregroundAppId, isNull);
      expect(home.tab, HomeTab.apps, reason: 'Liste bleibt links stehen');
    });

    test('Teilung beenden: wahlweise mit der zweiten App im Vollbild', () {
      final home = HomeController();
      home.openApp(app('webuntis'));
      home.showBeside('webuntis');
      home.openApp(app('moodle'));

      home.endSplit();
      expect(home.isSplit, isFalse);
      expect(home.foregroundAppId, 'moodle');
      expect(home.isOpen('webuntis'), isTrue, reason: 'bleibt offen');

      home.showBeside('webuntis');
      home.endSplit(keepSide: true);
      expect(home.isSplit, isFalse);
      expect(home.foregroundAppId, 'webuntis');
    });

    test('Schließen der zweiten App beendet die Teilung', () {
      final home = HomeController();
      home.openApp(app('webuntis'));
      home.showBeside('webuntis', tab: HomeTab.chat);
      home.closeApp('webuntis');
      expect(home.isSplit, isFalse);
      expect(home.focusedPane, SplitPane.primary);
    });

    test('sichtbare Apps werden nie wegen des Limits geschlossen', () {
      final home = HomeController(maxOpenApps: 2);
      home.openApp(app('webuntis'));
      home.showBeside('webuntis');
      home.openApp(app('moodle'));
      // WebUntis ist am längsten unbenutzt, steht aber in der zweiten Hälfte.
      home.showApp('moodle');
      home.openApp(app('wiki'));

      expect(home.isOpen('webuntis'), isTrue);
      expect(home.isOpen('moodle'), isFalse);
      expect(home.foregroundAppId, 'wiki');
      expect(home.sideAppId, 'webuntis');

      // Daneben öffnen: die App links bleibt, die alte rechte weicht.
      home.openBeside(app('nextcloud'));
      expect(home.isOpen('wiki'), isTrue);
      expect(home.isOpen('webuntis'), isFalse);
      expect(home.sideAppId, 'nextcloud');
    });

    test('Anteil bleibt zwischen 0,3 und 0,7', () {
      final home = HomeController();
      home.setSplitRatio(0.1);
      expect(home.splitRatio, 0.3);
      home.setSplitRatio(2 / 3);
      expect(home.splitRatio, closeTo(0.667, 0.001));
    });

    test('Fokus nur im geteilten Bildschirm', () {
      final home = HomeController();
      home.focusPane(SplitPane.secondary);
      expect(home.focusedPane, SplitPane.primary);
    });
  });
}
