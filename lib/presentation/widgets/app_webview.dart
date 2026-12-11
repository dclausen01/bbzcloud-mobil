/// BBZ Cloud Mobile - WebView für alle Apps
///
/// Eine Implementierung für Handy und Tablet (vorher zwei, die
/// auseinandergelaufen waren). Kümmert sich um:
///
/// * User-Agent (System-WebView + `BBZCloud/2`, Desktop für WebUntis und
///   OnlyOffice), Zoom, Seitenanpassungen,
/// * abgesicherte automatische Anmeldung (nur https, nur erlaubte Domains,
///   [LoginGuard]),
/// * Downloads, neue Fenster, externe Links, Kamera/Mikrofon,
/// * Absturz des Renderers, Ladefehler, Neuladen nach langer Pause.
///
/// Zustand und Befehle liegen im [AppWebViewController], damit Werkzeugleiste
/// und App-Wechsel ohne direkten Zugriff auf die WebView auskommen.
library;

import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:url_launcher/url_launcher.dart';

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/core/utils/app_logger.dart';
import 'package:bbzcloud_mobil/core/utils/menu_diagnostics.dart';
import 'package:bbzcloud_mobil/core/utils/web_url_utils.dart';
import 'package:bbzcloud_mobil/data/models/launcher_app.dart';
import 'package:bbzcloud_mobil/data/services/credential_service.dart';
import 'package:bbzcloud_mobil/presentation/providers/settings_provider.dart';
import 'package:bbzcloud_mobil/services/account_service.dart';
import 'package:bbzcloud_mobil/services/download_service.dart';
import 'package:bbzcloud_mobil/services/login/login_guard.dart';
import 'package:bbzcloud_mobil/services/login/login_scripts.dart';

/// Ladefehler der Hauptseite.
class PageLoadError {
  const PageLoadError(this.message, {this.offline = false});
  final String message;
  final bool offline;
}

class AppWebViewController extends ChangeNotifier {
  AppWebViewController({
    required this.id,
    required this.title,
    required this.initialUrl,
    this.definition,
    this.desktopUserAgent = false,
    this.windowId,
    this.color,
  }) : loginGuard = (definition?.hasAutoLogin ?? false)
           ? LoginGuard(
               maxSubmits: LoginScripts.maxSubmits(definition!.login),
               cooldownAfterSuccess: LoginScripts.cooldown(definition.login),
             )
           : null;

  factory AppWebViewController.forApp(LauncherApp app) {
    final d = app.definition;
    return AppWebViewController(
      id: app.id,
      title: app.title,
      initialUrl: app.url,
      definition: d,
      desktopUserAgent: d?.userAgent == UserAgentMode.desktop,
      color: app.color,
    );
  }

  /// Freie Seite ohne automatische Anmeldung (Links aus dem Chat,
  /// OnlyOffice, neue Fenster).
  factory AppWebViewController.forUrl(
    String url, {
    String? title,
    bool desktopUserAgent = false,
    int? windowId,
  }) {
    return AppWebViewController(
      id: 'page:${DateTime.now().microsecondsSinceEpoch}',
      title: title ?? hostOf(url),
      initialUrl: url,
      desktopUserAgent: desktopUserAgent || isOnlyOfficeUrl(url),
      windowId: windowId,
    );
  }

  final String id;
  final String title;
  final String initialUrl;
  final AppDefinition? definition;
  final bool desktopUserAgent;
  final Color? color;

  /// Gesetzt, wenn die Seite per `window.open` entstanden ist.
  final int? windowId;

  /// Nur bei Apps mit automatischer Anmeldung.
  final LoginGuard? loginGuard;

  InAppWebViewController? _web;
  bool _disposed = false;

  double _progress = 0;
  String? _url;
  String? _pageTitle;
  bool _canGoBack = false;
  bool _canGoForward = false;
  bool _signingIn = false;
  double? _downloadProgress;
  PageLoadError? _error;

  /// Seit wann die App nicht mehr sichtbar ist (für [AppDefinition.reloadAfterIdle]).
  DateTime? hiddenSince;

  double get progress => _progress;
  bool get loading => _progress < 1;
  String get url => _url ?? initialUrl;
  String? get pageTitle => _pageTitle;
  bool get canGoBack => _canGoBack;
  bool get canGoForward => _canGoForward;
  bool get signingIn => _signingIn;

  /// `null` = kein Download, sonst 0..1 (0 = unbekannte Größe).
  double? get downloadProgress => _downloadProgress;
  PageLoadError? get error => _error;
  bool get attached => _web != null;

  void _update(VoidCallback change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  Future<void> _refreshHistory() async {
    final web = _web;
    if (web == null) return;
    try {
      final back = await web.canGoBack();
      final forward = await web.canGoForward();
      if (back != _canGoBack || forward != _canGoForward) {
        _update(() {
          _canGoBack = back;
          _canGoForward = forward;
        });
      }
    } catch (_) {}
  }

  /// Eine Seite zurück. `false`, wenn es keine vorherige Seite gibt.
  Future<bool> goBack() async {
    final web = _web;
    if (web == null) return false;
    try {
      if (await web.canGoBack()) {
        await web.goBack();
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<void> goForward() async => _web?.goForward();

  /// Neu laden. Gilt als Eingriff der Person: die Anmeldesperre wird
  /// zurückgesetzt (wie in der Desktop-App).
  Future<void> reload() async {
    loginGuard?.reset();
    _update(() => _error = null);
    final web = _web;
    if (web == null) return;
    final current = await web.getUrl();
    if (current == null || current.toString() == 'about:blank') {
      await web.loadUrl(urlRequest: URLRequest(url: WebUri(initialUrl)));
    } else {
      await web.reload();
    }
  }

  Future<void> loadUrl(String url) async {
    _update(() => _error = null);
    await _web?.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
  }

  /// Zurück zur Startseite der App.
  Future<void> goHome() => loadUrl(initialUrl);

  /// Ganz nach oben – auch in inneren Listen und Frames der Seite. Der
  /// WebUntis-Stundenplan etwa startet abends bei der aktuellen Uhrzeit.
  Future<void> scrollToTop() async {
    try {
      await _web?.evaluateJavascript(source: _scrollToTopJs);
    } catch (e) {
      logger.warning('$id: nach oben scrollen fehlgeschlagen: $e');
    }
  }

  static const String _scrollToTopJs = '''
(function () {
  function toTop(doc) {
    try {
      doc.defaultView.scrollTo(0, 0);
      var all = doc.querySelectorAll('*');
      for (var i = 0; i < all.length; i++) {
        var el = all[i];
        if (el.scrollTop > 0) el.scrollTop = 0;
        if (el.tagName === 'IFRAME') {
          try { if (el.contentDocument) toTop(el.contentDocument); } catch (e) {}
        }
      }
    } catch (e) {}
  }
  toTop(document);
})();
''';

  Future<bool> openExternally() async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  void dispose() {
    _disposed = true;
    _web = null;
    loginGuard?.dispose();
    super.dispose();
  }
}

class AppWebView extends ConsumerStatefulWidget {
  const AppWebView({
    super.key,
    required this.controller,
    this.active = true,
    this.onOpenWindow,
    this.onCloseWindow,
  });

  final AppWebViewController controller;

  /// Sichtbar? Offen gehaltene Apps im Hintergrund sind `false`.
  final bool active;

  /// Neues Fenster (`target=_blank`, `window.open`).
  final void Function(CreateWindowAction action)? onOpenWindow;

  /// Die Seite hat `window.close()` aufgerufen.
  final VoidCallback? onCloseWindow;

  @override
  ConsumerState<AppWebView> createState() => _AppWebViewState();
}

class _AppWebViewState extends ConsumerState<AppWebView>
    with WidgetsBindingObserver {
  AppWebViewController get c => widget.controller;
  AppDefinition? get def => c.definition;

  /// Hochgezählt, wenn Android den Renderer beendet hat: neuer Key, neue
  /// Platform-View – sonst bleibt eine weiße Fläche stehen.
  int _epoch = 0;
  bool _desktopUa = false;
  Timer? _loginDebounce;
  Timer? _signingInTimeout;

  @override
  void initState() {
    super.initState();
    _desktopUa = c.desktopUserAgent;
    MenuDiagnostics.log('WebView neu (${c.id})');
    WidgetsBinding.instance.addObserver(this);
    c.loginGuard?.addListener(_onGuardChanged);
  }

  @override
  void didUpdateWidget(covariant AppWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      c.hiddenSince = DateTime.now();
    } else if (!oldWidget.active && widget.active) {
      _onShown();
    }
  }

  @override
  void dispose() {
    MenuDiagnostics.log('WebView weg (${c.id})');
    WidgetsBinding.instance.removeObserver(this);
    c.loginGuard?.removeListener(_onGuardChanged);
    _loginDebounce?.cancel();
    _signingInTimeout?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.active) return;
    if (state == AppLifecycleState.paused) {
      c.hiddenSince ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      _onShown();
    }
  }

  void _onGuardChanged() {
    if (mounted) setState(() {});
  }

  /// Wieder sichtbar: nach langer Pause neu laden, sonst Anmeldung prüfen.
  void _onShown() {
    MenuDiagnostics.log('${c.id}: wieder sichtbar');
    final since = c.hiddenSince;
    c.hiddenSince = null;
    final limit = def?.reloadAfterIdle;
    if (since != null &&
        limit != null &&
        DateTime.now().difference(since) > limit) {
      logger.info('${c.id}: lange im Hintergrund – neu laden');
      c.reload();
      return;
    }
    _scheduleLogin(const Duration(milliseconds: 300));
  }

  // --- Einstellungen ---------------------------------------------------------

  InAppWebViewSettings _settings(int zoom) {
    return InAppWebViewSettings(
      javaScriptEnabled: true,
      javaScriptCanOpenWindowsAutomatically: true,
      supportMultipleWindows: true,
      mediaPlaybackRequiresUserGesture: false,
      allowsInlineMediaPlayback: true,
      useHybridComposition: true,
      thirdPartyCookiesEnabled: true,
      allowFileAccess: false,
      allowFileAccessFromFileURLs: false,
      allowUniversalAccessFromFileURLs: false,
      mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
      userAgent: _desktopUa ? kDesktopUserAgent : '',
      applicationNameForUserAgent: kUserAgentSuffix,
      // Android. Unter iOS übernimmt das [_iosTextZoomScript].
      textZoom: zoom,
      supportZoom: true,
      builtInZoomControls: true,
      displayZoomControls: false,
      iframeAllow: 'camera; microphone; fullscreen; clipboard-write',
      iframeAllowFullscreen: true,
      allowsBackForwardNavigationGestures: true,
      isInspectable: kDebugMode,
    );
  }

  Future<void> _applyZoom(int zoom) async {
    final web = c._web;
    if (web == null) return;
    try {
      if (_isIOS) {
        // Für spätere Seitenaufrufe austauschen und sofort anwenden.
        await web.removeUserScriptsByGroupName(groupName: _zoomScriptGroup);
        await web.addUserScript(userScript: _iosZoomUserScript(zoom));
        await web.evaluateJavascript(source: _iosTextZoomScript(zoom));
      } else {
        await web.setSettings(settings: InAppWebViewSettings(textZoom: zoom));
      }
    } catch (e) {
      logger.warning('${c.id}: Zoom nicht übernommen: $e');
    }
  }

  // Unter iOS ist `textZoom` wirkungslos, und `pageZoom` vergrößert die
  // fertig gesetzte Seite, ohne sie neu umzubrechen: Sie wird breiter als
  // der Bildschirm (TaskCards, Nextcloud …). Darum dort nur die Schrift
  // vergrößern – wie `textZoom` unter Android.
  static bool get _isIOS => defaultTargetPlatform == TargetPlatform.iOS;

  static const String _zoomScriptGroup = 'bbz-text-zoom';

  static UserScript _iosZoomUserScript(int zoom) => UserScript(
    groupName: _zoomScriptGroup,
    source: _iosTextZoomScript(zoom),
    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
  );

  static String _iosTextZoomScript(int zoom) =>
      '''
(function () {
  var z = '$zoom%';
  function apply() {
    var el = document.documentElement;
    if (!el) return false;
    el.style.setProperty('-webkit-text-size-adjust', z, 'important');
    el.style.setProperty('text-size-adjust', z, 'important');
    return true;
  }
  if (!apply()) document.addEventListener('DOMContentLoaded', apply);
})();
''';

  // --- Anmeldung -------------------------------------------------------------

  void _scheduleLogin(Duration delay) {
    if (c.loginGuard == null) return;
    _loginDebounce?.cancel();
    _loginDebounce = Timer(delay, _tryLogin);
  }

  Future<void> _tryLogin() async {
    final guard = c.loginGuard;
    final d = def;
    final web = c._web;
    if (guard == null || d == null || web == null || !mounted) return;
    if (!guard.mayAttempt) return;

    Future<String?> currentUrl() async {
      try {
        return (await web.getUrl())?.toString();
      } catch (_) {
        return null;
      }
    }

    // Zugangsdaten nur über https und nur auf den Domains der App.
    if (!isTrustedLoginUrl(await currentUrl(), d.loginDomains)) return;

    final creds = await CredentialService.instance.loadCredentials();
    final script = LoginScripts.build(d.login, creds);
    if (script == null) return;

    await guard.run((after) async {
      final url = await currentUrl();
      if (!mounted || !isTrustedLoginUrl(url, d.loginDomains)) {
        return LoginOutcome.none;
      }
      final result = await web.callAsyncJavaScript(
        functionBody: script.body,
        arguments: script.arguments(after: after),
      );
      if (result?.error != null) {
        logger.warning('${c.id}: Anmeldeskript-Fehler: ${result!.error}');
        return LoginOutcome.error;
      }
      final outcome = LoginOutcome.parse(result?.value);
      MenuDiagnostics.log('${c.id}: Anmeldeskript → ${outcome.name}');
      if (outcome != LoginOutcome.none && outcome != LoginOutcome.busy) {
        logger.info('${c.id}: Anmeldung → ${outcome.name} (${hostOf(url)})');
      }
      if (outcome == LoginOutcome.submitted || outcome == LoginOutcome.step) {
        _setSigningIn(true);
      }
      return outcome;
    });
  }

  void _setSigningIn(bool value) {
    _signingInTimeout?.cancel();
    if (value) {
      _signingInTimeout = Timer(
        const Duration(seconds: 6),
        () => _setSigningIn(false),
      );
    }
    if (c.signingIn != value) c._update(() => c._signingIn = value);
  }

  // --- Navigation ------------------------------------------------------------

  Future<NavigationActionPolicy> _shouldOverride(
    InAppWebViewController web,
    NavigationAction action,
  ) async {
    final url = action.request.url?.toString();
    if (url == null) return NavigationActionPolicy.ALLOW;

    // mailto:, tel:, msteams:, intent: … kann die WebView nicht öffnen.
    if (isExternalScheme(url)) {
      if (url.startsWith('intent:')) {
        final fallback = intentFallbackUrl(url);
        if (fallback != null) {
          await web.loadUrl(urlRequest: URLRequest(url: WebUri(fallback)));
        }
        return NavigationActionPolicy.CANCEL;
      }
      final ok = await _launchExternal(url);
      if (!ok) _snack('Dafür ist keine passende App installiert.');
      return NavigationActionPolicy.CANCEL;
    }

    if (action.isForMainFrame && isConferenceJoinUrl(url)) {
      _snack('Konferenz wird im Browser geöffnet …');
      await _launchExternal(url);
      return NavigationActionPolicy.CANCEL;
    }

    // OnlyOffice braucht den Desktop-User-Agent, sonst gibt es nur den
    // Mobil-Editor. Beim Verlassen wieder zurückschalten.
    if (action.isForMainFrame) {
      final wantsDesktop = c.desktopUserAgent || isOnlyOfficeUrl(url);
      if (wantsDesktop != _desktopUa) {
        _desktopUa = wantsDesktop;
        try {
          await web.setSettings(
            settings: InAppWebViewSettings(
              userAgent: wantsDesktop ? kDesktopUserAgent : '',
            ),
          );
        } catch (e) {
          logger.warning('${c.id}: User-Agent nicht umgeschaltet: $e');
        }
      }
    }
    return NavigationActionPolicy.ALLOW;
  }

  Future<bool> _launchExternal(String url) async {
    try {
      final uri = Uri.parse(url);
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      logger.warning('${c.id}: externer Link fehlgeschlagen: $e');
      return false;
    }
  }

  Future<PermissionResponse> _onPermission(PermissionRequest request) async {
    final origin = request.origin.toString();
    if (!origin.startsWith('https://')) {
      return PermissionResponse(action: PermissionResponseAction.DENY);
    }
    final granted = <PermissionResourceType>[];
    for (final r in request.resources) {
      final List<ph.Permission> needed;
      if (r == PermissionResourceType.CAMERA_AND_MICROPHONE) {
        needed = [ph.Permission.camera, ph.Permission.microphone];
      } else if (r == PermissionResourceType.CAMERA) {
        needed = [ph.Permission.camera];
      } else if (r == PermissionResourceType.MICROPHONE) {
        needed = [ph.Permission.microphone];
      } else if (r == PermissionResourceType.PROTECTED_MEDIA_ID) {
        needed = const [];
      } else {
        continue;
      }
      var ok = true;
      for (final perm in needed) {
        ok = ok && (await perm.request()).isGranted;
      }
      if (ok) granted.add(r);
    }
    if (granted.isEmpty) {
      return PermissionResponse(action: PermissionResponseAction.DENY);
    }
    return PermissionResponse(
      resources: granted,
      action: PermissionResponseAction.GRANT,
    );
  }

  // --- Downloads -------------------------------------------------------------

  Future<void> _onDownload(DownloadStartRequest request) async {
    final web = c._web;
    if (web == null || c.downloadProgress != null) return;

    c._update(() => c._downloadProgress = 0);
    try {
      await DownloadService.instance.downloadFromWebView(
        web: web,
        request: request,
        referer: c.url,
        onProgress: (received, total) {
          if (total > 0) {
            c._update(() => c._downloadProgress = received / total);
          }
        },
      );
    } catch (e, st) {
      logger.error('${c.id}: Download fehlgeschlagen', e, st);
      _snack('Download fehlgeschlagen.');
    } finally {
      c._update(() => c._downloadProgress = null);
    }
  }

  void _snack(String text) {
    if (!mounted || !widget.active) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(text)));
  }

  // --- Fehler ----------------------------------------------------------------

  void _onError(WebResourceRequest request, WebResourceError error) {
    if (request.isForMainFrame == false) return;
    final type = error.type;
    if (type == WebResourceErrorType.CANCELLED ||
        (type == WebResourceErrorType.UNKNOWN &&
            error.description.contains('-999'))) {
      return;
    }
    final offline =
        type == WebResourceErrorType.NOT_CONNECTED_TO_INTERNET ||
        type == WebResourceErrorType.HOST_LOOKUP ||
        type == WebResourceErrorType.CANNOT_CONNECT_TO_HOST ||
        type == WebResourceErrorType.NETWORK_CONNECTION_LOST ||
        type == WebResourceErrorType.TIMEOUT;
    logger.warning('${c.id}: Ladefehler $type ${error.description}');
    c._update(() {
      c._error = PageLoadError(
        offline
            ? 'Keine Verbindung. Bitte Internet prüfen.'
            : 'Die Seite konnte nicht geladen werden.',
        offline: offline,
      );
      c._progress = 1;
    });
  }

  void _recreate(String reason) {
    logger.warning('${c.id}: Renderer beendet ($reason) – neu aufbauen');
    if (!mounted) return;
    MenuDiagnostics.log('${c.id}: WebView neu aufbauen ($reason)');
    c._web = null;
    setState(() {
      _epoch++;
      _desktopUa = c.desktopUserAgent;
    });
  }

  // --- Build -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(webviewZoomProvider, (_, next) => _applyZoom(next));
    ref.listen<int>(credentialsRevisionProvider, (_, __) {
      c.loginGuard?.reset();
      _scheduleLogin(const Duration(milliseconds: 200));
    });

    final scheme = Theme.of(context).colorScheme;
    final error = c.error;

    return Stack(
      children: [
        InAppWebView(
          key: ValueKey('${c.id}#$_epoch'),
          windowId: _epoch == 0 ? c.windowId : null,
          initialUrlRequest: c.windowId != null && _epoch == 0
              ? null
              : URLRequest(url: WebUri(c.url)),
          initialSettings: _settings(ref.read(webviewZoomProvider)),
          initialUserScripts: UnmodifiableListView([
            if (_isIOS) _iosZoomUserScript(ref.read(webviewZoomProvider)),
            for (final js in PageTweaks.forApp(def))
              UserScript(
                source: js,
                injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
              ),
          ]),
          onWebViewCreated: (web) => c._web = web,
          onLoadStart: (_, url) {
            MenuDiagnostics.log('${c.id}: Laden ${hostOf(url?.toString())}');
            c._update(() {
              c._url = url?.toString() ?? c._url;
              c._progress = 0.05;
              c._error = null;
            });
          },
          onProgressChanged: (_, p) => c._update(() => c._progress = p / 100),
          onLoadStop: (_, url) {
            MenuDiagnostics.log('${c.id}: geladen ${hostOf(url?.toString())}');
            c._update(() {
              c._url = url?.toString() ?? c._url;
              c._progress = 1;
            });
            c._refreshHistory();
            if (c.signingIn) {
              Timer(const Duration(milliseconds: 400), () {
                if (mounted) _setSigningIn(false);
              });
            }
            _scheduleLogin(const Duration(milliseconds: 250));
          },
          onUpdateVisitedHistory: (_, url, reload) {
            MenuDiagnostics.log(
              '${c.id}: Verlauf ${hostOf(url?.toString())} reload=$reload',
            );
            if (url != null) c._update(() => c._url = url.toString());
            c._refreshHistory();
            // Single-Page-Apps (BBB, WebUntis) navigieren ohne neuen Ladevorgang.
            _scheduleLogin(const Duration(milliseconds: 700));
          },
          onTitleChanged: (_, title) => c._update(() => c._pageTitle = title),
          shouldOverrideUrlLoading: _shouldOverride,
          onCreateWindow: (_, action) async {
            final open = widget.onOpenWindow;
            if (open == null) return false;
            open(action);
            return true;
          },
          onCloseWindow: (_) => widget.onCloseWindow?.call(),
          onPermissionRequest: (_, request) => _onPermission(request),
          onDownloadStartRequest: (_, request) => _onDownload(request),
          onReceivedError: (_, request, error) => _onError(request, error),
          onRenderProcessGone: (_, detail) =>
              _recreate('didCrash=${detail.didCrash}'),
          onWebContentProcessDidTerminate: (web) {
            MenuDiagnostics.log('${c.id}: WebContent-Prozess beendet');
            logger.warning('${c.id}: WebContent-Prozess beendet – neu laden');
            web.reload();
          },
        ),
        if (c.signingIn)
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(
                color: scheme.surface.withValues(alpha: 0.85),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(
                        'Anmeldung bei ${c.title} …',
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (error != null)
          Positioned.fill(
            child: _ErrorView(error: error, onRetry: c.reload),
          ),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});

  final PageLoadError error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                error.offline ? Icons.wifi_off_rounded : Icons.error_outline,
                size: 56,
                color: theme.colorScheme.outline,
              ),
              const SizedBox(height: 16),
              Text(
                error.message,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton.tonalIcon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Erneut versuchen'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
