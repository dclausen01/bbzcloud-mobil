/// BBZ Cloud Mobile - Startseite
///
/// Vier Bereiche: Chat, Apps, Aufgaben, Mehr. Telefone zeigen sie in einer
/// Leiste unten, Tablets (kürzere Seite ab 600 dp) in einer Leiste links.
/// Das Layout hängt am Gerät, nicht an der Drehung: Drehen baut nichts neu
/// auf, der Chat lädt nicht neu.
///
/// Geöffnete Apps bleiben im Hintergrund erhalten (siehe [HomeController]).
/// Auf dem Telefon liegt die App im Vordergrund über allem, auf dem Tablet
/// neben der Leiste. Tablets können den Bildschirm teilen: Chat oder eine
/// App in der ersten Hälfte, eine weitere App in der zweiten.
///
/// Die Zurück-Taste wird nur hier behandelt: App zurück bzw. ausblenden,
/// sonst zurück zum Chat, im Chat an den Chat weitergeben. Im geteilten
/// Bildschirm gilt sie für die zuletzt angetippte Hälfte.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/core/utils/platform_utils.dart';
import 'package:bbzcloud_mobil/data/models/launcher_app.dart';
import 'package:bbzcloud_mobil/presentation/providers/apps_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/chat_state_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/home_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/todo_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/user_provider.dart';
import 'package:bbzcloud_mobil/presentation/screens/app_screen.dart';
import 'package:bbzcloud_mobil/presentation/screens/apps_screen.dart';
import 'package:bbzcloud_mobil/presentation/screens/onboarding_screen.dart';
import 'package:bbzcloud_mobil/presentation/screens/settings_screen.dart';
import 'package:bbzcloud_mobil/presentation/screens/todos_screen.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_icon.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_webview.dart';
import 'package:bbzcloud_mobil/presentation/widgets/chat_webview.dart';
import 'package:bbzcloud_mobil/presentation/widgets/offline_banner.dart';
import 'package:bbzcloud_mobil/presentation/widgets/split_layout.dart';

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userState = ref.watch(userProvider);
    return userState.when(
      data: (user) => user == null ? const OnboardingScreen() : const _Shell(),
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) =>
          Scaffold(body: Center(child: Text('Fehler beim Laden: $error'))),
    );
  }
}

class _Shell extends ConsumerStatefulWidget {
  const _Shell();

  @override
  ConsumerState<_Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<_Shell> {
  final _chatKey = GlobalKey<ChatWebViewState>();

  /// Bereiche, die schon einmal gezeigt wurden. Sie bleiben danach
  /// aufgebaut (Scrollposition, Eingaben); der Chat ist immer aufgebaut.
  final Set<HomeTab> _built = {HomeTab.chat};

  /// Anteil der ersten Hälfte, solange der Trenner gezogen wird.
  final _dragRatio = ValueNotifier<double?>(null);

  @override
  void dispose() {
    _dragRatio.dispose();
    super.dispose();
  }

  void _select(HomeTab tab) {
    final home = ref.read(homeControllerProvider);
    if (tab == HomeTab.chat &&
        home.chatVisible &&
        home.focusedPane == SplitPane.primary) {
      _chatKey.currentState?.goToChatHome();
      return;
    }
    home.selectTab(tab);
  }

  Future<void> _onBack() async {
    final home = ref.read(homeControllerProvider);
    if (home.isSplit && home.focusedPane == SplitPane.secondary) {
      final side = home.sideApp;
      if (side == null || !await side.goBack()) home.endSplit();
      return;
    }
    final app = home.foregroundApp;
    if (app != null) {
      if (!await app.goBack()) home.hideApp();
      return;
    }
    if (home.tab != HomeTab.chat) {
      home.showChat();
      return;
    }
    final chat = _chatKey.currentState;
    if (chat == null) {
      await SystemNavigator.pop();
    } else {
      await chat.handleBack();
    }
  }

  /// „Bildschirm teilen …“ aus einer App: [current] kommt in die zweite
  /// Hälfte, in die erste der Chat oder die gewählte App.
  Future<void> _pickPartner(AppWebViewController current) async {
    final choice = await _chooseForSplit(
      title: 'Neben ${current.title} anzeigen',
      hint:
          'Erscheint links (im Hochformat oben). Den Trenner kannst du '
          'verschieben; ganz an den Rand gezogen beendet er die Teilung.',
      excludeId: current.id,
      offerChat: true,
    );
    if (choice == null || !mounted) return;
    final home = ref.read(homeControllerProvider);
    final partner = choice.app;
    home.showBeside(current.id, tab: partner == null ? HomeTab.chat : null);
    if (partner != null) home.openApp(partner);
  }

  /// „Teilen“ im Chat: Der Chat bleibt in der ersten Hälfte, die gewählte
  /// App kommt in die zweite.
  Future<void> _pickBesideChat() async {
    final choice = await _chooseForSplit(
      title: 'Neben dem Chat anzeigen',
      hint:
          'Erscheint rechts (im Hochformat unten). Den Trenner kannst du '
          'verschieben; ganz an den Rand gezogen beendet er die Teilung.',
    );
    final app = choice?.app;
    if (app == null || !mounted) return;
    ref.read(homeControllerProvider).openBeside(app);
  }

  /// Auswahl für die andere Hälfte, offene Apps zuerst. `null` heißt
  /// abgebrochen, `(app: null)` der Chat.
  Future<({LauncherApp? app})?> _chooseForSplit({
    required String title,
    required String hint,
    String? excludeId,
    bool offerChat = false,
  }) {
    final home = ref.read(homeControllerProvider);
    final openIds = {for (final c in home.openApps) c.id};
    final apps = ref
        .read(visibleAppsProvider)
        .where((a) => a.id != excludeId)
        .toList();
    apps.sort(
      (a, b) =>
          (openIds.contains(a.id) ? 0 : 1) - (openIds.contains(b.id) ? 0 : 1),
    );
    return showModalBottomSheet<({LauncherApp? app})>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        maxWidth: 560,
      ),
      builder: (sheetContext) {
        void pick(LauncherApp? app) =>
            Navigator.of(sheetContext).pop((app: app));
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: Text(
                  title,
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                subtitle: Text(hint),
              ),
              const Divider(),
              if (offerChat)
                ListTile(
                  leading: const Icon(Icons.chat_bubble_outline),
                  title: const Text('Chat'),
                  onTap: () => pick(null),
                ),
              for (final a in apps)
                ListTile(
                  leading: AppIcon.of(a, size: 32),
                  title: Text(a.title),
                  subtitle: openIds.contains(a.id)
                      ? const Text('Geöffnet')
                      : null,
                  onTap: () => pick(a),
                ),
            ],
          ),
        );
      },
    );
  }

  void _endDrag() {
    final ratio = _dragRatio.value;
    _dragRatio.value = null;
    if (ratio == null) return;
    final home = ref.read(homeControllerProvider);
    switch (SplitLayout.snap(ratio)) {
      case SplitSnapTo(ratio: final r):
        home.setSplitRatio(r);
      case SplitSnapClose(keepSide: final keepSide):
        home.endSplit(keepSide: keepSide);
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = ref.watch(homeControllerProvider);
    final wide = PlatformUtils.isWide(context);
    final foreground = home.foregroundApp;
    // Geteilt wird nur auf Tablets.
    final side = wide ? home.sideApp : null;
    _built.add(home.tab);

    if (!wide && home.isSplit) {
      // Fenster zu schmal geworden (z. B. Slide Over): Teilung beenden,
      // beide Apps bleiben offen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(homeControllerProvider).endSplit();
      });
    }

    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final chatAtRoot = ref.watch(
      chatStateProvider.select((s) => s.currentPath == '/'),
    );
    // Im Chat nur auf der Startsicht; in Unterhaltungen braucht das
    // Eingabefeld den Platz.
    final showBar =
        !wide &&
        foreground == null &&
        !keyboardOpen &&
        (home.tab != HomeTab.chat || chatAtRoot);

    final content = LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final layout = side != null
            ? SplitLayout.of(size, home.splitRatio)
            : null;
        final first = layout?.first ?? Offset.zero & size;
        return Stack(
          children: [
            _layer(
              key: const ValueKey('tab-chat'),
              rect: first,
              area: size,
              visible: home.chatVisible,
              onFocus: layout == null
                  ? null
                  : () => home.focusPane(SplitPane.primary),
              child: _ChatPane(chatKey: _chatKey),
            ),
            for (final tab in const [HomeTab.apps, HomeTab.todos, HomeTab.more])
              if (_built.contains(tab))
                _layer(
                  key: ValueKey('tab-${tab.name}'),
                  rect: first,
                  area: size,
                  visible: foreground == null && home.tab == tab,
                  onFocus: layout == null
                      ? null
                      : () => home.focusPane(SplitPane.primary),
                  child: switch (tab) {
                    HomeTab.apps => const AppsScreen(),
                    HomeTab.todos => const TodosScreen(),
                    _ => const SettingsScreen(),
                  },
                ),
            for (final c in home.openApps)
              if (layout != null && c.id == side?.id)
                _layer(
                  key: ValueKey('app-${c.id}'),
                  rect: layout.second,
                  area: size,
                  visible: true,
                  onFocus: () => home.focusPane(SplitPane.secondary),
                  child: AppScreen(
                    controller: c,
                    ownsController: false,
                    handlesBack: false,
                    closeIcon: Icons.close,
                    // Kreuz: Hälfte schließen, die App bleibt offen.
                    onClose: home.endSplit,
                    onEndSplit: () => home.endSplit(keepSide: true),
                    onQuit: () => home.closeApp(c.id),
                  ),
                )
              else
                _layer(
                  key: ValueKey('app-${c.id}'),
                  rect: first,
                  area: size,
                  visible: c.id == foreground?.id,
                  onFocus: layout == null
                      ? null
                      : () => home.focusPane(SplitPane.primary),
                  child: AppScreen(
                    controller: c,
                    ownsController: false,
                    active: c.id == foreground?.id,
                    handlesBack: false,
                    onClose: home.hideApp,
                    onSplit: wide && layout == null
                        ? () => _pickPartner(c)
                        : null,
                    onEndSplit: layout != null ? home.endSplit : null,
                    onQuit: () => home.closeApp(c.id),
                  ),
                ),
            if (layout != null) ...[
              _focusFrame(
                home.focusedPane == SplitPane.primary
                    ? layout.first
                    : layout.second,
                Theme.of(context).colorScheme.primary,
              ),
              _divider(layout, size),
              _dragPreview(size),
            ],
          ],
        );
      },
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        body: wide
            ? Row(
                children: [
                  _Rail(
                    home: home,
                    onSelect: _select,
                    // Der Chat hat keine Kopfleiste: Teilen sitzt hier.
                    onSplitChat: home.chatVisible && !home.isSplit
                        ? _pickBesideChat
                        : null,
                  ),
                  const VerticalDivider(width: 1, thickness: 1),
                  Expanded(key: const ValueKey('content'), child: content),
                ],
              )
            : content,
        // Ausgeblendet null statt leer: Sonst nimmt der Scaffold dem
        // Inhalt den unteren Systemabstand weg.
        bottomNavigationBar: showBar
            ? _BottomBar(home: home, onSelect: _select)
            : null,
      ),
    );
  }

  /// Ein Bereich oder eine App: unsichtbar bleibt er aufgebaut, zeichnet
  /// aber nichts und hält seine Animationen an. Beim Teilen ändert sich nur
  /// [rect]; die Stelle im Baum bleibt, WebViews laden also nicht neu.
  /// Ränder (Statusleiste, Home-Leiste) bekommt nur, wer am Rand von [area]
  /// liegt: Die untere Hälfte braucht oben keinen Platz für die Uhrzeit.
  Widget _layer({
    required Key key,
    required Rect rect,
    required Size area,
    required bool visible,
    required VoidCallback? onFocus,
    required Widget child,
  }) {
    return Positioned.fromRect(
      key: key,
      rect: rect,
      // Die Ränder von hier unten nehmen, nicht vom Kontext der Shell: Der
      // Scaffold hat den Platz für die Tastatur schon abgezogen. Von oben
      // genommen kam er zurück, die App-Seite zog ihn ein zweites Mal ab,
      // und im Querformat auf dem iPad blieb der Seite keine Höhe mehr – die
      // Tastatur ging sofort wieder zu.
      child: Builder(
        builder: (context) => MediaQuery.removePadding(
          context: context,
          removeLeft: rect.left > 0,
          removeTop: rect.top > 0,
          removeRight: rect.right < area.width,
          removeBottom: rect.bottom < area.height,
          child: Offstage(
            offstage: !visible,
            child: TickerMode(
              enabled: visible,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: onFocus == null ? null : (_) => onFocus(),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Rahmen um die Hälfte, auf die sich Zurück-Taste und Leiste beziehen.
  Widget _focusFrame(Rect rect, Color color) {
    return Positioned.fromRect(
      key: const ValueKey('split-focus'),
      rect: rect,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: color.withValues(alpha: 0.7), width: 2),
          ),
        ),
      ),
    );
  }

  /// Trenner zwischen den Hälften: ziehen, beim Loslassen einrasten;
  /// doppelt tippen = halbe-halbe.
  Widget _divider(SplitLayout layout, Size size) {
    final horizontal = layout.axis == Axis.horizontal;
    final total = horizontal ? size.width : size.height;
    const grab = 10.0; // zusätzliche Greiffläche auf jeder Seite
    final d = layout.divider;
    final rect = horizontal
        ? Rect.fromLTRB(d.left - grab, d.top, d.right + grab, d.bottom)
        : Rect.fromLTRB(d.left, d.top - grab, d.right, d.bottom + grab);
    final home = ref.read(homeControllerProvider);

    void start(DragStartDetails _) => _dragRatio.value = home.splitRatio;
    void update(DragUpdateDetails details) {
      final current = _dragRatio.value ?? home.splitRatio;
      _dragRatio.value = (current + (details.primaryDelta ?? 0) / total).clamp(
        0.0,
        1.0,
      );
    }

    void end(DragEndDetails _) => _endDrag();
    void cancel() => _dragRatio.value = null;

    return Positioned.fromRect(
      key: const ValueKey('split-divider'),
      rect: rect,
      child: Semantics(
        label: 'Trenner verschieben',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: () => home.setSplitRatio(0.5),
          onHorizontalDragStart: horizontal ? start : null,
          onHorizontalDragUpdate: horizontal ? update : null,
          onHorizontalDragEnd: horizontal ? end : null,
          onHorizontalDragCancel: horizontal ? cancel : null,
          onVerticalDragStart: horizontal ? null : start,
          onVerticalDragUpdate: horizontal ? null : update,
          onVerticalDragEnd: horizontal ? null : end,
          onVerticalDragCancel: horizontal ? null : cancel,
          child: Padding(
            padding: horizontal
                ? const EdgeInsets.symmetric(horizontal: grab)
                : const EdgeInsets.symmetric(vertical: grab),
            child: _SplitHandle(axis: layout.axis),
          ),
        ),
      ),
    );
  }

  /// Linie, wo der Trenner beim Loslassen landet; rot, wenn die Teilung
  /// dann endet. Die WebViews werden erst danach umgebaut, das ruckelt
  /// weniger als bei jedem Bild.
  Widget _dragPreview(Size size) {
    return Positioned.fill(
      key: const ValueKey('split-preview'),
      child: IgnorePointer(
        child: ValueListenableBuilder<double?>(
          valueListenable: _dragRatio,
          builder: (context, ratio, _) {
            if (ratio == null) return const SizedBox.shrink();
            final scheme = Theme.of(context).colorScheme;
            final closes = SplitLayout.snap(ratio) is SplitSnapClose;
            final line = SplitLayout.of(size, ratio).divider;
            return Stack(
              children: [
                Positioned.fromRect(
                  rect: line,
                  child: ColoredBox(
                    color: (closes ? scheme.error : scheme.primary).withValues(
                      alpha: 0.8,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Sichtbarer Trenner mit Griff.
class _SplitHandle extends StatelessWidget {
  const _SplitHandle({required this.axis});
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final horizontal = axis == Axis.horizontal;
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Container(
          width: horizontal ? 4 : 40,
          height: horizontal ? 40 : 4,
          decoration: BoxDecoration(
            color: scheme.outline,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}

// --- Chat --------------------------------------------------------------------

class _ChatPane extends StatelessWidget {
  const _ChatPane({required this.chatKey});
  final GlobalKey<ChatWebViewState> chatKey;

  @override
  Widget build(BuildContext context) {
    // Den Tastatur-Abstand selbst einrechnen: Mit edge-to-edge erfasst der
    // Scaffold den Emoji-Bereich von Gboard nicht zuverlässig.
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: ChatWebView(key: chatKey),
          ),
        ),
        const Positioned(top: 0, left: 0, right: 0, child: OfflineBanner()),
      ],
    );
  }
}

// --- Navigation --------------------------------------------------------------

class _Destination {
  const _Destination(this.tab, this.label, this.icon, this.selectedIcon);
  final HomeTab tab;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const _destinations = [
  _Destination(
    HomeTab.chat,
    'Chat',
    Icons.chat_bubble_outline,
    Icons.chat_bubble,
  ),
  _Destination(HomeTab.apps, 'Apps', Icons.apps_outlined, Icons.apps),
  _Destination(
    HomeTab.todos,
    'Aufgaben',
    Icons.check_circle_outline,
    Icons.check_circle,
  ),
  _Destination(HomeTab.more, 'Mehr', Icons.menu, Icons.menu_open),
];

/// Symbol eines Bereichs, beim Chat mit Zahl der ungelesenen Nachrichten.
class _DestinationIcon extends ConsumerWidget {
  const _DestinationIcon(this.destination, {this.selected = false});
  final _Destination destination;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final icon = Icon(selected ? destination.selectedIcon : destination.icon);
    if (destination.tab == HomeTab.chat) {
      final unread = ref.watch(chatUnreadProvider);
      return Badge(
        isLabelVisible: unread > 0,
        label: Text(unread > 99 ? '99+' : '$unread'),
        child: icon,
      );
    }
    if (destination.tab == HomeTab.apps) {
      final open = ref.watch(
        homeControllerProvider.select((h) => h.openApps.length),
      );
      return Badge(isLabelVisible: open > 0, label: Text('$open'), child: icon);
    }
    if (destination.tab == HomeTab.todos) {
      // Heute fällige und überfällige Aufgaben. Lädt die Aufgaben schon
      // beim Start, dabei werden auch die Erinnerungen abgeglichen.
      final due = ref.watch(dueTodoCountProvider);
      return Badge(isLabelVisible: due > 0, label: Text('$due'), child: icon);
    }
    return icon;
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.home, required this.onSelect});
  final HomeController home;
  final ValueChanged<HomeTab> onSelect;

  @override
  Widget build(BuildContext context) {
    return NavigationBar(
      selectedIndex: home.tab.index,
      onDestinationSelected: (i) => onSelect(HomeTab.values[i]),
      destinations: [
        for (final d in _destinations)
          NavigationDestination(
            icon: _DestinationIcon(d),
            selectedIcon: _DestinationIcon(d, selected: true),
            label: d.label,
          ),
      ],
    );
  }
}

class _Rail extends ConsumerWidget {
  const _Rail({required this.home, required this.onSelect, this.onSplitChat});
  final HomeController home;
  final ValueChanged<HomeTab> onSelect;

  /// Knopf „Teilen“: eine App neben den Chat holen.
  final VoidCallback? onSplitChat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = home.openApps;
    final foregroundId = home.foregroundAppId;
    final sideId = home.sideAppId;
    return SafeArea(
      right: false,
      child: NavigationRail(
        selectedIndex: foregroundId == null ? home.tab.index : null,
        onDestinationSelected: (i) => onSelect(HomeTab.values[i]),
        labelType: NavigationRailLabelType.all,
        groupAlignment: -1,
        destinations: [
          for (final d in _destinations)
            NavigationRailDestination(
              icon: _DestinationIcon(d),
              selectedIcon: _DestinationIcon(d, selected: true),
              label: Text(d.label),
            ),
        ],
        // Unter den Bereichen: „Teilen“ (nur im Chat) und die offenen Apps
        // (höchstens vier).
        trailing: open.isEmpty && onSplitChat == null
            ? null
            : Column(
                children: [
                  if (onSplitChat != null) ...[
                    const SizedBox(width: 48, child: Divider(height: 24)),
                    _RailAction(
                      key: const ValueKey('rail-split'),
                      icon: Icons.vertical_split_outlined,
                      label: 'Teilen',
                      tooltip: 'Bildschirm teilen: eine App neben dem Chat',
                      onTap: onSplitChat!,
                    ),
                  ],
                  if (open.isNotEmpty) ...[
                    const SizedBox(width: 48, child: Divider(height: 24)),
                    for (final c in open)
                      _RailApp(
                        controller: c,
                        selected: c.id == foregroundId || c.id == sideId,
                        onTap: () => home.showApp(c.id),
                        onClose: () => home.closeApp(c.id),
                      ),
                  ],
                ],
              ),
      ),
    );
  }
}

/// Knopf in der Tablet-Leiste, gestaltet wie ein Bereich.
class _RailAction extends StatelessWidget {
  const _RailAction({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Offene App in der Tablet-Leiste; lange drücken schließt sie.
class _RailApp extends ConsumerWidget {
  const _RailApp({
    required this.controller,
    required this.selected,
    required this.onTap,
    required this.onClose,
  });

  final AppWebViewController controller;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(launcherAppByIdProvider(controller.id));
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: '${controller.title} (lange drücken zum Schließen)',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          onLongPress: onClose,
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? scheme.primary : Colors.transparent,
                width: 2,
              ),
            ),
            child: app == null
                ? const Icon(Icons.public)
                : AppIcon.of(app, size: 40),
          ),
        ),
      ),
    );
  }
}
