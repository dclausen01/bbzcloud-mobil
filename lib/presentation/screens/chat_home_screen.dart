/// BBZCloud Mobile - Chat Home Screen
///
/// The stashcat-chat WebView is the primary surface. App-switching
/// happens through the drawer (phone) or permanent sidebar (tablet).
///
/// See docs/STASHCAT_CHAT_INTEGRATION.md for the bridge contract.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/core/constants/app_strings.dart';
import 'package:bbzcloud_mobil/core/utils/platform_utils.dart';
import 'package:bbzcloud_mobil/presentation/providers/chat_state_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/current_webview_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/user_provider.dart';
import 'package:bbzcloud_mobil/presentation/screens/onboarding_screen.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_drawer.dart';
import 'package:bbzcloud_mobil/presentation/widgets/chat_webview.dart';
import 'package:bbzcloud_mobil/presentation/providers/apps_provider.dart';
import 'package:bbzcloud_mobil/presentation/screens/app_screen.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_webview.dart';
import 'package:bbzcloud_mobil/presentation/widgets/offline_banner.dart';

class ChatHomeScreen extends ConsumerWidget {
  const ChatHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userState = ref.watch(userProvider);
    final isTablet = PlatformUtils.isTablet(context);

    return userState.when(
      data: (user) {
        if (user == null) return const OnboardingScreen();
        return isTablet ? _buildTablet(context, ref) : _buildPhone(context);
      },
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) =>
          Scaffold(body: Center(child: Text('Fehler beim Laden: $error'))),
    );
  }

  // -- Phone -----------------------------------------------------------------
  //
  // Phone is full-bleed chat. Navigation happens through the draggable
  // overlay button rendered by ChatWebView – tap shows the app switcher,
  // long-press opens the side drawer (settings, todos, manage apps).
  // No AppBar; the chat renders its own header inside the WebView.
  Widget _buildPhone(BuildContext context) {
    return Scaffold(
      drawer: const AppDrawer(),
      // resizeToAvoidBottomInset bleibt Flutter-Standard (true). Mit
      // SystemUiMode.edgeToEdge greift das fuer Standard-IMEs, NICHT
      // aber zuverlaessig fuer Gboard's Emoji-Picker (groesseres
      // Floating-Panel, andere Window-Flags). Wir handeln den IME-
      // Inset deshalb explizit ueber MediaQuery.viewInsetsOf, damit
      // der WebView immer genau ueber der Tastatur endet - egal
      // welche.
      body: const _ChatBodyWithIME(),
    );
  }

  // (Back-Navigation: WillPopScope wird in ChatWebView selbst gehandhabt,
  // damit der Controller dort verfügbar ist.)

  // -- Tablet ----------------------------------------------------------------

  Widget _buildTablet(BuildContext context, WidgetRef ref) {
    final activeWebView = ref.watch(tabletWebViewProvider);

    return Scaffold(
      body: Row(
        children: [
          const SizedBox(width: 300, child: AppDrawer()),
          VerticalDivider(width: 1, color: Theme.of(context).dividerColor),
          Expanded(
            child: activeWebView.hasWebView
                ? _TabletAppPane(
                    key: ValueKey(activeWebView.appId),
                    appId: activeWebView.appId!,
                    onClose: () =>
                        ref.read(tabletWebViewProvider.notifier).clearWebView(),
                  )
                : const _TabletChatPane(),
          ),
        ],
      ),
    );
  }
}

/// Eine App rechts neben der Seitenleiste (Tablet).
class _TabletAppPane extends ConsumerStatefulWidget {
  const _TabletAppPane({super.key, required this.appId, required this.onClose});

  final String appId;
  final VoidCallback onClose;

  @override
  ConsumerState<_TabletAppPane> createState() => _TabletAppPaneState();
}

class _TabletAppPaneState extends ConsumerState<_TabletAppPane> {
  AppWebViewController? _controller;

  @override
  void initState() {
    super.initState();
    final app = ref.read(launcherAppByIdProvider(widget.appId));
    if (app != null) _controller = AppWebViewController.forApp(app);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    if (c == null) return const _TabletChatPane();
    return AppScreen(
      controller: c,
      ownsController: false,
      onClose: widget.onClose,
      closeIcon: Icons.close,
    );
  }
}

class _TabletChatPane extends StatelessWidget {
  const _TabletChatPane();

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Column(
      children: [
        AppBar(
          title: const _ChatAppBarTitle(),
          automaticallyImplyLeading: false,
        ),
        const OfflineBanner(),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: const ChatWebView(),
          ),
        ),
      ],
    );
  }
}

/// Hostet die ChatWebView auf dem Phone und respektiert den
/// IME-Inset auch fuer den Gboard-Emoji-Picker (der mit edge-to-edge
/// vom Scaffold-Auto-Resize nicht zuverlaessig erfasst wird).
class _ChatBodyWithIME extends StatelessWidget {
  const _ChatBodyWithIME();

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: const ChatWebView(),
          ),
        ),
        // Offline-Banner respektiert die Status-Bar via eigener
        // SafeArea() im Banner-Widget.
        const Positioned(top: 0, left: 0, right: 0, child: OfflineBanner()),
      ],
    );
  }
}

/// AppBar title with live unread badge fed by the JS bridge.
class _ChatAppBarTitle extends ConsumerWidget {
  const _ChatAppBarTitle();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(chatUnreadProvider);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(AppStrings.appTitle),
        if (unread > 0) ...[
          const SizedBox(width: 8),
          _UnreadBadge(count: unread),
        ],
      ],
    );
  }
}

class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.error,
        borderRadius: BorderRadius.circular(12),
      ),
      constraints: const BoxConstraints(minWidth: 22, minHeight: 18),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}
