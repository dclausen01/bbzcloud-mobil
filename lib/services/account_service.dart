/// BBZ Cloud Mobile - Konto
///
/// Speichert Zugangsdaten, hält Profil und Rolle aktuell und meldet das
/// Gerät beim Chat an. Wird von Einrichtung und Zugangsdaten-Seite genutzt.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/core/constants/app_config.dart';
import 'package:bbzcloud_mobil/core/utils/app_logger.dart';
import 'package:bbzcloud_mobil/data/models/credentials.dart';
import 'package:bbzcloud_mobil/data/models/user.dart';
import 'package:bbzcloud_mobil/data/services/chat_auth_service.dart';
import 'package:bbzcloud_mobil/data/services/credential_service.dart';
import 'package:bbzcloud_mobil/presentation/providers/user_provider.dart';
import 'package:bbzcloud_mobil/services/push_service.dart';

/// Wird bei jeder Änderung der Zugangsdaten hochgezählt. Offene Apps setzen
/// daraufhin ihre Anmeldesperre zurück und versuchen es erneut.
final credentialsRevisionProvider = StateProvider<int>((ref) => 0);

/// Wird hochgezählt, wenn sich das Chat-Konto geändert hat (neue
/// Anmeldung nach geänderten Zugangsdaten). Der Chat verwirft daraufhin
/// seine alte Sitzung und meldet sich neu an.
final chatSessionRevisionProvider = StateProvider<int>((ref) => 0);

enum ChatSignInResult {
  ok,

  /// Der Chat-Server hat die Zugangsdaten abgelehnt.
  rejected,

  /// Keine Verbindung.
  offline,

  /// Anderer Fehler (Server, Antwort unlesbar).
  failed,

  /// Keine vollständigen Zugangsdaten.
  skipped;

  String get message => switch (this) {
    ok => 'Angemeldet',
    rejected =>
      'Der Chat hat die Anmeldung abgelehnt. Stimmen E-Mail '
          'und Passwort (bzw. Verschlüsselungskennwort)?',
    offline =>
      'Keine Verbindung zum Chat. Die Anmeldung wird beim '
          'nächsten Öffnen des Chats nachgeholt.',
    failed =>
      'Der Chat ist gerade nicht erreichbar. Die Anmeldung '
          'wird beim nächsten Öffnen des Chats nachgeholt.',
    skipped => 'Ohne Passwort ist keine automatische Anmeldung möglich.',
  };
}

class AccountService {
  AccountService._();

  /// Holt ein neues Chat-Token und registriert Push-Benachrichtigungen.
  static Future<ChatSignInResult> signInToChat(Credentials c) async {
    if (!c.hasAllCredentials) return ChatSignInResult.skipped;
    try {
      final token = await ChatAuthService.instance.mobileLogin(
        email: c.email!.trim(),
        password: c.password!,
        securityPassword: c.effectiveSecurityPassword,
      );
      await CredentialService.instance.saveChatMobileToken(token);
      unawaited(
        PushService.instance.requestPermissionAndRegister().catchError(
          (Object e) => logger.warning('Push-Registrierung: $e'),
        ),
      );
      return ChatSignInResult.ok;
    } on ChatAuthException catch (e) {
      final code = e.statusCode;
      if (code == 400 || code == 401 || code == 403) {
        return ChatSignInResult.rejected;
      }
      return ChatSignInResult.failed;
    } on SocketException {
      return ChatSignInResult.offline;
    } on TimeoutException {
      return ChatSignInResult.offline;
    } catch (e) {
      logger.warning('Chat-Anmeldung fehlgeschlagen: $e');
      return ChatSignInResult.failed;
    }
  }

  /// Speichert [next] und passt das Profil an. Meldet beim Chat neu an,
  /// wenn sich E-Mail, Passwort oder Verschlüsselungskennwort geändert
  /// haben (oder noch kein Token existiert).
  ///
  /// Gibt `null` zurück, wenn keine neue Chat-Anmeldung nötig war.
  static Future<ChatSignInResult?> saveCredentials(
    WidgetRef ref,
    Credentials next,
  ) async {
    // Vor dem ersten await holen: Die aufrufende Seite kann sich
    // schließen, solange gespeichert und angemeldet wird.
    final credentialsRevision = ref.read(credentialsRevisionProvider.notifier);
    final chatRevision = ref.read(chatSessionRevisionProvider.notifier);
    final users = ref.read(userProvider.notifier);
    final current = ref.read(userProvider).valueOrNull;

    final store = CredentialService.instance;
    final previous = await store.loadCredentials();
    await store.saveCredentials(next);
    credentialsRevision.state++;

    final email = next.email?.trim();
    if (email != null && email.isNotEmpty) {
      final now = DateTime.now();
      final User user = current == null
          ? User(
              email: email,
              role: UserRole.forEmail(email),
              createdAt: now,
              updatedAt: now,
            )
          : current.copyWith(
              email: email,
              role: UserRole.forEmail(email),
              updatedAt: now,
            );
      if (current == null ||
          current.email != user.email ||
          current.role != user.role) {
        await users.saveUser(user);
      }
    }

    final chatRelevantChange =
        previous.email != next.email ||
        previous.password != next.password ||
        previous.effectiveSecurityPassword != next.effectiveSecurityPassword;
    final hasToken = (await store.loadChatMobileToken())?.isNotEmpty ?? false;
    if (!chatRelevantChange && hasToken) return null;

    if (chatRelevantChange && hasToken) {
      // Das alte Token gehört evtl. zu einem anderen Konto: abmelden, damit
      // keine Benachrichtigungen des alten Kontos mehr ankommen.
      await signOutOfChat();
    }
    final result = await signInToChat(next);
    if (chatRelevantChange) {
      chatRevision.state++;
    }
    return result;
  }

  /// Meldet das Gerät beim Chat ab: Push-Token zuerst (dafür braucht der
  /// Server noch das Chat-Token), dann das Chat-Token selbst.
  static Future<void> signOutOfChat() async {
    try {
      await PushService.instance.unregister();
    } catch (e) {
      logger.warning('Push-Abmeldung fehlgeschlagen: $e');
    }
    final store = CredentialService.instance;
    final token = await store.loadChatMobileToken();
    if (token != null && token.isNotEmpty) {
      await ChatAuthService.instance.mobileLogout(token);
    }
    await store.deleteChatMobileToken();
  }
}
