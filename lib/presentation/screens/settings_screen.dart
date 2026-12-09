/// BBZ Cloud Mobile - Mehr (Einstellungen)
///
/// Bereich „Mehr“ der Startseite: Konto, Darstellung, Chat, Hilfe, Über
/// und Zurücksetzen. Liegt in der HomeShell, schließt also nie selbst eine
/// Seite.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:bbzcloud_mobil/core/constants/app_config.dart';
import 'package:bbzcloud_mobil/core/constants/app_strings.dart';
import 'package:bbzcloud_mobil/data/models/user.dart';
import 'package:bbzcloud_mobil/presentation/providers/app_info_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/settings_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/user_provider.dart';
import 'package:bbzcloud_mobil/presentation/screens/apps_manage_screen.dart';
import 'package:bbzcloud_mobil/presentation/screens/credentials_screen.dart';
import 'package:bbzcloud_mobil/presentation/screens/log_viewer_screen.dart';
import 'package:bbzcloud_mobil/services/account_service.dart';
import 'package:bbzcloud_mobil/services/reset_service.dart';

const _schoolWebsite = 'https://www.bbz-rd-eck.de';

/// Initialen aus „vorname.nachname@…“ (höchstens zwei Buchstaben).
String initialsForEmail(String email) {
  final local = email.split('@').first;
  final parts = local
      .split(RegExp(r'[._\-\s]+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  final first = parts.first[0];
  final second = parts.length > 1 ? parts[1][0] : '';
  return (first + second).toUpperCase();
}

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  // Eigener Messenger, damit Meldungen nicht unter der Navigationsleiste
  // der Startseite liegen.
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  void _snack(String text) {
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  /// Zeigt einen Hinweis „bitte warten“, solange [task] läuft.
  Future<void> _withProgress(String text, Future<void> Function() task) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(width: 20),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      ),
    );
    try {
      await task();
    } finally {
      navigator.pop();
    }
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text(AppStrings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: destructive
                  ? FilledButton.styleFrom(
                      backgroundColor: scheme.error,
                      foregroundColor: scheme.onError,
                    )
                  : null,
              child: Text(action),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  Future<void> _reconnectChat() async {
    final ok = await _confirm(
      title: 'Chat neu anmelden?',
      body: 'Das Gerät wird beim Chat ab- und wieder angemeldet. Das hilft, '
          'wenn der Chat nicht lädt oder dich nicht anmeldet.',
      action: 'Neu anmelden',
    );
    if (!ok || !mounted) return;
    await _withProgress('Abmelden …', () async {
      try {
        await AccountService.signOutOfChat().timeout(
          const Duration(seconds: 8),
        );
      } catch (_) {
        // Lokal geht es trotzdem weiter: Der Chat meldet sich neu an.
      }
    });
    if (!mounted) return;
    // Der Chat verwirft seine Sitzung und meldet sich neu an.
    ref.read(chatSessionRevisionProvider.notifier).state++;
    _snack('Der Chat meldet sich neu an.');
  }

  Future<void> _reset() async {
    final ok = await _confirm(
      title: 'App zurücksetzen?',
      body: 'Zugangsdaten, Einstellungen, Aufgaben und alle Anmeldungen in '
          'den Apps werden von diesem Gerät gelöscht. Das lässt sich nicht '
          'rückgängig machen.',
      action: 'Zurücksetzen',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _withProgress(
      'App wird zurückgesetzt …',
      () => ResetService.resetApp(ref),
    );
  }

  /// Benachrichtigungen zu neuen Nachrichten kommen über die schul.cloud-App.
  Future<void> _openSchulCloudApp() async {
    final url = Theme.of(context).platform == TargetPlatform.iOS
        ? AppConfig.schulCloudAppStoreUrl
        : AppConfig.schulCloudPlayStoreUrl;
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) _snack(AppStrings.browserOpenFailed);
  }

  Future<void> _openWebsite() async {
    final ok = await launchUrl(
      Uri.parse(_schoolWebsite),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) _snack(AppStrings.browserOpenFailed);
  }

  void _showAbout(String version) {
    showAboutDialog(
      context: context,
      applicationName: AppConfig.appName,
      applicationVersion: version.isEmpty ? null : 'Version $version',
      applicationIcon: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.asset('assets/icon.png', width: 48, height: 48),
      ),
      applicationLegalese: 'BBZ Rendsburg-Eckernförde',
      children: const [
        SizedBox(height: 16),
        Text(
          'Chat, Lernplattformen und Werkzeuge der Schule in einer App. '
          'Zugangsdaten bleiben verschlüsselt auf diesem Gerät.',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider).valueOrNull;
    final settings = ref.watch(settingsProvider).valueOrNull;
    final dynamicSupported =
        ref.watch(dynamicColorSupportedProvider).valueOrNull ?? false;
    final version = ref.watch(appVersionLabelProvider);
    final scheme = Theme.of(context).colorScheme;

    return ScaffoldMessenger(
      key: _messenger,
      child: Scaffold(
        appBar: AppBar(title: const Text('Mehr')),
        body: settings == null
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    children: [
                      if (user != null)
                        _ProfileCard(
                          user: user,
                          onTap: () => _push(const CredentialsScreen()),
                        ),
                      _Group(
                        title: AppStrings.account,
                        children: [
                          ListTile(
                            leading: const Icon(Icons.key_outlined),
                            title: const Text('Zugangsdaten'),
                            subtitle: const Text(
                              'Passwörter für Schulkonto, WebUntis und mehr',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _push(const CredentialsScreen()),
                          ),
                          ListTile(
                            leading: const Icon(Icons.apps_outlined),
                            title: const Text('Apps verwalten'),
                            subtitle: const Text(
                              'Reihenfolge, Sichtbarkeit, eigene Apps',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _push(const AppsManageScreen()),
                          ),
                        ],
                      ),
                      _Group(
                        title: AppStrings.appearance,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                            child: SizedBox(
                              width: double.infinity,
                              child: SegmentedButton<AppThemeMode>(
                                showSelectedIcon: false,
                                segments: const [
                                  ButtonSegment(
                                    value: AppThemeMode.light,
                                    icon: Icon(Icons.light_mode_outlined),
                                    label: Text(AppStrings.themeLight),
                                  ),
                                  ButtonSegment(
                                    value: AppThemeMode.dark,
                                    icon: Icon(Icons.dark_mode_outlined),
                                    label: Text(AppStrings.themeDark),
                                  ),
                                  ButtonSegment(
                                    value: AppThemeMode.system,
                                    icon: Icon(Icons.brightness_auto_outlined),
                                    label: Text(AppStrings.themeSystem),
                                  ),
                                ],
                                selected: {settings.theme},
                                onSelectionChanged: (s) => ref
                                    .read(settingsProvider.notifier)
                                    .setTheme(s.first),
                              ),
                            ),
                          ),
                          if (dynamicSupported)
                            SwitchListTile(
                              secondary: const Icon(Icons.palette_outlined),
                              title: const Text('Systemfarben'),
                              subtitle: const Text(
                                'Farben des Hintergrundbilds statt BBZ-Blau',
                              ),
                              value: settings.useDynamicColor,
                              onChanged: (v) => ref
                                  .read(settingsProvider.notifier)
                                  .setUseDynamicColor(v),
                            ),
                          _ZoomTile(zoom: settings.webviewZoom),
                        ],
                      ),
                      _Group(
                        title: 'Chat',
                        children: [
                          ListTile(
                            leading:
                                const Icon(Icons.notifications_outlined),
                            title: const Text('Benachrichtigungen'),
                            subtitle: const Text(
                              'Für neue Nachrichten die schul.cloud-App '
                              'installieren',
                            ),
                            trailing: const Icon(Icons.open_in_new, size: 20),
                            onTap: _openSchulCloudApp,
                          ),
                          ListTile(
                            leading: const Icon(Icons.sync_lock_outlined),
                            title: const Text('Chat neu anmelden'),
                            subtitle: const Text(
                              'Wenn der Chat nicht lädt oder dich nicht '
                              'anmeldet',
                            ),
                            onTap: _reconnectChat,
                          ),
                        ],
                      ),
                      _Group(
                        title: 'Aufgaben',
                        children: [
                          ListTile(
                            leading: const Icon(Icons.alarm_outlined),
                            title: const Text('Erinnerungen'),
                            subtitle: const Text(
                              'Benachrichtigungen in den Systemeinstellungen '
                              'erlauben',
                            ),
                            trailing: const Icon(Icons.open_in_new, size: 20),
                            onTap: openAppSettings,
                          ),
                        ],
                      ),
                      _Group(
                        title: 'Hilfe',
                        children: [
                          ListTile(
                            leading: const Icon(Icons.receipt_long_outlined),
                            title: const Text('Protokoll'),
                            subtitle: const Text(
                              'Für die Fehlersuche: ansehen, kopieren, teilen',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _push(const LogViewerScreen()),
                          ),
                          ListTile(
                            leading: const Icon(Icons.language),
                            title: const Text('Website der Schule'),
                            subtitle: const Text('www.bbz-rd-eck.de'),
                            trailing: const Icon(Icons.open_in_new, size: 20),
                            onTap: _openWebsite,
                          ),
                          ListTile(
                            leading: const Icon(Icons.info_outline),
                            title: const Text(AppConfig.appName),
                            subtitle: Text(
                              version.isEmpty
                                  ? AppStrings.about
                                  : '${AppStrings.version} $version',
                            ),
                            onTap: () => _showAbout(version),
                          ),
                        ],
                      ),
                      _Group(
                        children: [
                          ListTile(
                            leading: Icon(
                              Icons.restart_alt,
                              color: scheme.error,
                            ),
                            title: Text(
                              'App zurücksetzen',
                              style: TextStyle(color: scheme.error),
                            ),
                            subtitle: const Text(
                              'Löscht alle Daten der App auf diesem Gerät',
                            ),
                            onTap: _reset,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user, required this.onTap});

  final User user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      color: scheme.primaryContainer,
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(top: 8, bottom: 8),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                child: Text(
                  initialsForEmail(user.email),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: scheme.onPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.role.displayName,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onPrimaryContainer),
            ],
          ),
        ),
      ),
    );
  }
}

/// Gruppe von Einträgen auf einer Karte, mit Überschrift.
class _Group extends StatelessWidget {
  const _Group({this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: Text(
              title!,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          )
        else
          const SizedBox(height: 20),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        ),
      ],
    );
  }
}

/// Zoom der WebViews. Der Regler ändert die Anzeige sofort, gespeichert
/// (und auf Chat und Apps angewandt) wird erst beim Loslassen.
class _ZoomTile extends ConsumerStatefulWidget {
  const _ZoomTile({required this.zoom});

  final int zoom;

  @override
  ConsumerState<_ZoomTile> createState() => _ZoomTileState();
}

class _ZoomTileState extends ConsumerState<_ZoomTile> {
  double? _dragging;

  void _save(int value) {
    ref.read(settingsProvider.notifier).setWebviewZoom(value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = (_dragging ?? widget.zoom.toDouble())
        .clamp(kMinWebviewZoom.toDouble(), kMaxWebviewZoom.toDouble());
    final shown = value.round();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.text_fields,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppStrings.webviewZoom,
                      style: theme.textTheme.bodyLarge,
                    ),
                    Text(
                      AppStrings.webviewZoomHint,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Text('$shown %', style: theme.textTheme.titleSmall),
              const SizedBox(width: 8),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Slider(
                  min: kMinWebviewZoom.toDouble(),
                  max: kMaxWebviewZoom.toDouble(),
                  divisions: (kMaxWebviewZoom - kMinWebviewZoom) ~/ 10,
                  value: value,
                  label: '$shown %',
                  onChanged: (v) => setState(() => _dragging = v),
                  onChangeEnd: (v) {
                    setState(() => _dragging = null);
                    _save(v.round());
                  },
                ),
              ),
              IconButton(
                tooltip: 'Standard ($kDefaultWebviewZoom %)',
                onPressed: widget.zoom == kDefaultWebviewZoom
                    ? null
                    : () => _save(kDefaultWebviewZoom),
                icon: const Icon(Icons.restart_alt),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
