import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/core/constants/app_config.dart';
import 'package:bbzcloud_mobil/data/models/launcher_app.dart';
import 'package:bbzcloud_mobil/data/models/user.dart';
import 'package:bbzcloud_mobil/presentation/providers/connectivity_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/home_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/todo_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/user_provider.dart';
import 'package:bbzcloud_mobil/presentation/screens/app_screen.dart';
import 'package:bbzcloud_mobil/presentation/screens/home_shell.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_webview.dart';
import 'package:bbzcloud_mobil/presentation/widgets/chat_webview.dart';

/// Ersetzt die native WebView durch eine farbige Fläche.
class _FakeWebViewPlatform extends InAppWebViewPlatform {
  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) => _FakeWebViewWidget(params);
}

class _FakeWebViewWidget extends PlatformInAppWebViewWidget {
  _FakeWebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFFE0E0E0));

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      throw UnimplementedError();

  @override
  void dispose() {}
}

LauncherApp app(String id) => LauncherApp.builtIn(AppCatalog.byId(id)!);

void main() {
  setUp(() {
    InAppWebViewPlatform.instance = _FakeWebViewPlatform();
    SharedPreferences.setMockInitialValues({});
  });

  Future<HomeController> pumpShell(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final home = HomeController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userProvider.overrideWith(
            (ref) => UserNotifier.withUser(
              User(email: 'lehrer@bbz-rd-eck.de', role: UserRole.teacher),
            ),
          ),
          dueTodoCountProvider.overrideWithValue(0),
          isOnlineProvider.overrideWithValue(true),
          homeControllerProvider.overrideWith((ref) => home),
        ],
        child: const MaterialApp(home: HomeShell()),
      ),
    );
    await tester.pump();
    return home;
  }

  Rect rectOf(WidgetTester tester, String key) =>
      tester.getRect(find.byKey(ValueKey(key)));

  testWidgets('Querformat: Chat links, App rechts; WebView bleibt', (
    tester,
  ) async {
    final home = await pumpShell(tester, const Size(1180, 820));
    home.openApp(app('webuntis'));
    await tester.pump();
    final state = tester.state(find.byType(AppScreen));

    home.showBeside('webuntis', tab: HomeTab.chat);
    await tester.pump();

    final chat = rectOf(tester, 'tab-chat');
    final side = rectOf(tester, 'app-webuntis');
    expect(chat.top, side.top);
    expect(chat.right, lessThan(side.left), reason: 'nebeneinander');
    expect(side.right, 1180);
    expect(
      tester.state(find.byType(AppScreen)),
      same(state),
      reason: 'kein Neuaufbau der App',
    );
    expect(find.byKey(const ValueKey('split-divider')), findsOneWidget);

    // Trenner ganz nach rechts ziehen beendet die Teilung.
    await tester.drag(
      find.byKey(const ValueKey('split-divider')),
      const Offset(500, 0),
    );
    // Wartezeit des Doppeltipp-Erkenners am Trenner ablaufen lassen.
    await tester.pump(const Duration(milliseconds: 500));
    expect(home.isSplit, isFalse);
    expect(find.byKey(const ValueKey('split-divider')), findsNothing);
  });

  testWidgets('Hochformat: übereinander', (tester) async {
    final home = await pumpShell(tester, const Size(820, 1180));
    home.openApp(app('webuntis'));
    home.showBeside('webuntis');
    home.openApp(app('moodle'));
    await tester.pump();

    final first = rectOf(tester, 'app-moodle');
    final second = rectOf(tester, 'app-webuntis');
    expect(first.left, second.left);
    expect(first.bottom, lessThan(second.top), reason: 'übereinander');
    expect(second.bottom, 1180);
  });

  testWidgets('Hochformat: Ränder nur an den Bildschirmkanten', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 20);
    final home = await pumpShell(tester, const Size(820, 1180));
    home.openApp(app('webuntis'));
    home.showBeside('webuntis');
    home.openApp(app('moodle'));
    await tester.pump();

    EdgeInsets paddingIn(String key) => MediaQuery.paddingOf(
      tester.element(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(AppScreen),
        ),
      ),
    );
    expect(paddingIn('app-moodle').top, 24, reason: 'oben: Statusleiste');
    expect(paddingIn('app-moodle').bottom, 0);
    expect(paddingIn('app-webuntis').top, 0, reason: 'unten: keine Uhrzeit');
    expect(paddingIn('app-webuntis').bottom, 20);
  });

  testWidgets('Handy: keine Teilung', (tester) async {
    final home = await pumpShell(tester, const Size(390, 844));
    home.openApp(app('webuntis'));
    home.showBeside('webuntis', tab: HomeTab.chat);
    await tester.pump();
    await tester.pump();
    expect(home.isSplit, isFalse, reason: 'auf schmalen Geräten beendet');
    expect(find.byKey(const ValueKey('split-divider')), findsNothing);
  });

  group('Chat: Knopf „Teilen“ in der Leiste', () {
    final split = find.byKey(const ValueKey('rail-split'));

    testWidgets('holt eine App neben den Chat', (tester) async {
      final home = await pumpShell(tester, const Size(1180, 820));
      expect(home.chatVisible, isTrue);

      await tester.tap(split);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Neben dem Chat anzeigen'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget, reason: 'nur in der Leiste');

      await tester.tap(find.text('WebUntis'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(home.isSplit, isTrue);
      expect(home.sideAppId, 'webuntis');
      expect(
        home.chatVisible,
        isTrue,
        reason: 'Chat bleibt in der ersten Hälfte',
      );
      expect(
        rectOf(tester, 'tab-chat').right,
        lessThan(rectOf(tester, 'app-webuntis').left),
      );
      expect(split, findsNothing, reason: 'schon geteilt');
    });

    testWidgets('abbrechen ändert nichts', (tester) async {
      final home = await pumpShell(tester, const Size(1180, 820));
      await tester.tap(split);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tapAt(const Offset(600, 20));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(home.isSplit, isFalse);
      expect(home.openApps, isEmpty);
    });

    testWidgets('nicht in einer App und nicht auf dem Handy', (tester) async {
      final home = await pumpShell(tester, const Size(1180, 820));
      home.openApp(app('webuntis'));
      await tester.pump();
      expect(split, findsNothing, reason: 'Apps haben den Knopf oben');

      final phone = await pumpShell(tester, const Size(390, 844));
      expect(phone.chatVisible, isTrue);
      expect(split, findsNothing);
    });
  });

  group('Menü (⋮) bleibt offen', () {
    Future<void> openMenuIn(WidgetTester tester, String key) async {
      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byIcon(Icons.more_vert),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('Tablet, eine App', (tester) async {
      final home = await pumpShell(tester, const Size(1180, 820));
      home.openApp(app('webuntis'));
      await tester.pump();
      await openMenuIn(tester, 'app-webuntis');
      expect(find.text('Bildschirm teilen …'), findsOneWidget);
    });

    testWidgets('geteilt, rechte Hälfte (Fokus wechselt)', (tester) async {
      final home = await pumpShell(tester, const Size(1180, 820));
      home.openApp(app('webuntis'));
      home.showBeside('webuntis');
      home.openApp(app('moodle'));
      home.focusPane(SplitPane.primary);
      await tester.pump();
      await openMenuIn(tester, 'app-webuntis');
      expect(home.focusedPane, SplitPane.secondary);
      expect(find.text('Teilung beenden'), findsOneWidget);
    });

    testWidgets('geteilt, linke Hälfte (Fokus wechselt)', (tester) async {
      final home = await pumpShell(tester, const Size(1180, 820));
      home.openApp(app('webuntis'));
      home.showBeside('webuntis');
      home.openApp(app('moodle'));
      home.focusPane(SplitPane.secondary);
      await tester.pump();
      await openMenuIn(tester, 'app-moodle');
      expect(home.focusedPane, SplitPane.primary);
      expect(find.text('Teilung beenden'), findsOneWidget);
    });
  });

  testWidgets('Tastatur: App-Seite zieht sie nicht ein zweites Mal ab', (
    tester,
  ) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    final home = await pumpShell(tester, const Size(1180, 820));
    home.openApp(app('webuntis'));
    await tester.pump();

    final screen = find.byType(AppScreen);
    expect(
      MediaQuery.viewInsetsOf(tester.element(screen)).bottom,
      0,
      reason: 'die Shell hat den Platz für die Tastatur schon abgezogen',
    );
    // Die Seite bekommt alles bis zur Tastatur (abzüglich Kopfleiste).
    final page = tester.getRect(
      find.descendant(of: screen, matching: find.byType(AppWebView)),
    );
    expect(page.bottom, 820 - 300);
    expect(page.height, greaterThan(400));
  });

  testWidgets('Tastatur: Chat reicht bis an die Tastatur, nicht weniger', (
    tester,
  ) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await pumpShell(tester, const Size(1180, 820));

    final chat = tester.getRect(find.byType(ChatWebView));
    expect(chat.bottom, 820 - 300);
  });
}
