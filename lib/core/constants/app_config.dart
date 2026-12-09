/// BBZ Cloud Mobile - Konfiguration
///
/// Die Versionsnummer steht nur in `pubspec.yaml` und wird zur Laufzeit
/// über `appInfoProvider` gelesen.
library;

class AppConfig {
  AppConfig._();

  static const String appName = 'BBZ Cloud';
  static const String storagePrefix = 'bbzcloud_';
  static const String databaseName = 'bbzcloud.db';
  static const int databaseVersion = 1;

  // UI Configuration
  static const int toastDuration = 3000; // milliseconds
  static const int loadingTimeout = 30000; // milliseconds
  static const bool hapticFeedback = true;
  static const int animationDuration = 300; // milliseconds

  // Browser Configuration
  static const String toolbarColor = '#3880ff';
  static const bool showTitle = true;
  static const bool enableShare = true;
  static const bool enableReaderMode = false;

  // Chat (stashcat-chat) – becomes the new home screen.
  // Hosted centrally on the BBZ infrastructure; the `?bridge=mobile`
  // flag puts the React client into mobile mode (siehe
  // docs/STASHCAT_CHAT_INTEGRATION.md).
  static const String chatBaseUrl = 'https://chat.bbz-rd-eck.com';
  static const String chatBridgeQuery = '?bridge=mobile';
  static const String chatUrl = '$chatBaseUrl/$chatBridgeQuery';
  static const String chatAppId = 'bbz_chat';

  // Benachrichtigungen zu Chat-Nachrichten kommen über die schul.cloud-App.
  static const String schulCloudPlayStoreUrl =
      'https://play.google.com/store/apps/details?id=de.heinekingmedia.schulcloud';
  static const String schulCloudAppStoreUrl =
      'https://apps.apple.com/de/app/schul-cloud/id1341574697';
}

/// User Roles
enum UserRole {
  student('student', 'Schüler/in'),
  teacher('teacher', 'Lehrkraft'),
  admin('admin', 'Administrator');

  const UserRole(this.value, this.displayName);

  final String value;
  final String displayName;

  static UserRole fromString(String value) {
    return UserRole.values.firstWhere(
      (role) => role.value == value,
      orElse: () => UserRole.student,
    );
  }

  /// Wie in der Desktop-App: Lehrkräfte haben eine Adresse
  /// `@bbz-rd-eck.de`, alle anderen (z. B. `@sus.bbz-rd-eck.de`) sind
  /// Schüler:innen.
  static UserRole forEmail(String email) {
    return email.trim().toLowerCase().endsWith('@bbz-rd-eck.de')
        ? UserRole.teacher
        : UserRole.student;
  }
}

/// Theme Modes
enum AppThemeMode {
  light('light', 'Hell'),
  dark('dark', 'Dunkel'),
  system('system', 'System');

  const AppThemeMode(this.value, this.displayName);

  final String value;
  final String displayName;

  static AppThemeMode fromString(String value) {
    return AppThemeMode.values.firstWhere(
      (theme) => theme.value == value,
      orElse: () => AppThemeMode.system,
    );
  }
}
