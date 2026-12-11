/// VORÜBERGEHEND (Fehlersuche iPad): Geht ein Menü in der ersten Sekunde
/// wieder zu, zeigt die App, wie es geschlossen wurde – Aufrufkette,
/// Berührungen, Systemereignisse, Seitenaufrufe – und legt den Bericht in
/// die Zwischenablage. Nur in TestFlight- und Store-Builds, nicht in Tests.
/// Wieder entfernen, sobald geklärt.
library;

import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:bbzcloud_mobil/core/utils/global_keys.dart';

class MenuDiagnostics extends NavigatorObserver with WidgetsBindingObserver {
  MenuDiagnostics._();

  static final MenuDiagnostics instance = MenuDiagnostics._();

  static bool get enabled => kReleaseMode;

  /// Ein Ereignis für den nächsten Bericht merken.
  static void log(String what) {
    if (enabled) instance._log(what);
  }

  final ListQueue<String> _events = ListQueue<String>();
  final Stopwatch _clock = Stopwatch()..start();
  Route<dynamic>? _menu;
  int _openedAt = 0;
  bool _installed = false;
  bool _reporting = false;
  FocusNode? _focus;
  String? _lastMetrics;

  /// Vor `runApp` aufrufen: Dann hört dieser Beobachter „Zurück“ vom System
  /// vor der App selbst (und reicht es weiter).
  void install() {
    if (!enabled || _installed) return;
    _installed = true;
    WidgetsBinding.instance.addObserver(this);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    FocusManager.instance.addListener(_onFocus);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  void _log(String what) {
    _events.addLast('${_clock.elapsedMilliseconds} $what');
    while (_events.length > 60) {
      _events.removeFirst();
    }
  }

  void _onPointer(PointerEvent e) {
    if (e is PointerDownEvent ||
        e is PointerUpEvent ||
        e is PointerCancelEvent) {
      final p = e.position;
      _log(
        '${e.runtimeType} #${e.pointer} ${e.kind.name} '
        '(${p.dx.round()},${p.dy.round()})',
      );
    }
  }

  void _onFocus() {
    final f = FocusManager.instance.primaryFocus;
    if (identical(f, _focus)) return;
    _focus = f;
    _log('Fokus → ${f?.context?.widget.runtimeType}');
  }

  bool _onKey(KeyEvent e) {
    _log('Taste ${e.runtimeType} ${e.logicalKey.keyLabel}');
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _log('Lebenszyklus ${state.name}');
  }

  @override
  void didChangeMetrics() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return;
    final v = views.first;
    final r = v.devicePixelRatio;
    final size = v.physicalSize / r;
    final m =
        'Fenster ${size.width.round()}x${size.height.round()} '
        'Tastatur ${(v.viewInsets.bottom / r).round()}';
    if (m == _lastMetrics) return;
    _lastMetrics = m;
    _log(m);
  }

  @override
  Future<bool> didPopRoute() async {
    _log('System: Zurück (popRoute)');
    return false;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _log('push ${route.runtimeType}');
    if (route is PopupRoute && !_reporting) {
      _menu = route;
      _openedAt = _clock.elapsedMilliseconds;
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _ended('pop', route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _ended('remove', route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _log('replace ${oldRoute?.runtimeType} → ${newRoute?.runtimeType}');
    if (oldRoute != null) _ended('replace', oldRoute);
  }

  @override
  void didStartUserGesture(
    Route<dynamic> route,
    Route<dynamic>? previousRoute,
  ) {
    _log('Wischgeste auf ${route.runtimeType}');
  }

  void _ended(String how, Route<dynamic> route) {
    _log('$how ${route.runtimeType}');
    if (!identical(route, _menu)) return;
    _menu = null;
    final ms = _clock.elapsedMilliseconds - _openedAt;
    if (ms >= 1500) return;
    final stack = StackTrace.current
        .toString()
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .take(30)
        .join('\n');
    final report =
        'Menü nach $ms ms zu ($how)\n\n'
        'Ereignisse (ms seit App-Start):\n${_events.join('\n')}\n\n'
        'Aufrufkette:\n$stack';
    Clipboard.setData(ClipboardData(text: report));
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(report));
  }

  Future<void> _show(String report) async {
    final context = rootNavigatorKey.currentContext;
    if (context == null || _reporting) return;
    _reporting = true;
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Test: Menü ging sofort zu'),
          content: SingleChildScrollView(
            child: SelectableText(
              'Der Bericht liegt schon in der Zwischenablage.\n\n$report',
              style: const TextStyle(fontSize: 11),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: report)),
              child: const Text('Kopieren'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Schließen'),
            ),
          ],
        ),
      );
    } finally {
      _reporting = false;
    }
  }
}
