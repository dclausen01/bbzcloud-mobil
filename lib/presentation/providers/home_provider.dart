/// BBZ Cloud Mobile - Zustand der Startseite
///
/// Welcher Bereich (Chat, Apps, Aufgaben, Mehr) gezeigt wird, welche Apps
/// offen gehalten werden und welche davon gerade im Vordergrund ist.
///
/// Offene Apps behalten ihre WebView (Seite, Anmeldung, Formulare), bis
/// sie geschlossen werden. Es bleiben höchstens [HomeController.maxOpenApps]
/// offen; beim Öffnen einer weiteren wird die am längsten nicht benutzte
/// geschlossen.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/data/models/launcher_app.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_webview.dart';

enum HomeTab { chat, apps, todos, more }

class HomeController extends ChangeNotifier {
  HomeController({this.maxOpenApps = 4, this.createController});

  final int maxOpenApps;

  /// Für Tests austauschbar.
  final AppWebViewController Function(LauncherApp app)? createController;

  HomeTab _tab = HomeTab.chat;
  String? _foregroundAppId;

  /// In der Reihenfolge, in der sie geöffnet wurden.
  final List<AppWebViewController> _open = [];

  /// Wann eine App zuletzt nach vorne kam (fortlaufender Zähler).
  final Map<String, int> _lastUsed = {};
  int _clock = 0;
  bool _disposed = false;

  HomeTab get tab => _tab;

  /// Die App im Vordergrund, sonst `null`.
  String? get foregroundAppId => _foregroundAppId;

  AppWebViewController? get foregroundApp {
    final id = _foregroundAppId;
    if (id == null) return null;
    for (final c in _open) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Offene Apps in der Reihenfolge, in der sie geöffnet wurden.
  List<AppWebViewController> get openApps => List.unmodifiable(_open);

  bool isOpen(String id) => _open.any((c) => c.id == id);

  /// Der Chat ist zu sehen (Bereich Chat, keine App davor).
  bool get chatVisible => _tab == HomeTab.chat && _foregroundAppId == null;

  void selectTab(HomeTab tab) {
    if (_tab == tab && _foregroundAppId == null) return;
    _tab = tab;
    _foregroundAppId = null;
    _notify();
  }

  void showChat() => selectTab(HomeTab.chat);

  /// Öffnet [app] oder holt sie nach vorne.
  void openApp(LauncherApp app) {
    if (!isOpen(app.id)) {
      final controller =
          createController?.call(app) ?? AppWebViewController.forApp(app);
      _open.add(controller);
      final evicted = <AppWebViewController>[];
      while (_open.length > maxOpenApps) {
        final oldest = _open
            .where((c) => c.id != app.id)
            .reduce((a, b) => _used(a) <= _used(b) ? a : b);
        _open.remove(oldest);
        _lastUsed.remove(oldest.id);
        evicted.add(oldest);
      }
      _disposeLater(evicted);
    }
    _lastUsed[app.id] = ++_clock;
    _foregroundAppId = app.id;
    _notify();
  }

  /// Holt eine schon offene App nach vorne.
  void showApp(String id) {
    if (!isOpen(id)) return;
    _lastUsed[id] = ++_clock;
    _foregroundAppId = id;
    _notify();
  }

  int _used(AppWebViewController c) => _lastUsed[c.id] ?? 0;

  /// Erst nach dem nächsten Frame freigeben: Bis dahin hängt die WebView
  /// noch im Baum und hört auf den Controller.
  void _disposeLater(List<AppWebViewController> controllers) {
    if (controllers.isEmpty) return;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      for (final c in controllers) {
        c.dispose();
      }
    });
    binding.ensureVisualUpdate();
  }

  /// Blendet die App im Vordergrund aus; sie bleibt offen.
  void hideApp() {
    if (_foregroundAppId == null) return;
    _foregroundAppId = null;
    _notify();
  }

  /// Schließt die App [id] und gibt ihre WebView frei.
  void closeApp(String id) {
    final index = _open.indexWhere((c) => c.id == id);
    if (index < 0) return;
    final controller = _open.removeAt(index);
    _lastUsed.remove(id);
    if (_foregroundAppId == id) _foregroundAppId = null;
    _notify();
    _disposeLater([controller]);
  }

  /// Schließt alle Apps (z. B. nach dem Zurücksetzen).
  void closeAll() {
    final all = [..._open];
    _open.clear();
    _lastUsed.clear();
    _foregroundAppId = null;
    _notify();
    _disposeLater(all);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final c in _open) {
      c.dispose();
    }
    _open.clear();
    super.dispose();
  }
}

final homeControllerProvider = ChangeNotifierProvider<HomeController>(
  (ref) => HomeController(),
);
