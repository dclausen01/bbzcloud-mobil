/// BBZ Cloud Mobile - Zugangsdaten-Speicher
///
/// Liegt im sicheren Speicher des Geräts (Android Keystore / iOS Keychain).
library;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:bbzcloud_mobil/core/constants/app_config.dart';
import 'package:bbzcloud_mobil/core/constants/app_strings.dart';
import 'package:bbzcloud_mobil/core/utils/app_logger.dart';
import 'package:bbzcloud_mobil/data/models/credentials.dart';

class CredentialService {
  CredentialService._internal();
  static final CredentialService instance = CredentialService._internal();

  final _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  /// Speichert alle Felder. Leere oder `null`-Felder werden gelöscht –
  /// bei den Zusatz-Passwörtern heißt das meist "wie Hauptpasswort" (siehe
  /// [Credentials]).
  Future<void> saveCredentials(Credentials c) async {
    await _put(StorageKeys.credentialEmail, c.email?.trim());
    await _put(StorageKeys.credentialPassword, c.password);
    await _putUnlessMain(
      StorageKeys.credentialSecurityPassword,
      c.securityPassword,
      c.password,
    );
    // BBB hat ein eigenes Konto: auch ein gleiches Passwort bleibt stehen.
    await _put(StorageKeys.credentialBbbPassword, c.bbbPassword);
    await _put(
      StorageKeys.credentialWebuntisUsername,
      c.webuntisUsername?.trim(),
    );
    // Lehrkräfte haben in WebUntis ein eigenes Passwort: auch ein gleiches
    // bleibt stehen.
    if (c.isTeacher) {
      await _put(StorageKeys.credentialWebuntisPassword, c.webuntisPassword);
    } else {
      await _putUnlessMain(
        StorageKeys.credentialWebuntisPassword,
        c.webuntisPassword,
        c.password,
      );
    }
    await _put(
      StorageKeys.credentialSchulportalUsername,
      c.schulportalUsername?.trim(),
    );
    await _putUnlessMain(
      StorageKeys.credentialSchulportalPassword,
      c.schulportalPassword,
      c.password,
    );
  }

  Future<Credentials> loadCredentials() async {
    final all = await _storage.readAll();
    String? get(String key) {
      final v = all[key];
      return (v == null || v.isEmpty) ? null : v;
    }

    return Credentials(
      email: get(StorageKeys.credentialEmail),
      password: get(StorageKeys.credentialPassword),
      securityPassword: get(StorageKeys.credentialSecurityPassword),
      bbbPassword: get(StorageKeys.credentialBbbPassword),
      webuntisUsername: get(StorageKeys.credentialWebuntisUsername),
      webuntisPassword: get(StorageKeys.credentialWebuntisPassword),
      schulportalUsername: get(StorageKeys.credentialSchulportalUsername),
      schulportalPassword: get(StorageKeys.credentialSchulportalPassword),
    );
  }

  Future<String?> loadEmail() =>
      _storage.read(key: StorageKeys.credentialEmail);

  /// Einmalige Umstellung auf das Format von 2.0.0.
  ///
  /// Bis 1.3 hat die App das Hauptpasswort als Kopie in die Felder für
  /// BBB, WebUntis und Chat-Verschlüsselung geschrieben. Diese Kopien
  /// veralten beim Passwortwechsel. Gleiche Kopien werden deshalb gelöscht
  /// ("wie Hauptpasswort"). BBB und WebUntis bei Lehrkräften bleiben, weil
  /// es dort keinen Rückgriff auf das Hauptpasswort gibt. Außerdem war der WebUntis-Benutzername eine
  /// E-Mail-Adresse – die ist bei WebUntis nie richtig und wird verworfen.
  Future<void> migrate() async {
    try {
      final all = await _storage.readAll();
      if (all[StorageKeys.credentialsVersion] == '2') return;

      final main = all[StorageKeys.credentialPassword];
      final teacher =
          UserRole.forEmail(all[StorageKeys.credentialEmail] ?? '') ==
          UserRole.teacher;
      for (final key in [
        StorageKeys.credentialSecurityPassword,
        if (!teacher) StorageKeys.credentialWebuntisPassword,
      ]) {
        final v = all[key];
        if (v == null || v.isEmpty || v == main) {
          await _storage.delete(key: key);
        }
      }

      final oldUntis = all[StorageKeys.legacyCredentialWebuntisEmail];
      if (oldUntis != null &&
          oldUntis.isNotEmpty &&
          !oldUntis.contains('@') &&
          (all[StorageKeys.credentialWebuntisUsername] ?? '').isEmpty) {
        await _storage.write(
          key: StorageKeys.credentialWebuntisUsername,
          value: oldUntis,
        );
      }
      await _storage.delete(key: StorageKeys.legacyCredentialWebuntisEmail);

      await _storage.write(key: StorageKeys.credentialsVersion, value: '2');
      logger.info('Zugangsdaten auf Format 2 umgestellt');
    } catch (e, st) {
      logger.error('Umstellung der Zugangsdaten fehlgeschlagen', e, st);
    }
  }

  /// Löscht alles im sicheren Speicher (Zugangsdaten und Chat-Token).
  Future<void> clearAll() => _storage.deleteAll();

  Future<bool> hasCredentials() async {
    final email = await loadEmail();
    return email != null && email.isNotEmpty;
  }

  // --- Chat-Token -----------------------------------------------------------

  /// Langlebiges Token von /api/auth/mobile-login.
  Future<void> saveChatMobileToken(String token) =>
      _storage.write(key: StorageKeys.chatMobileToken, value: token);

  Future<String?> loadChatMobileToken() =>
      _storage.read(key: StorageKeys.chatMobileToken);

  Future<void> deleteChatMobileToken() =>
      _storage.delete(key: StorageKeys.chatMobileToken);

  // --- intern -------------------------------------------------------------------

  Future<void> _put(String key, String? value) async {
    if (value == null || value.isEmpty) {
      await _storage.delete(key: key);
    } else {
      await _storage.write(key: key, value: value);
    }
  }

  /// Ein Zusatz-Passwort, das dem Hauptpasswort gleicht, wird nicht
  /// gespeichert – sonst veraltet es beim nächsten Passwortwechsel.
  Future<void> _putUnlessMain(String key, String? value, String? main) =>
      _put(key, value == main ? null : value);
}
