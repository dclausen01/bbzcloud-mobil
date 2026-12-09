/// BBZCloud Mobile - Chat WebView
///
/// Purpose-built WebView for the stashcat-chat frontend running at
/// https://chat.bbz-rd-eck.com/?bridge=mobile. Wires up the JS bridge
/// (ChatBridge), pushes the mobile-bridge token for SSO, and keeps the
/// in-app theme in sync.
///
/// Initialisierung pro geladener Seite genau einmal: ausgelöst durch
/// `bridgeReady` aus dem Chat oder `onLoadStop`, je nachdem, was zuerst
/// kommt, und nur, wenn die Seite wirklich der Chat ist.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import 'package:bbzcloud_mobil/core/constants/app_config.dart';
import 'package:bbzcloud_mobil/core/utils/app_logger.dart';
import 'package:bbzcloud_mobil/core/utils/platform_utils.dart';
import 'package:bbzcloud_mobil/data/services/chat_auth_service.dart';
import 'package:bbzcloud_mobil/data/services/credential_service.dart';
import 'package:bbzcloud_mobil/presentation/providers/chat_state_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/settings_provider.dart';
import 'package:bbzcloud_mobil/presentation/screens/app_screen.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_switcher_overlay.dart';
import 'package:bbzcloud_mobil/presentation/widgets/draggable_overlay_button.dart';
import 'package:bbzcloud_mobil/services/account_service.dart';
import 'package:bbzcloud_mobil/services/app_icon_badge.dart';
import 'package:bbzcloud_mobil/services/chat_bridge.dart';
import 'package:bbzcloud_mobil/services/download_service.dart';
import 'package:bbzcloud_mobil/services/push_service.dart';

/// `true` für Pfade, die der Chat-Router anzeigen darf ("/channel/1").
bool isSafeChatPath(String path) =>
    path.startsWith('/') && !path.startsWith('//') && !path.contains('\\');

class ChatWebView extends ConsumerStatefulWidget {
  const ChatWebView({super.key});

  @override
  ConsumerState<ChatWebView> createState() => _ChatWebViewState();
}

class _ChatWebViewState extends ConsumerState<ChatWebView> {
  InAppWebViewController? _controller;
  ChatBridge? _bridge;
  double _progress = 0;
  bool _failed = false;
  String? _error;
  bool _showAppSwitcher = false;

  /// Token für diese WebView schon an den Chat übergeben.
  bool _tokenPushed = false;

  /// Direkt-Anmeldung (Rückfall) nur einmal pro WebView versuchen.
  bool _directLoginTried = false;
  ThemeMode? _lastTheme;

  // Jede neue Hauptseite zählt hoch; initialisiert wird je Seite einmal.
  int _page = 0;
  int _initializedPage = -1;
  Future<void>? _initRun;
  bool _initAgain = false;

  // Wird hochgezaehlt, wenn Android den WebView-Renderer-Prozess killt
  // (OOM im Hintergrund). Der Key-Wechsel erzwingt eine komplette
  // Neuerstellung der Platform-View — ohne das bliebe dauerhaft eine
  // weisse Flaeche stehen, bis der User die App komplett neu startet.
  int _webViewEpoch = 0;

  void _recreateWebView(String reason) {
    logger.warning('ChatWebView wird neu erstellt ($reason)');
    if (!mounted) return;
    ref.read(chatStateProvider.notifier).setReady(false);
    setState(() {
      _webViewEpoch++;
      _controller = null;
      _bridge = null;
      _tokenPushed = false;
      _directLoginTried = false;
      _lastTheme = null;
      _initializedPage = -1;
      _progress = 0;
      _failed = false;
      _error = null;
    });
  }

  /// Ob der Chat gerade zu sehen ist (App im Vordergrund, keine andere
  /// Seite darüber).
  bool _isVisible() {
    if (!mounted) return false;
    final resumed =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    return resumed &&
        !_showAppSwitcher &&
        (ModalRoute.of(context)?.isCurrent ?? true);
  }

  @override
  Widget build(BuildContext context) {
    // Theme sync: whenever the resolved ThemeMode changes, forward it to
    // the chat. Done via ref.listen so we don't accidentally rebuild the
    // entire WebView.
    ref.listen<ThemeMode>(themeModeProvider, (prev, next) {
      _pushTheme(next);
    });

    // Deeplink (Tipp auf eine Benachrichtigung): Chat nach vorne holen und
    // hinnavigieren. Kann der Chat noch nicht, bleibt der Deeplink stehen
    // und wird nach der Initialisierung zugestellt.
    ref.listen(chatStateProvider.select((s) => s.pendingDeeplink), (
      prev,
      next,
    ) {
      if (next == null || next.isEmpty) return;
      _bringChatToFront();
      _deliverPendingDeeplink();
    });

    ref.listen<int>(webviewZoomProvider, (prev, next) {
      _applyZoom(next);
    });

    // Neues Konto oder neues Passwort: alte Chat-Sitzung verwerfen.
    ref.listen<int>(chatSessionRevisionProvider, (prev, next) {
      _resetChatSession();
    });

    ref.listen<bool>(chatStateProvider.select((s) => s.ready), (prev, next) {
      if (next) _initBridge();
    });

    // StackFit.expand: forces the InAppWebView (non-Positioned child) to
    // fill the available bounds. Without it the WebView reports an
    // ambiguous intrinsic height which produces a white strip at the top
    // that the chat content can scroll under – classic flutter_inappwebview
    // gotcha when nested inside a Stack.
    return PopScope(
      // canPop=false → wir interceptn IMMER. So funktioniert auch die
      // Edge-Swipe-Geste (Android 13+ Predictive Back, dafür braucht es
      // android:enableOnBackInvokedCallback="true" im Manifest).
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_showAppSwitcher) {
          setState(() => _showAppSwitcher = false);
          return;
        }
        final c = _controller;
        if (c == null) {
          await SystemNavigator.pop();
          return;
        }

        // 1) Der Chat schließt selbst, was offen ist (Unterhaltung, Dialog).
        if (await _chatHandledBack(c)) return;

        // 2) Auf der Startsicht: App in den Hintergrund.
        if (ref.read(chatStateProvider).currentPath == '/') {
          await SystemNavigator.pop();
          return;
        }

        // 3) Native WebView-History (klassische href-Navigation).
        if (await c.canGoBack()) {
          await c.goBack();
          return;
        }
        await SystemNavigator.pop();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          InAppWebView(
            key: ValueKey('chat-webview-$_webViewEpoch'),
            initialUrlRequest: URLRequest(url: WebUri(AppConfig.chatUrl)),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              // window.open() für Datei-Vorschauen; abgefangen in
              // onCreateWindow.
              javaScriptCanOpenWindowsAutomatically: true,
              supportMultipleWindows: true,
              mediaPlaybackRequiresUserGesture: false,
              useHybridComposition: true,
              // The chat needs its own cookies for session resume.
              thirdPartyCookiesEnabled: true,
              cacheEnabled: true,
              supportZoom: false,
              mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
              allowFileAccess: false,
              textZoom: ref.read(webviewZoomProvider),
              // Transparent background prevents the white strip that the
              // platform draws while the React app boots.
              transparentBackground: true,
              iframeAllow: 'camera; microphone',
              iframeAllowFullscreen: true,
              allowsInlineMediaPlayback: true,
              useOnDownloadStart: true,
            ),
            onPermissionRequest: (controller, request) =>
                _onPermissionRequest(controller, request),
            onDownloadStartRequest: (controller, request) =>
                _handleDownload(controller, request),
            onCreateWindow: (controller, action) =>
                _onCreateWindow(controller, action),
            onWebViewCreated: (controller) {
              _controller = controller;
              _bridge = ChatBridge(
                controller: controller,
                ref: ref,
                onLogout: performChatLogout,
                isChatVisible: _isVisible,
              )..attachHandlers();
            },
            onLoadStart: (_, __) {
              _page++;
              ref.read(chatStateProvider.notifier).setReady(false);
              if (mounted) {
                setState(() {
                  _progress = 0;
                  _failed = false;
                  _error = null;
                });
              }
            },
            onProgressChanged: (_, p) {
              if (mounted) setState(() => _progress = p / 100);
            },
            onLoadStop: (controller, url) async {
              if (mounted) setState(() => _progress = 1);
              await _initBridge();
              // Falls der Chat noch nicht so weit war und auch kein
              // bridgeReady schickt: einmal nachfassen.
              final page = _page;
              Future.delayed(const Duration(seconds: 2), () {
                if (mounted && page == _page) _initBridge();
              });
            },
            onRenderProcessGone: (controller, detail) async {
              // Android killt den WebView-Renderer unter Speicherdruck. Die
              // bestehende Platform-View ist danach unbrauchbar (weisser
              // Screen); nur eine Neuerstellung stellt den Chat wieder her.
              _recreateWebView(
                'renderProcessGone didCrash=${detail.didCrash}',
              );
            },
            onWebContentProcessDidTerminate: (controller) {
              _recreateWebView('webContentProcessDidTerminate');
            },
            onReceivedError: (controller, request, error) {
              if (!(request.isForMainFrame ?? false)) return;
              if (error.type == WebResourceErrorType.CANCELLED) return;
              logger.warning(
                'ChatWebView load error ${error.type} ${error.description}',
              );
              if (mounted) {
                setState(() {
                  _failed = true;
                  _error = error.description;
                });
              }
            },
            onReceivedHttpError: (controller, request, response) {
              if ((request.isForMainFrame ?? false) &&
                  response.statusCode != null &&
                  response.statusCode! >= 500) {
                if (mounted) {
                  setState(() {
                    _failed = true;
                    _error = 'HTTP ${response.statusCode}';
                  });
                }
              }
            },
            onConsoleMessage: (_, message) {
              if (message.messageLevel == ConsoleMessageLevel.ERROR) {
                logger.warning('Chat console: ${message.message}');
              }
            },
          ),
          if (_progress < 1.0 && !_failed)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                value: _progress,
                minHeight: 3,
                backgroundColor: Colors.transparent,
              ),
            ),

          // Phone-only: Tap → App-Wechsler, lange drücken → Menü.
          if (!PlatformUtils.isTablet(context))
            DraggableOverlayButton(
              onTap: () => setState(() => _showAppSwitcher = true),
              onLongPress: () => Scaffold.maybeOf(context)?.openDrawer(),
            ),

          if (_showAppSwitcher)
            AppSwitcherOverlay(
              onAppSelected: (app) {
                setState(() => _showAppSwitcher = false);
                AppScreen.open(context, app);
              },
              onJumpToChat: () {
                setState(() => _showAppSwitcher = false);
                _bridge?.navigate('/');
              },
              onClose: () => setState(() => _showAppSwitcher = false),
            ),

          if (_failed) _ErrorOverlay(message: _error, onRetry: _retry),
        ],
      ),
    );
  }

  Future<bool> _chatHandledBack(InAppWebViewController c) async {
    if (!isChatPageUrl((await c.getUrl())?.toString())) return false;
    try {
      final res = await c.evaluateJavascript(
        source:
            "(function(){try{return !!(window.bbzChat && typeof window.bbzChat.handleBack==='function' && window.bbzChat.handleBack());}catch(e){return false}})()",
      );
      return res == true || res == 'true';
    } catch (_) {
      return false;
    }
  }

  // --- Initialisierung -------------------------------------------------------

  /// Führt die Initialisierung aus; läuft schon eine, wird danach noch
  /// einmal geprüft (z. B. bridgeReady während onLoadStop-Init).
  Future<void> _initBridge() async {
    final running = _initRun;
    if (running != null) {
      _initAgain = true;
      return running;
    }
    final run = _doInitBridge();
    _initRun = run;
    try {
      await run;
    } catch (e, st) {
      logger.error('Chat-Initialisierung fehlgeschlagen', e, st);
    } finally {
      _initRun = null;
    }
    if (_initAgain && mounted) {
      _initAgain = false;
      await _initBridge();
    }
  }

  Future<void> _doInitBridge() async {
    final page = _page;
    if (_initializedPage == page) return;
    final b = _bridge;
    // Erst wenn die Seite der Chat ist und window.bbzChat bereitsteht.
    if (b == null || !await b.isAvailable()) return;

    // Chat ist offen → OS-Icon-Badge zurücksetzen, bis der Chat selbst
    // setBadge(n) meldet.
    unawaited(AppIconBadge.clear());
    await _applyChatLayoutFix();

    // Token für die Anmeldung. Ohne Token zeigt der Chat seine eigene
    // Anmeldung, das ist in Ordnung.
    if (!_tokenPushed) {
      final token = await _ensureMobileToken();
      if (!mounted || page != _page) return;
      if (token != null && token.isNotEmpty) {
        // setToken() lässt den Chat /api/auth/mobile-session aufrufen; der
        // Sitzungs-Token landet danach im localStorage des Chats. Den
        // mobileToken selbst schreiben wir bewusst nicht dorthin.
        if (await b.setToken(token)) {
          _tokenPushed = true;
          // Für wiederkehrende Nutzer der einzige Anlass, die Push-
          // Registrierung aufzufrischen.
          unawaited(PushService.instance.requestPermissionAndRegister());
        }
      } else if (!_directLoginTried) {
        _directLoginTried = true;
        await _injectDirectChatLogin();
        if (!mounted || page != _page) return;
      }
    }

    await _pushTheme(ref.read(themeModeProvider), force: true);
    _initializedPage = page;
    await _deliverPendingDeeplink();
  }

  /// Holt den Chat nach vorne: schließt den App-Wechsler und alle Seiten,
  /// die über dem Chat liegen.
  void _bringChatToFront() {
    if (!mounted) return;
    if (_showAppSwitcher) setState(() => _showAppSwitcher = false);
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      Navigator.of(context).popUntil((r) => r == route);
    }
  }

  Future<void> _deliverPendingDeeplink() async {
    final notifier = ref.read(chatStateProvider.notifier);
    final path = ref.read(chatStateProvider).pendingDeeplink;
    if (path == null || path.isEmpty) return;
    if (!isSafeChatPath(path)) {
      logger.warning('Deeplink verworfen (kein Chat-Pfad)');
      notifier.consumeDeeplink();
      return;
    }
    final b = _bridge;
    // Noch nicht initialisiert: _doInitBridge stellt ihn danach zu.
    if (b == null || _initializedPage != _page) return;
    if (await b.navigate(path)) {
      logger.info('Deeplink zugestellt');
      notifier.consumeDeeplink();
    }
  }

  /// Verwirft die Chat-Sitzung im WebView (Token und Cookies) und lädt
  /// neu. Danach meldet sich der Chat mit den neuen Zugangsdaten an.
  Future<void> _resetChatSession() async {
    final c = _controller;
    if (c != null && isChatPageUrl((await c.getUrl())?.toString())) {
      try {
        await c.evaluateJavascript(
          source:
              "try{localStorage.removeItem('schulchat_token');}catch(e){}",
        );
      } catch (_) {}
    }
    try {
      await CookieManager.instance().deleteCookies(
        url: WebUri(AppConfig.chatBaseUrl),
      );
    } catch (e) {
      logger.warning('Chat-Cookies nicht gelöscht: $e');
    }
    _recreateWebView('Zugangsdaten geändert');
  }

  // --- Berechtigungen, Downloads, Fenster ------------------------------------

  /// Kamera/Mikrofon nur freigeben, wenn das System sie erlaubt.
  Future<PermissionResponse> _onPermissionRequest(
    InAppWebViewController controller,
    PermissionRequest request,
  ) async {
    if (!isChatPageUrl(request.origin.toString())) {
      return PermissionResponse(action: PermissionResponseAction.DENY);
    }
    final granted = <PermissionResourceType>[];
    for (final r in request.resources) {
      final id = r.toString().toUpperCase();
      final perms = <ph.Permission>[
        if (id.contains('AUDIO') || id.contains('MICROPHONE'))
          ph.Permission.microphone,
        if (id.contains('VIDEO') || id.contains('CAMERA')) ph.Permission.camera,
      ];
      if (perms.isEmpty) continue;
      var ok = true;
      for (final p in perms) {
        try {
          ok = ok && (await p.request()).isGranted;
        } catch (e) {
          logger.warning('Berechtigung $p: $e');
          ok = false;
        }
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

  Future<void> _handleDownload(
    InAppWebViewController controller,
    DownloadStartRequest request,
  ) async {
    try {
      await DownloadService.instance.downloadFromWebView(
        web: controller,
        request: request,
        referer: (await controller.getUrl())?.toString(),
      );
    } catch (e, st) {
      logger.error('Chat-Download fehlgeschlagen', e, st);
    }
  }

  /// window.open() / target=_blank, z. B. Datei-Vorschauen: in einer
  /// eigenen Seite der App öffnen. blob:- und data:-Adressen gehören zur
  /// Chat-Seite und werden direkt gespeichert.
  Future<bool> _onCreateWindow(
    InAppWebViewController controller,
    CreateWindowAction action,
  ) async {
    final url = action.request.url;
    final scheme = url?.scheme.toLowerCase();
    if (url != null && (scheme == 'blob' || scheme == 'data')) {
      unawaited(
        _handleDownload(
          controller,
          DownloadStartRequest(url: url, contentLength: -1),
        ),
      );
      return false;
    }
    if (!mounted) return false;
    final text = url?.toString();
    AppScreen.openUrl(
      context,
      url: (text == null || text.isEmpty) ? 'about:blank' : text,
      title: 'Vorschau',
      windowId: action.windowId,
    );
    return true;
  }

  Future<void> _applyZoom(int zoom) async {
    final c = _controller;
    if (c == null) return;
    try {
      await c.setSettings(settings: InAppWebViewSettings(textZoom: zoom));
    } catch (e) {
      logger.warning('Chat applyZoom failed: $e');
    }
  }

  /// Drücke einige CSS-Regeln rein, die garantieren, dass der React-Chat
  /// die volle WebView-Höhe nutzt – egal welche viewport-meta er selbst
  /// setzt. Behebt den weißen Streifen oben + die Mit-Scrollbarkeit
  /// der App.
  Future<void> _applyChatLayoutFix() async {
    final c = _controller;
    if (c == null) return;
    try {
      await c.evaluateJavascript(
        source: r'''
        (function() {
          let vp = document.querySelector('meta[name=viewport]');
          if (!vp) {
            vp = document.createElement('meta');
            vp.name = 'viewport';
            document.head.appendChild(vp);
          }
          vp.content = 'width=device-width, initial-scale=1.0, viewport-fit=cover, user-scalable=no';

          if (!document.getElementById('bbz-chat-layout-fix')) {
            const s = document.createElement('style');
            s.id = 'bbz-chat-layout-fix';
            s.textContent = `
              html, body {
                height: 100% !important;
                min-height: 100% !important;
                margin: 0 !important;
                padding: 0 !important;
                overflow: hidden !important;
                background-color: var(--app-bg, #ffffff);
              }
              body > #root, body > #app, body > .app {
                min-height: 100dvh !important;
                height: 100dvh !important;
              }
            `;
            document.head.appendChild(s);
          }
        })();
      ''',
      );
    } catch (e) {
      logger.warning('Chat layout fix failed: $e');
    }
  }

  /// Rückfall wie in BBZ Cloud 2, wenn kein mobileToken zu bekommen war:
  /// meldet die Chat-Seite über `/api/login` direkt an. Läuft nur auf der
  /// Chat-Seite; die Zugangsdaten gehen als Argumente, nicht als Quelltext.
  Future<void> _injectDirectChatLogin() async {
    final c = _controller;
    if (c == null) return;
    if (!isChatPageUrl((await c.getUrl())?.toString())) return;
    final creds = await CredentialService.instance.loadCredentials();
    if (!creds.hasAllCredentials) return;

    try {
      // 'ALREADY' – schon angemeldet, 'OK' – frisch angemeldet,
      // 'HTTP_<status>', 'NO_TOKEN', 'WRONG_ORIGIN'
      final result = await c.callAsyncJavaScript(
        functionBody: r'''
          if (location.origin !== origin) return 'WRONG_ORIGIN';
          const existing = localStorage.getItem('schulchat_token');
          if (existing) {
            try {
              const r = await fetch('/api/me', {
                headers: { 'Authorization': 'Bearer ' + existing }
              });
              if (r.ok) return 'ALREADY';
              localStorage.removeItem('schulchat_token');
            } catch (e) {
              return 'ALREADY';
            }
          }
          const res = await fetch('/api/login', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ email, password, securityPassword })
          });
          if (!res.ok) return 'HTTP_' + res.status;
          const data = await res.json();
          if (data && data.token) {
            localStorage.setItem('schulchat_token', data.token);
            return 'OK';
          }
          return 'NO_TOKEN';
        ''',
        arguments: {
          'origin': AppConfig.chatBaseUrl,
          'email': creds.email!.trim(),
          'password': creds.password!,
          'securityPassword': creds.effectiveSecurityPassword,
        },
      );
      final outcome = result?.value?.toString() ?? result?.error ?? '';
      logger.info('Chat-Direktanmeldung: $outcome');

      if (outcome == 'OK' || outcome == 'ALREADY') {
        _tokenPushed = true;
        // Für Push braucht es zusätzlich den mobileToken; schlägt das
        // fehl, funktioniert der Chat trotzdem.
        unawaited(AccountService.signInToChat(creds));
        if (outcome == 'OK') await c.reload();
      }
    } catch (e) {
      logger.warning('Chat-Direktanmeldung fehlgeschlagen: $e');
    }
  }

  Future<void> _pushTheme(ThemeMode mode, {bool force = false}) async {
    if (!force && _lastTheme == mode) return;
    _lastTheme = mode;
    await _bridge?.setTheme(_resolveBrightness(mode));
  }

  ThemeMode _resolveBrightness(ThemeMode mode) {
    if (mode != ThemeMode.system) return mode;
    final brightness = MediaQuery.maybeOf(context)?.platformBrightness;
    return brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light;
  }

  /// Returns the cached mobile token, or attempts to obtain a new one
  /// from stored credentials. Never throws – on failure returns null.
  Future<String?> _ensureMobileToken() async {
    final creds = CredentialService.instance;
    final cached = await creds.loadChatMobileToken();
    if (cached != null && _looksLikeMobileToken(cached)) return cached;

    if (cached != null && cached.isNotEmpty) {
      // Älteres Format (früher landete hier fälschlich ein schulchat_token).
      logger.info('Discarding cached non-mobile-token (len=${cached.length})');
      await creds.deleteChatMobileToken();
    }

    final all = await creds.loadCredentials();
    if (!all.hasAllCredentials) return null;

    try {
      final token = await ChatAuthService.instance.mobileLogin(
        email: all.email!.trim(),
        password: all.password!,
        securityPassword: all.effectiveSecurityPassword,
      );
      await creds.saveChatMobileToken(token);
      return token;
    } catch (e) {
      logger.warning('Auto mobile-login failed: $e');
      return null;
    }
  }

  /// Heuristik fuer echte mobileToken-Strings (vom Server geliefert):
  /// 64 hexadezimale Zeichen (AES-256-GCM-blob hex). Session-Tokens
  /// und Schul.cloud-Tokens enthalten ":" und sind deutlich laenger.
  static bool _looksLikeMobileToken(String s) {
    if (s.length != 64) return false;
    return RegExp(r'^[0-9a-fA-F]+$').hasMatch(s);
  }

  void _retry() {
    // Komplette Neuerstellung statt loadUrl(): funktioniert auch dann,
    // wenn der Renderer-Prozess tot ist und der Controller ins Leere zeigt.
    _recreateWebView('user retry');
  }
}

class _ErrorOverlay extends StatelessWidget {
  const _ErrorOverlay({this.message, required this.onRetry});
  final String? message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_off,
            size: 56,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            'Chat nicht erreichbar',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            message?.isNotEmpty == true
                ? message!
                : 'Bitte prüfe deine Internetverbindung und versuche es erneut.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Erneut versuchen'),
          ),
        ],
      ),
    );
  }
}
