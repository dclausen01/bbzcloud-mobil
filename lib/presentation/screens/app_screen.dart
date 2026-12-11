/// BBZ Cloud Mobile - Eine App mit Werkzeugleiste
///
/// Rahmen um [AppWebView]: Titel, Fortschritt, Neu laden, Menü (Vorwärts,
/// Startseite, Im Browser öffnen, Link kopieren) und der Hinweis, wenn die
/// automatische Anmeldung gestoppt wurde.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/core/utils/menu_diagnostics.dart';
import 'package:bbzcloud_mobil/core/utils/web_url_utils.dart';
import 'package:bbzcloud_mobil/presentation/screens/credentials_screen.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_webview.dart';
import 'package:bbzcloud_mobil/services/login/login_guard.dart';

class AppScreen extends ConsumerStatefulWidget {
  const AppScreen({
    super.key,
    required this.controller,
    this.ownsController = true,
    this.active = true,
    this.onClose,
    this.onQuit,
    this.handlesBack = true,
    this.closeIcon = Icons.arrow_back,
    this.onSplit,
    this.onEndSplit,
  });

  final AppWebViewController controller;

  /// Controller beim Schließen entsorgen? (Nicht bei offen gehaltenen Apps.)
  final bool ownsController;
  final bool active;

  /// Statt `Navigator.pop`, z. B. bei offen gehaltenen Apps: ausblenden.
  final VoidCallback? onClose;

  /// Beendet eine offen gehaltene App (Menüpunkt „App schließen“).
  final VoidCallback? onQuit;

  /// Zurück-Taste selbst behandeln. Aus bei offen gehaltenen Apps: Dort
  /// reicht die Startseite die Taste weiter.
  final bool handlesBack;
  final IconData closeIcon;

  /// Tablet: Knopf und Menüpunkt „Bildschirm teilen …“.
  final VoidCallback? onSplit;

  /// Steht die App im geteilten Bildschirm: Knopf und Menüpunkt „Teilung
  /// beenden“.
  final VoidCallback? onEndSplit;

  /// Öffnet eine beliebige Seite (Links aus dem Chat, OnlyOffice, neue
  /// Fenster) ohne automatische Anmeldung.
  static Future<void> openUrl(
    BuildContext context, {
    required String url,
    String? title,
    bool desktopUserAgent = false,
    int? windowId,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AppScreen(
          closeIcon: Icons.close,
          controller: AppWebViewController.forUrl(
            url,
            title: title,
            desktopUserAgent: desktopUserAgent,
            windowId: windowId,
          ),
        ),
      ),
    );
  }

  @override
  ConsumerState<AppScreen> createState() => _AppScreenState();
}

class _AppScreenState extends ConsumerState<AppScreen> {
  AppWebViewController get c => widget.controller;

  @override
  void dispose() {
    MenuDiagnostics.log('AppScreen weg (${c.id})');
    if (widget.ownsController) c.dispose();
    super.dispose();
  }

  void _close() {
    if (widget.onClose != null) {
      widget.onClose!();
      return;
    }
    // Nicht `maybePop`: Das landet in unserem eigenen PopScope
    // (`canPop: false`) und damit wieder in [_onBack]. Das Kreuz blätterte
    // dann nur zurück (bei Anmeldeseiten sah das aus wie „nichts passiert“)
    // oder lief ohne Verlauf im Kreis.
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final navigator = Navigator.of(context);
    if (route.isCurrent) {
      navigator.pop();
    } else {
      // Z. B. window.close() eines Fensters, über dem noch ein weiteres liegt.
      navigator.removeRoute(route);
    }
  }

  Future<void> _onBack() async {
    if (await c.goBack()) return;
    if (mounted) _close();
  }

  void _openWindow(CreateWindowAction action) {
    final url = action.request.url?.toString();
    AppScreen.openUrl(
      context,
      url: (url == null || url.isEmpty) ? 'about:blank' : url,
      windowId: action.windowId,
    );
  }

  Future<void> _menu(_MenuAction action) async {
    final messenger = ScaffoldMessenger.of(context);
    switch (action) {
      case _MenuAction.forward:
        await c.goForward();
      case _MenuAction.top:
        await c.scrollToTop();
      case _MenuAction.home:
        await c.goHome();
      case _MenuAction.browser:
        if (!await c.openExternally()) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Browser konnte nicht geöffnet werden'),
            ),
          );
        }
      case _MenuAction.copy:
        await Clipboard.setData(ClipboardData(text: c.url));
        messenger.showSnackBar(const SnackBar(content: Text('Link kopiert')));
      case _MenuAction.split:
        widget.onSplit?.call();
      case _MenuAction.endSplit:
        widget.onEndSplit?.call();
      case _MenuAction.quit:
        widget.onQuit?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final download = c.downloadProgress;
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: Icon(widget.closeIcon),
              // Offen gehaltene Apps werden nur ausgeblendet.
              tooltip: widget.onQuit != null && widget.closeIcon != Icons.close
                  ? 'Zurück'
                  : 'Schließen',
              onPressed: _close,
            ),
            titleSpacing: 0,
            // Wie die Statusleiste unter iOS: Antippen scrollt nach oben.
            title: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: c.scrollToTop,
              child: _Title(title: c.title, host: hostOf(c.url)),
            ),
            actions: [
              if (download != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      value: download > 0 ? download : null,
                    ),
                  ),
                ),
              // Tablet: Teilen direkt erreichbar, nicht nur im Menü.
              if (widget.onSplit != null)
                IconButton(
                  icon: const Icon(Icons.vertical_split_outlined),
                  tooltip: 'Bildschirm teilen',
                  onPressed: widget.onSplit,
                )
              else if (widget.onEndSplit != null)
                IconButton(
                  icon: const Icon(Icons.fullscreen),
                  tooltip: 'Teilung beenden',
                  onPressed: widget.onEndSplit,
                ),
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Neu laden',
                onPressed: c.reload,
              ),
              PopupMenuButton<_MenuAction>(
                // Unter dem Knopf, nicht darüber: Dann liegt kein Eintrag
                // unter dem Finger, der gerade den Knopf angetippt hat.
                position: PopupMenuPosition.under,
                onOpened: () => MenuDiagnostics.log('Menü auf (${c.id})'),
                onCanceled: () => MenuDiagnostics.log('Menü: onCanceled'),
                onSelected: (action) {
                  MenuDiagnostics.log('Menü: Auswahl ${action.name}');
                  _menu(action);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: _MenuAction.forward,
                    enabled: c.canGoForward,
                    child: const ListTile(
                      leading: Icon(Icons.arrow_forward),
                      title: Text('Vorwärts'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: _MenuAction.top,
                    child: ListTile(
                      leading: Icon(Icons.vertical_align_top),
                      title: Text('Nach oben'),
                      subtitle: Text('Oder auf den Titel tippen'),
                    ),
                  ),
                  if (c.definition != null)
                    const PopupMenuItem(
                      value: _MenuAction.home,
                      child: ListTile(
                        leading: Icon(Icons.home_outlined),
                        title: Text('Startseite der App'),
                      ),
                    ),
                  const PopupMenuItem(
                    value: _MenuAction.browser,
                    child: ListTile(
                      leading: Icon(Icons.open_in_browser),
                      title: Text('Im Browser öffnen'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: _MenuAction.copy,
                    child: ListTile(
                      leading: Icon(Icons.link),
                      title: Text('Link kopieren'),
                    ),
                  ),
                  if (widget.onSplit != null)
                    const PopupMenuItem(
                      value: _MenuAction.split,
                      child: ListTile(
                        leading: Icon(Icons.vertical_split_outlined),
                        title: Text('Bildschirm teilen …'),
                        subtitle: Text('Chat oder eine zweite App daneben'),
                      ),
                    ),
                  if (widget.onEndSplit != null)
                    const PopupMenuItem(
                      value: _MenuAction.endSplit,
                      child: ListTile(
                        leading: Icon(Icons.fullscreen),
                        title: Text('Teilung beenden'),
                        subtitle: Text('Nur diese App zeigen'),
                      ),
                    ),
                  if (widget.onQuit != null) ...[
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: _MenuAction.quit,
                      child: ListTile(
                        leading: Icon(Icons.power_settings_new),
                        title: Text('App schließen'),
                        subtitle: Text('Anmeldung und Seite verwerfen'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(2),
              child: c.loading
                  ? LinearProgressIndicator(
                      value: c.progress > 0.05 ? c.progress : null,
                      minHeight: 2,
                    )
                  : const SizedBox(height: 2),
            ),
          ),
          body: Column(
            children: [
              if (c.loginGuard != null)
                LoginStatusBanner(
                  guard: c.loginGuard!,
                  appTitle: c.title,
                  onRetry: c.reload,
                ),
              Expanded(
                // Edge-to-edge: Inhalte nicht unter die Navigationsleiste
                // des Systems legen.
                child: SafeArea(
                  top: false,
                  child: AppWebView(
                    controller: c,
                    active: widget.active,
                    onOpenWindow: _openWindow,
                    onCloseWindow: c.windowId != null ? _close : null,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (!widget.handlesBack) return content;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: content,
    );
  }
}

enum _MenuAction { forward, top, home, browser, copy, split, endSplit, quit }

class _Title extends StatelessWidget {
  const _Title({required this.title, required this.host});
  final String title;
  final String host;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, overflow: TextOverflow.ellipsis),
        if (host.isNotEmpty)
          Text(
            host,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// Hinweis, wenn die automatische Anmeldung angehalten wurde: eine schmale
/// Zeile, damit die Seite darunter Platz behält (z. B. zum Anmelden von
/// Hand). Ausgeblendet bleibt er, bis die Anmeldung wieder läuft.
class LoginStatusBanner extends StatefulWidget {
  const LoginStatusBanner({
    super.key,
    required this.guard,
    required this.appTitle,
    required this.onRetry,
  });

  final LoginGuard guard;
  final String appTitle;
  final VoidCallback onRetry;

  @override
  State<LoginStatusBanner> createState() => _LoginStatusBannerState();
}

class _LoginStatusBannerState extends State<LoginStatusBanner> {
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    widget.guard.addListener(_onGuard);
  }

  @override
  void didUpdateWidget(LoginStatusBanner old) {
    super.didUpdateWidget(old);
    if (old.guard != widget.guard) {
      old.guard.removeListener(_onGuard);
      widget.guard.addListener(_onGuard);
      _dismissed = false;
    }
  }

  @override
  void dispose() {
    widget.guard.removeListener(_onGuard);
    super.dispose();
  }

  /// Läuft die Anmeldung wieder, zeigt sich der nächste Stopp erneut.
  void _onGuard() {
    if (widget.guard.state == LoginGuardState.ready && _dismissed) {
      _dismissed = false;
    }
    setState(() {});
  }

  void _openCredentials() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const CredentialsScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.guard.state;
    if (state == LoginGuardState.ready || _dismissed) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final color = theme.colorScheme.onErrorContainer;
    final text = state == LoginGuardState.rejected
        ? '${widget.appTitle} hat die Anmeldung abgelehnt – bitte '
              'Zugangsdaten prüfen.'
        : 'Automatische Anmeldung gestoppt: mehrere Versuche ohne Erfolg.';
    return Material(
      key: const ValueKey('login-status-banner'),
      color: theme.colorScheme.errorContainer,
      child: SafeArea(
        top: false,
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Breit (Tablet): Knöpfe mit Text. Schmal: nur Symbole.
            final labels = constraints.maxWidth >= 600;
            Widget action(IconData icon, String label, VoidCallback onTap) {
              if (labels) {
                return TextButton.icon(
                  onPressed: onTap,
                  icon: Icon(icon, size: 18),
                  label: Text(label),
                  style: TextButton.styleFrom(
                    foregroundColor: color,
                    visualDensity: VisualDensity.compact,
                  ),
                );
              }
              return IconButton(
                onPressed: onTap,
                icon: Icon(icon, size: 20),
                tooltip: label,
                color: color,
                visualDensity: VisualDensity.compact,
              );
            }

            return Padding(
              padding: const EdgeInsets.only(left: 12, right: 4),
              child: Row(
                children: [
                  Icon(Icons.key_off_outlined, size: 18, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: color),
                    ),
                  ),
                  action(Icons.refresh, 'Erneut versuchen', widget.onRetry),
                  action(Icons.key_outlined, 'Zugangsdaten', _openCredentials),
                  IconButton(
                    onPressed: () => setState(() => _dismissed = true),
                    icon: const Icon(Icons.close, size: 20),
                    tooltip: 'Ausblenden',
                    color: color,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
