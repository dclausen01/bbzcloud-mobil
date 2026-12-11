import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/presentation/screens/app_screen.dart';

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
}
