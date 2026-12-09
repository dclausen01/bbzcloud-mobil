/// BBZ Cloud Mobile - Lokale Benachrichtigungen
///
/// Richtet flutter_local_notifications ein. Die App zeigt nur noch
/// Erinnerungen für Aufgaben an ([ReminderService]). Benachrichtigungen zu
/// Chat-Nachrichten kommen über die schul.cloud-App.
///
/// Ein Tipp auf eine Erinnerung öffnet den Bereich „Aufgaben“, auch wenn
/// die App dafür erst starten muss.
library;

import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/core/utils/app_logger.dart';
import 'package:bbzcloud_mobil/presentation/providers/home_provider.dart';
import 'package:bbzcloud_mobil/services/reminder_service.dart';

/// Kanal der Chat-Benachrichtigungen aus 1.x. Wird beim Start entfernt,
/// damit er nicht mehr in den Systemeinstellungen steht.
const String _legacyChatChannelId = 'bbz_chat_messages';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  ProviderContainer? _container;
  bool _initialised = false;
  bool _ready = false;

  /// Das gemeinsame Plugin für lokale Benachrichtigungen.
  FlutterLocalNotificationsPlugin get plugin => _local;

  /// Ob [plugin] eingerichtet ist.
  bool get ready => _ready;

  /// Aus `main()` aufrufen. [container] ist der Riverpod-Container der App;
  /// über ihn wählt ein Tipp auf eine Erinnerung den Bereich „Aufgaben“.
  Future<void> init(ProviderContainer container) async {
    if (_initialised) return;
    _initialised = true;
    _container = container;

    try {
      const androidInit = AndroidInitializationSettings('ic_stat_notify');
      // iOS fragt erst nach, wenn jemand eine Erinnerung setzt.
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _local.initialize(
        const InitializationSettings(android: androidInit, iOS: iosInit),
        onDidReceiveNotificationResponse: (response) =>
            _handlePayload(response.payload),
      );
      final android = _local.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(ReminderService.channel);
      await android?.deleteNotificationChannel(_legacyChatChannelId);
      _ready = true;
    } catch (e) {
      logger.warning('Lokale Benachrichtigungen nicht verfügbar: $e');
      return;
    }

    // Die App wurde durch einen Tipp auf eine Erinnerung gestartet.
    try {
      final launch = await _local.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        _handlePayload(launch!.notificationResponse?.payload);
      }
    } catch (e) {
      logger.warning('getNotificationAppLaunchDetails failed: $e');
    }
  }

  void _handlePayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    try {
      final json = jsonDecode(payload);
      if (json is Map && json.containsKey('todo')) {
        _container?.read(homeControllerProvider).selectTab(HomeTab.todos);
      }
    } catch (_) {
      // Unbekannte Nutzlast (z. B. alte Chat-Benachrichtigung): ignorieren.
    }
  }
}
