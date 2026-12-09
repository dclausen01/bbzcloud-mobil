import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/data/models/launcher_app.dart';
import 'package:bbzcloud_mobil/presentation/providers/apps_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/home_provider.dart';
import 'package:bbzcloud_mobil/presentation/screens/apps_screen.dart';

LauncherApp app(String id) => LauncherApp.builtIn(AppCatalog.byId(id)!);

void main() {
  testWidgets('zeigt Bereiche und öffnet Apps per Tipp', (tester) async {
    final home = HomeController();
    final apps = [app('moodle'), app('webuntis'), app('cryptpad')];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          visibleAppsProvider.overrideWithValue(apps),
          homeControllerProvider.overrideWith((ref) => home),
          for (final a in apps)
            launcherAppByIdProvider(a.id).overrideWithValue(a),
        ],
        child: const MaterialApp(home: AppsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Schule'), findsOneWidget);
    expect(find.text('Weitere Werkzeuge'), findsOneWidget);
    expect(find.text('Eigene Apps'), findsOneWidget);
    expect(find.text('Geöffnet'), findsNothing);

    await tester.tap(find.text(apps.first.title));
    await tester.pumpAndSettle();
    expect(home.foregroundAppId, 'moodle');

    // Die geöffnete App erscheint oben und lässt sich dort schließen.
    expect(find.text('Geöffnet'), findsOneWidget);
    await tester.tap(find.byTooltip('${apps.first.title} schließen'));
    await tester.pumpAndSettle();
    expect(home.isOpen('moodle'), isFalse);
    expect(find.text('Geöffnet'), findsNothing);
  });
}
