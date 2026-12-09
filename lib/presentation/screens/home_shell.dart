/// BBZ Cloud Mobile - Startseite
///
/// Vier Bereiche: Chat, Apps, Aufgaben, Mehr. Telefone zeigen sie in einer
/// Leiste unten, Tablets (kürzere Seite ab 600 dp) in einer Leiste links.
/// Das Layout hängt am Gerät, nicht an der Drehung: Drehen baut nichts neu
/// auf, der Chat lädt nicht neu.
///
/// Geöffnete Apps bleiben im Hintergrund erhalten (siehe [HomeController]).
/// Auf dem Telefon liegt die App im Vordergrund über allem, auf dem Tablet
/// neben der Leiste.
///
/// Die Zurück-Taste wird nur hier behandelt: App zurück bzw. ausblenden,
/// sonst zurück zum Chat, im Chat an den Chat weitergeben.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/core/utils/platform_utils.dart';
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

  void _select(HomeTab tab) {
    final home = ref.read(homeControllerProvider);
    if (tab == HomeTab.chat && home.chatVisible) {
      _chatKey.currentState?.goToChatHome();
      return;
    }
    home.selectTab(tab);
  }

  Future<void> _onBack() async {
    final home = ref.read(homeControllerProvider);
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

  @override
  Widget build(BuildContext context) {
    final home = ref.watch(homeControllerProvider);
    final wide = PlatformUtils.isWide(context);
    final foreground = home.foregroundApp;
    _built.add(home.tab);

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

    final content = Stack(
      fit: StackFit.expand,
      children: [
        _layer(
          key: const ValueKey('tab-chat'),
          visible: home.chatVisible,
          child: _ChatPane(chatKey: _chatKey),
        ),
        for (final tab in const [HomeTab.apps, HomeTab.todos, HomeTab.more])
          if (_built.contains(tab))
            _layer(
              key: ValueKey('tab-${tab.name}'),
              visible: foreground == null && home.tab == tab,
              child: switch (tab) {
                HomeTab.apps => const AppsScreen(),
                HomeTab.todos => const TodosScreen(),
                _ => const SettingsScreen(),
              },
            ),
        for (final c in home.openApps)
          _layer(
            key: ValueKey('app-${c.id}'),
            visible: c.id == foreground?.id,
            child: AppScreen(
              controller: c,
              ownsController: false,
              active: c.id == foreground?.id,
              handlesBack: false,
              onClose: home.hideApp,
              onQuit: () => home.closeApp(c.id),
            ),
          ),
      ],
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
                  _Rail(home: home, onSelect: _select),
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
  /// aber nichts und hält seine Animationen an.
  Widget _layer({
    required Key key,
    required bool visible,
    required Widget child,
  }) {
    return KeyedSubtree(
      key: key,
      child: Offstage(
        offstage: !visible,
        child: TickerMode(enabled: visible, child: child),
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
  const _Rail({required this.home, required this.onSelect});
  final HomeController home;
  final ValueChanged<HomeTab> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = home.openApps;
    final foregroundId = home.foregroundAppId;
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
        // Offene Apps unter den Bereichen (höchstens vier).
        trailing: open.isEmpty
            ? null
            : Column(
                children: [
                  const SizedBox(width: 48, child: Divider(height: 24)),
                  for (final c in open)
                    _RailApp(
                      controller: c,
                      selected: c.id == foregroundId,
                      onTap: () => home.showApp(c.id),
                      onClose: () => home.closeApp(c.id),
                    ),
                ],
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
