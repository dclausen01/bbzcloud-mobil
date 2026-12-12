/// BBZ Cloud Mobile - Zustand der Startseite
///
/// Welcher Bereich (Chat, Apps, Aufgaben, Mehr) gezeigt wird, welche Apps
/// offen gehalten werden und welche davon gerade im Vordergrund ist.
///
/// Offene Apps behalten ihre WebView (Seite, Anmeldung, Formulare), bis
/// sie geschlossen werden. Es bleiben höchstens [HomeController.maxOpenApps]
/// offen; beim Öffnen einer weiteren wird die am längsten nicht benutzte
/// geschlossen.
///
/// Auf Tablets lässt sich der Bildschirm teilen: Die erste Hälfte zeigt wie
/// sonst einen Bereich oder die App im Vordergrund, die zweite eine weitere
/// offene App ([HomeController.sideAppId]). Bereiche und Apps aus der
/// Leiste öffnen sich in der ersten Hälfte.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/data/models/launcher_app.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_webview.dart';

enum HomeTab { chat, apps, todos, more }

/// Die beiden Hälften des geteilten Bildschirms.
enum SplitPane { primary, secondary }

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

  /// App in der zweiten Hälfte, `null` = nicht geteilt.
  String? _sideAppId;

  /// Anteil der ersten Hälfte.
  double _splitRatio = 0.5;

  /// Hälfte, die zuletzt angetippt wurde (Zurück-Taste, Rahmen).
  SplitPane _focus = SplitPane.primary;

  HomeTab get tab => _tab;

  /// Die App im Vordergrund, sonst `null`.
  String? get foregroundAppId => _foregroundAppId;

  AppWebViewController? get foregroundApp => _find(_foregroundAppId);

  /// Offene Apps in der Reihenfolge, in der sie geöffnet wurden.
  List<AppWebViewController> get openApps => List.unmodifiable(_open);

  bool isOpen(String id) => _open.any((c) => c.id == id);

  AppWebViewController? _find(String? id) {
    if (id == null) return null;
    for (final c in _open) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Die App in der zweiten Hälfte, sonst `null`.
  String? get sideAppId => _sideAppId;
  AppWebViewController? get sideApp => _find(_sideAppId);

  /// Der Bildschirm ist geteilt.
  bool get isSplit => _sideAppId != null;

  /// Anteil der ersten Hälfte (0,3 bis 0,7).
  double get splitRatio => _splitRatio;

  /// Hälfte, auf die sich Zurück-Taste und Leiste beziehen.
  SplitPane get focusedPane => isSplit ? _focus : SplitPane.primary;

  /// Der Chat ist zu sehen (Bereich Chat, keine App davor).
  bool get chatVisible => _tab == HomeTab.chat && _foregroundAppId == null;

  void selectTab(HomeTab tab) {
    if (_tab == tab &&
        _foregroundAppId == null &&
        focusedPane == SplitPane.primary) {
      return;
    }
    _tab = tab;
    _foregroundAppId = null;
    _focus = SplitPane.primary;
    _notify();
  }

  void showChat() => selectTab(HomeTab.chat);

  /// Öffnet [app] oder holt sie nach vorne. Steht sie in der zweiten
  /// Hälfte, bleibt sie dort und bekommt nur den Fokus.
  void openApp(LauncherApp app) {
    // Die bisherige App im Vordergrund wird verdeckt und darf weichen.
    _ensureOpen(app, keepForeground: false);
    showApp(app.id);
  }

  /// Holt eine schon offene App nach vorne (siehe [openApp]).
  void showApp(String id) {
    if (!isOpen(id)) return;
    _lastUsed[id] = ++_clock;
    if (id == _sideAppId) {
      _focus = SplitPane.secondary;
    } else {
      _foregroundAppId = id;
      _focus = SplitPane.primary;
    }
    _notify();
  }

  /// Legt die WebView für [app] an, falls nötig. Sind dann zu viele offen,
  /// weicht die am längsten unbenutzte – nie die App in der zweiten Hälfte
  /// und mit [keepForeground] auch nicht die im Vordergrund.
  void _ensureOpen(LauncherApp app, {required bool keepForeground}) {
    if (isOpen(app.id)) return;
    final controller =
        createController?.call(app) ?? AppWebViewController.forApp(app);
    _open.add(controller);
    _lastUsed[app.id] = ++_clock;
    final evicted = <AppWebViewController>[];
    while (_open.length > maxOpenApps) {
      final candidates = _open.where(
        (c) =>
            c.id != app.id &&
            c.id != _sideAppId &&
            !(keepForeground && c.id == _foregroundAppId),
      );
      if (candidates.isEmpty) break;
      final oldest = candidates.reduce((a, b) => _used(a) <= _used(b) ? a : b);
      _open.remove(oldest);
      _lastUsed.remove(oldest.id);
      evicted.add(oldest);
    }
    _disposeLater(evicted);
  }

  // --- Geteilter Bildschirm (Tablets) ---------------------------------------

  /// Zeigt die offene App [id] in der zweiten Hälfte. War sie im
  /// Vordergrund, zeigt die erste Hälfte wieder einen Bereich: [tab], sonst
  /// den bisherigen. Eine andere App dort wird ersetzt (sie bleibt offen).
  void showBeside(String id, {HomeTab? tab}) {
    if (!isOpen(id)) return;
    _sideAppId = id;
    if (_foregroundAppId == id) _foregroundAppId = null;
    if (tab != null) {
      _tab = tab;
      _foregroundAppId = null;
    }
    _lastUsed[id] = ++_clock;
    _focus = SplitPane.secondary;
    _notify();
  }

  /// Öffnet [app] in der zweiten Hälfte (siehe [showBeside]).
  void openBeside(LauncherApp app) {
    // Die erste Hälfte bleibt sichtbar, die bisherige zweite App darf weichen.
    final previousSide = _sideAppId;
    _sideAppId = null;
    _ensureOpen(app, keepForeground: true);
    if (previousSide != null && isOpen(previousSide)) _sideAppId = previousSide;
    showBeside(app.id);
  }

  /// Beendet die Teilung. Mit [keepSide] füllt die App aus der zweiten
  /// Hälfte den Bildschirm, sonst die erste Hälfte. Beide Apps bleiben offen.
  void endSplit({bool keepSide = false}) {
    final side = _sideAppId;
    if (side == null) return;
    _sideAppId = null;
    _focus = SplitPane.primary;
    if (keepSide) {
      _foregroundAppId = side;
      _lastUsed[side] = ++_clock;
    }
    _notify();
  }

  void setSplitRatio(double ratio) {
    final r = ratio.clamp(0.3, 0.7);
    if (r == _splitRatio) return;
    _splitRatio = r;
    _notify();
  }

  void focusPane(SplitPane pane) {
    if (!isSplit || pane == _focus) return;
    _focus = pane;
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
    if (_sideAppId == id) {
      _sideAppId = null;
      _focus = SplitPane.primary;
    }
    _notify();
    _disposeLater([controller]);
  }

  /// Schließt alle Apps (z. B. nach dem Zurücksetzen).
  void closeAll() {
    final all = [..._open];
    _open.clear();
    _lastUsed.clear();
    _foregroundAppId = null;
    _sideAppId = null;
    _focus = SplitPane.primary;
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
