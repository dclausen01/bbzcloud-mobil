import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/presentation/screens/app_screen.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_webview.dart';

/// Ersetzt die native WebView im Test durch eine leere Fläche.
class _FakeWebViewPlatform extends InAppWebViewPlatform {
  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) => _FakeWebViewWidget(params);
}

class _FakeWebViewWidget extends PlatformInAppWebViewWidget {
  _FakeWebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.expand();

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      throw UnimplementedError();

  @override
  void dispose() {}
}

void main() {
  setUp(() => InAppWebViewPlatform.instance = _FakeWebViewPlatform());

  testWidgets('Das Kreuz schließt ein geöffnetes Fenster', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => AppScreen.openUrl(
                context,
                url: 'https://webmail.example.org/',
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    );

    // Die Ladeanzeige läuft ohne echte WebView endlos: kein pumpAndSettle.
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await tester.tap(find.text('öffnen'));
    await settle();
    expect(find.byType(AppScreen), findsOneWidget);

    // Früher lief das über maybePop ins eigene PopScope (canPop: false) und
    // blieb dort hängen.
    await tester.tap(find.byTooltip('Schließen'));
    await settle();
    expect(find.byType(AppScreen), findsNothing);
    expect(find.text('öffnen'), findsOneWidget);
  });

  testWidgets('Menü bietet Teilen nur an, wenn es geht', (tester) async {
    var split = 0;
    var ended = 0;
    final controller = AppWebViewController.forUrl('https://example.org/');
    addTearDown(controller.dispose);

    Future<void> show({VoidCallback? onSplit, VoidCallback? onEndSplit}) async {
      await tester.pumpWidget(
        ProviderScope(
          // Neuer Schlüssel: frischer Navigator ohne offenes Menü.
          child: MaterialApp(
            key: UniqueKey(),
            home: AppScreen(
              controller: controller,
              ownsController: false,
              handlesBack: false,
              onSplit: onSplit,
              onEndSplit: onEndSplit,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await show();
    expect(find.text('Bildschirm teilen …'), findsNothing);
    expect(find.text('Teilung beenden'), findsNothing);

    await show(onSplit: () => split++);
    await tester.tap(find.text('Bildschirm teilen …'));
    await tester.pump(const Duration(seconds: 1));
    expect(split, 1);

    await show(onEndSplit: () => ended++);
    expect(find.text('Bildschirm teilen …'), findsNothing);
    await tester.tap(find.text('Teilung beenden'));
    await tester.pump(const Duration(seconds: 1));
    expect(ended, 1);
  });

  testWidgets('Knopf in der Kopfleiste: teilen bzw. Teilung beenden', (
    tester,
  ) async {
    var split = 0;
    var ended = 0;
    final controller = AppWebViewController.forUrl('https://example.org/');
    addTearDown(controller.dispose);

    Future<void> show({VoidCallback? onSplit, VoidCallback? onEndSplit}) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            key: UniqueKey(),
            home: AppScreen(
              controller: controller,
              ownsController: false,
              handlesBack: false,
              onSplit: onSplit,
              onEndSplit: onEndSplit,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await show();
    expect(find.byTooltip('Bildschirm teilen'), findsNothing);
    expect(find.byTooltip('Teilung beenden'), findsNothing);

    await show(onSplit: () => split++);
    expect(find.byTooltip('Teilung beenden'), findsNothing);
    await tester.tap(find.byTooltip('Bildschirm teilen'));
    expect(split, 1);

    await show(onEndSplit: () => ended++);
    expect(find.byTooltip('Bildschirm teilen'), findsNothing);
    await tester.tap(find.byTooltip('Teilung beenden'));
    expect(ended, 1);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Menü öffnet unter dem Knopf, nichts liegt unter dem Finger', (
    tester,
  ) async {
    final controller = AppWebViewController.forUrl('https://example.org/');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AppScreen(
            controller: controller,
            ownsController: false,
            handlesBack: false,
            onQuit: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    final button = tester.getRect(find.byIcon(Icons.more_vert));
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final first = tester.getRect(find.text('Vorwärts'));
    expect(first.top, greaterThanOrEqualTo(button.bottom));
    // Eine zweite Berührung an derselben Stelle trifft keinen Eintrag.
    expect(
      find.text('Vorwärts').hitTestable(at: Alignment.center),
      findsOneWidget,
    );
    final hit = tester.hitTestOnBinding(button.center);
    final texts = hit.path
        .map((e) => e.target)
        .whereType<RenderParagraph>()
        .map((p) => p.text.toPlainText());
    expect(texts, isNot(contains('Vorwärts')));
  });
}
