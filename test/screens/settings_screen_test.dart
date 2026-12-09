import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/core/constants/app_config.dart';
import 'package:bbzcloud_mobil/data/models/user.dart';
import 'package:bbzcloud_mobil/presentation/providers/app_info_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/settings_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/user_provider.dart';
import 'package:bbzcloud_mobil/presentation/screens/settings_screen.dart';

class RecordingSettings extends SettingsNotifier {
  RecordingSettings(super.settings) : super.withState();

  final zooms = <int>[];

  @override
  Future<void> setWebviewZoom(int zoom) async {
    zooms.add(zoom);
    state = AsyncValue.data(state.value!.copyWith(webviewZoom: zoom));
  }
}

void main() {
  test('Initialen aus der E-Mail', () {
    expect(initialsForEmail('max.mustermann@sus.bbz-rd-eck.de'), 'MM');
    expect(initialsForEmail('kuerzel@bbz-rd-eck.de'), 'K');
    expect(initialsForEmail(''), '?');
  });

  testWidgets('zeigt Bereiche; Zoom wird erst beim Loslassen gespeichert',
      (tester) async {
    final settings = RecordingSettings(
      const SettingsState(
        theme: AppThemeMode.system,
        isFirstLaunch: false,
        webviewZoom: 110,
      ),
    );
    await tester.binding.setSurfaceSize(const Size(500, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith((ref) => settings),
          userProvider.overrideWith(
            (ref) => UserNotifier.withUser(
              User(email: 'max.mustermann@sus.bbz-rd-eck.de',
                  role: UserRole.student),
            ),
          ),
          appVersionLabelProvider.overrideWithValue('2.0.0 (50)'),
          dynamicColorSupportedProvider.overrideWith((ref) async => true),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MM'), findsOneWidget);
    expect(find.text('Zugangsdaten'), findsOneWidget);
    expect(find.text('Apps verwalten'), findsOneWidget);
    expect(find.text('Systemfarben'), findsOneWidget);
    expect(
      find.text('Für neue Nachrichten die schul.cloud-App installieren'),
      findsOneWidget,
    );
    expect(find.text('Erinnerungen'), findsOneWidget);
    expect(find.text('Version 2.0.0 (50)'), findsOneWidget);
    expect(find.text('App zurücksetzen'), findsOneWidget);

    // Ziehen ändert die Anzeige, gespeichert wird einmal am Ende.
    final slider = find.byType(Slider);
    final gesture = await tester.startGesture(tester.getCenter(slider));
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(settings.zooms, isEmpty);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(settings.zooms, hasLength(1));
    expect(find.text('${settings.zooms.single} %'), findsOneWidget);
  });
}
