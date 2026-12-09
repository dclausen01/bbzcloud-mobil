/// BBZ Cloud Mobile - Erinnerungen für Aufgaben
///
/// Plant lokale Benachrichtigungen über flutter_local_notifications. Die
/// Zeit wird als fester Zeitpunkt (UTC) übergeben, deshalb braucht es keine
/// Zeitzonen-Datenbank.
///
/// Android: ungenaue Wecker (`inexactAllowWhileIdle`). Sie brauchen keine
/// Sonderberechtigung, können sich im Energiesparmodus aber um einige
/// Minuten verschieben. Nach einem Neustart plant das Plugin sie neu
/// (Empfänger im AndroidManifest).
library;

import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'package:bbzcloud_mobil/core/utils/app_logger.dart';
import 'package:bbzcloud_mobil/data/models/todo.dart';
import 'package:bbzcloud_mobil/services/push_service.dart';

/// Schnittstelle, damit Tests ohne Plugin auskommen.
abstract class TodoReminderScheduler {
  /// Plant die Erinnerung der Aufgabe oder hebt sie auf, wenn keine mehr
  /// ansteht (erledigt, entfernt, in der Vergangenheit).
  Future<void> schedule(Todo todo);

  Future<void> cancel(Todo todo);

  /// Gleicht die geplanten Erinnerungen mit den Aufgaben ab.
  Future<void> sync(Iterable<Todo> todos);

  Future<void> cancelAll();
}

/// Nutzlast einer Erinnerung (für den Tipp auf die Benachrichtigung).
String reminderPayload(Todo todo) => jsonEncode({'todo': todo.id});

class ReminderService implements TodoReminderScheduler {
  ReminderService._();

  static final ReminderService instance = ReminderService._();

  static const channelId = 'bbz_todo_reminders';
  static const channelName = 'Aufgaben-Erinnerungen';
  static const channelDescription = 'Erinnerungen an deine Aufgaben.';

  static const AndroidNotificationChannel channel = AndroidNotificationChannel(
    channelId,
    channelName,
    description: channelDescription,
    importance: Importance.high,
  );

  static const NotificationDetails _details = NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      icon: 'ic_stat_notify',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
    ),
    iOS: DarwinNotificationDetails(),
  );

  FlutterLocalNotificationsPlugin get _plugin =>
      PushService.instance.localNotifications;

  bool get _ready => PushService.instance.localNotificationsReady;

  /// Ob Erinnerungen auf diesem Gerät eingerichtet sind.
  bool get available => _ready;

  @override
  Future<void> schedule(Todo todo) async {
    if (!_ready) return;
    final at = todo.reminderAt;
    // Etwas Vorlauf: Ein Zeitpunkt in der Vergangenheit wirft im Plugin.
    if (at == null ||
        !todo.hasPendingReminderAt(
          DateTime.now().add(const Duration(seconds: 5)),
        )) {
      await cancel(todo);
      return;
    }
    try {
      await _plugin.zonedSchedule(
        todo.notificationId,
        'Aufgaben-Erinnerung',
        todo.text,
        tz.TZDateTime.from(at, tz.UTC),
        _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: reminderPayload(todo),
      );
    } catch (e) {
      logger.warning('Erinnerung konnte nicht geplant werden: $e');
    }
  }

  @override
  Future<void> cancel(Todo todo) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(todo.notificationId);
    } catch (e) {
      logger.warning('Erinnerung konnte nicht entfernt werden: $e');
    }
  }

  @override
  Future<void> sync(Iterable<Todo> todos) async {
    if (!_ready) return;
    final now = DateTime.now();
    final wanted = {
      for (final t in todos)
        if (t.hasPendingReminderAt(now)) t.notificationId: t,
    };
    try {
      // Geplant sind nur Erinnerungen; Chat-Benachrichtigungen werden
      // sofort gezeigt und tauchen hier nicht auf.
      for (final p in await _plugin.pendingNotificationRequests()) {
        if (!wanted.containsKey(p.id)) await _plugin.cancel(p.id);
      }
    } catch (e) {
      logger.warning('Geplante Erinnerungen nicht lesbar: $e');
    }
    for (final t in wanted.values) {
      await schedule(t);
    }
  }

  @override
  Future<void> cancelAll() async {
    if (!_ready) return;
    try {
      for (final p in await _plugin.pendingNotificationRequests()) {
        await _plugin.cancel(p.id);
      }
    } catch (e) {
      logger.warning('Erinnerungen konnten nicht entfernt werden: $e');
    }
  }

  /// Fragt bei Bedarf nach der Erlaubnis für Benachrichtigungen. Gibt
  /// zurück, ob Erinnerungen erscheinen können.
  Future<bool> ensurePermission() async {
    if (!_ready) return false;
    try {
      if (Platform.isAndroid) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        if (await android?.areNotificationsEnabled() ?? true) return true;
        return await android?.requestNotificationsPermission() ?? false;
      }
      if (Platform.isIOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        return await ios?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
    } catch (e) {
      logger.warning('Benachrichtigungs-Erlaubnis nicht abfragbar: $e');
    }
    return true;
  }
}
