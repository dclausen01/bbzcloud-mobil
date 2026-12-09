/// BBZ Cloud Mobile - App zurücksetzen
///
/// Löscht alles, was die App auf dem Gerät gespeichert hat, und meldet
/// das Gerät beim Chat ab. Danach startet die Einrichtung.
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bbzcloud_mobil/core/utils/app_logger.dart';
import 'package:bbzcloud_mobil/data/services/credential_service.dart';
import 'package:bbzcloud_mobil/data/services/database_service.dart';
import 'package:bbzcloud_mobil/presentation/providers/apps_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/chat_state_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/home_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/settings_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/todo_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/user_provider.dart';
import 'package:bbzcloud_mobil/services/account_service.dart';
import 'package:bbzcloud_mobil/services/app_icon_badge.dart';
import 'package:bbzcloud_mobil/services/reminder_service.dart';

class ResetService {
  ResetService._();

  /// Führt einen Schritt aus; Fehler werden protokolliert, der Rest läuft
  /// weiter.
  static Future<void> _step(String name, Future<void> Function() run) async {
    try {
      await run();
    } catch (e) {
      logger.warning('Zurücksetzen – $name fehlgeschlagen: $e');
    }
  }

  /// Setzt die App zurück. Die Oberfläche wechselt danach von selbst zur
  /// Einrichtung, weil Einstellungen und Nutzer neu geladen werden.
  static Future<void> resetApp(WidgetRef ref) async {
    logger.info('App wird zurückgesetzt');
    final home = ref.read(homeControllerProvider);
    home.closeAll();
    home.selectTab(HomeTab.chat);

    // Zuerst beim Chat abmelden, solange das Chat-Token noch da ist. Ohne
    // Netz nicht ewig warten: Lokal wird trotzdem gelöscht.
    await _step(
      'Chat-Abmeldung',
      () => AccountService.signOutOfChat().timeout(const Duration(seconds: 8)),
    );
    await _step('Erinnerungen', ReminderService.instance.cancelAll);
    await _step('App-Symbol', AppIconBadge.clear);

    // Anmeldungen in den Web-Apps (Cookies, Web-Speicher, Cache).
    await _step('Cookies', () async {
      await CookieManager.instance().deleteAllCookies();
    });
    await _step('Web-Speicher', () async {
      final storage = WebStorageManager.instance();
      if (Platform.isAndroid) {
        await storage.deleteAllData();
      } else if (Platform.isIOS) {
        await storage.removeDataModifiedSince(
          dataTypes: WebsiteDataType.ALL,
          date: DateTime.fromMillisecondsSinceEpoch(0),
        );
      }
    });
    await _step('Web-Cache', InAppWebViewController.clearAllCache);

    await _step('Datenbank', DatabaseService.instance.deleteDatabase);
    await _step('Zugangsdaten', CredentialService.instance.clearAll);
    await _step('Einstellungen', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    });

    for (final provider in <ProviderOrFamily>[
      todoProvider,
      appSettingsProvider,
      customAppsProvider,
      chatStateProvider,
      userProvider,
      settingsProvider,
    ]) {
      ref.invalidate(provider);
    }
    logger.info('App zurückgesetzt');
  }
}
