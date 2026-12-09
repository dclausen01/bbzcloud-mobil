/// BBZ Cloud Mobile - Einstieg
library;

import 'package:dynamic_color/dynamic_color.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/core/constants/app_strings.dart';
import 'package:bbzcloud_mobil/core/theme/app_theme.dart';
import 'package:bbzcloud_mobil/core/utils/global_keys.dart';
import 'package:bbzcloud_mobil/data/services/credential_service.dart';
import 'package:bbzcloud_mobil/data/services/database_service.dart';
import 'package:bbzcloud_mobil/presentation/providers/settings_provider.dart';
import 'package:bbzcloud_mobil/presentation/screens/home_shell.dart';
import 'package:bbzcloud_mobil/presentation/screens/onboarding_screen.dart';
import 'package:bbzcloud_mobil/services/push_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Edge-to-Edge: WebView zeichnet bis unter die Statusbar/Nav-Bar.
  // Damit gibt env(safe-area-inset-top/bottom) im WebView die echte
  // System-Inset-Hoehe zurueck und der React-Chat kann sich selbst
  // korrekt einrichten (App-Bar mit safe-area-top, Composer mit
  // safe-area-bottom). Ohne diesen Aufruf liegen die Systembars ueber
  // der WebView und env() ist 0 -> Layout-Konflikte.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    // Status-Bar-Icons werden gleich vom Theme dynamisch gesetzt -
    // wir nehmen hier light als Default fuer den initialen Frame.
    statusBarIconBrightness: Brightness.dark,
  ));

  // Initialize database before starting the app.
  try {
    await DatabaseService.instance.database;
    debugPrint('✅ Database initialized successfully');
  } catch (e) {
    debugPrint('❌ Database initialization error: $e');
  }

  // Zugangsdaten aus 1.x auf das neue Format umstellen (einmalig).
  await CredentialService.instance.migrate();

  // Firebase – swallows initialization errors so the app still boots
  // when google-services.json is missing (e.g. on web/desktop dev).
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('Firebase init failed (continuing without push): $e');
  }

  // Shared ProviderContainer so PushService can push state into the same
  // Riverpod scope the UI watches.
  final container = ProviderContainer();
  try {
    await PushService.instance.init(container);
  } catch (e) {
    debugPrint('PushService init failed: $e');
  }

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const BBZCloudApp(),
    ),
  );
}

class BBZCloudApp extends ConsumerWidget {
  const BBZCloudApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);
    final themeMode = ref.watch(themeModeProvider);
    final useDynamic = ref.watch(useDynamicColorProvider);

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final system =
            useDynamic && lightDynamic != null && darkDynamic != null;
        return _app(
          ref,
          settingsAsync: settingsAsync,
          themeMode: themeMode,
          light: AppTheme.light(system ? lightDynamic.harmonized() : null),
          dark: AppTheme.dark(system ? darkDynamic.harmonized() : null),
        );
      },
    );
  }

  Widget _app(
    WidgetRef ref, {
    required AsyncValue<SettingsState> settingsAsync,
    required ThemeMode themeMode,
    required ThemeData light,
    required ThemeData dark,
  }) {
    return MaterialApp(
      title: AppStrings.appTitle,
      debugShowCheckedModeBanner: false,
      // Globaler Navigator-Key, damit Services ohne BuildContext
      // (z.B. ChatBridge.openExternal fuer OnlyOffice-URLs) eine
      // Route pushen koennen.
      navigatorKey: rootNavigatorKey,
      // Für Meldungen, die eine Seite überleben (z. B. ein Download, der
      // fertig wird, nachdem die App-Seite geschlossen wurde).
      scaffoldMessengerKey: rootScaffoldMessengerKey,

      // Localization
      locale: const Locale('de', 'DE'),
      supportedLocales: const [
        Locale('de', 'DE'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],

      // Theme
      theme: light,
      darkTheme: dark,
      themeMode: themeMode,
      builder: (context, child) =>
          _SystemBars(child: child ?? const SizedBox.shrink()),

      // Home - Show loading, welcome or home screen
      home: settingsAsync.when(
        data: (settings) => settings.isFirstLaunch
            ? const OnboardingScreen()
            : const HomeShell(),
        loading: () => const Scaffold(
          body: Center(
            child: CircularProgressIndicator(),
          ),
        ),
        error: (error, stack) => Scaffold(
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 16),
                Text('Fehler beim Laden: $error'),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => ref.refresh(settingsProvider),
                  child: const Text('Erneut versuchen'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Symbole in Status- und Navigationsleiste passend zum Design. Seiten mit
/// AppBar setzen das selbst; der Chat hat keine und zeichnet bis unter die
/// Statusleiste. Ohne das blieben die Symbole im dunklen Design dunkel.
class _SystemBars extends StatelessWidget {
  const _SystemBars({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final icons = dark ? Brightness.light : Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: icons,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: icons,
      ),
      child: child,
    );
  }
}
