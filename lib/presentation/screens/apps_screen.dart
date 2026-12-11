/// BBZ Cloud Mobile - Apps
///
/// Startfläche für alle Apps: oben die offenen Apps, darunter die Apps der
/// Schule, weitere Werkzeuge und eigene Apps. Lange drücken zeigt Details
/// und Aktionen (auf Tablets auch „Daneben anzeigen“).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/core/utils/platform_utils.dart';
import 'package:bbzcloud_mobil/data/models/launcher_app.dart';
import 'package:bbzcloud_mobil/presentation/providers/apps_provider.dart';
import 'package:bbzcloud_mobil/presentation/providers/home_provider.dart';
import 'package:bbzcloud_mobil/presentation/screens/apps_manage_screen.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_icon.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_webview.dart';
import 'package:bbzcloud_mobil/presentation/widgets/custom_app_dialog.dart';

class AppsScreen extends ConsumerWidget {
  const AppsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apps = ref.watch(visibleAppsProvider);
    final home = ref.watch(homeControllerProvider);
    final open = home.openApps;

    final school = <LauncherApp>[];
    final more = <LauncherApp>[];
    final custom = <LauncherApp>[];
    for (final app in apps) {
      if (app.isCustom) {
        custom.add(app);
      } else if (app.definition?.section == AppSection.more) {
        more.add(app);
      } else {
        school.add(app);
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Apps'),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: 'Apps anpassen',
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const AppsManageScreen())),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          if (open.isNotEmpty) ...[
            const _SectionHeader('Geöffnet'),
            SliverToBoxAdapter(child: _OpenAppsRow(apps: open)),
          ],
          if (school.isNotEmpty) ...[
            const _SectionHeader('Schule'),
            _AppGrid(apps: school),
          ],
          if (more.isNotEmpty) ...[
            const _SectionHeader('Weitere Werkzeuge'),
            _AppGrid(apps: more),
          ],
          const _SectionHeader('Eigene Apps'),
          _AppGrid(apps: custom, showAddTile: true),
          if (apps.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    'Alle Apps sind ausgeblendet. Über „Apps anpassen“ '
                    'oben rechts holst du sie zurück.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        child: Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Offene Apps als Chips mit Schließen-Knopf.
class _OpenAppsRow extends ConsumerWidget {
  const _OpenAppsRow({required this.apps});
  final List<AppWebViewController> apps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.read(homeControllerProvider);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final c in apps)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InputChip(
                avatar: _ControllerIcon(controller: c),
                label: Text(c.title),
                onPressed: () => home.showApp(c.id),
                onDeleted: () => home.closeApp(c.id),
                deleteButtonTooltipMessage: '${c.title} schließen',
              ),
            ),
        ],
      ),
    );
  }
}

class _ControllerIcon extends ConsumerWidget {
  const _ControllerIcon({required this.controller});
  final AppWebViewController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(launcherAppByIdProvider(controller.id));
    if (app == null) return const Icon(Icons.public, size: 18);
    return AppIcon.of(app, size: 24);
  }
}

class _AppGrid extends StatelessWidget {
  const _AppGrid({required this.apps, this.showAddTile = false});
  final List<LauncherApp> apps;
  final bool showAddTile;

  @override
  Widget build(BuildContext context) {
    final count = apps.length + (showAddTile ? 1 : 0);
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 104,
          mainAxisExtent: 112,
          crossAxisSpacing: 4,
          mainAxisSpacing: 4,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, i) =>
              i < apps.length ? _AppTile(app: apps[i]) : const _AddTile(),
          childCount: count,
        ),
      ),
    );
  }
}

class _AppTile extends ConsumerWidget {
  const _AppTile({required this.app});
  final LauncherApp app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOpen = ref.watch(
      homeControllerProvider.select((h) => h.isOpen(app.id)),
    );
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: isOpen ? '${app.title}, geöffnet' : app.title,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => ref.read(homeControllerProvider).openApp(app),
        onLongPress: () => _showDetails(context, ref, app),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AppIcon.of(app, size: 56),
                  if (isOpen)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.colorScheme.surface,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                app.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => const CustomAppDialog(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(56 * 0.28),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Icon(Icons.add, color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 8),
            Text(
              'Hinzufügen',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showDetails(
  BuildContext context,
  WidgetRef ref,
  LauncherApp app,
) {
  final home = ref.read(homeControllerProvider);
  final isOpen = home.isOpen(app.id);
  final canSplit = PlatformUtils.isWide(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      void close() => Navigator.of(sheetContext).pop();
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              leading: AppIcon.of(app, size: 44),
              title: Text(app.title, style: theme.textTheme.titleMedium),
              subtitle: Text(
                app.description ?? Uri.tryParse(app.url)?.host ?? app.url,
              ),
            ),
            if (app.hasAutoLogin)
              const ListTile(
                dense: true,
                leading: Icon(Icons.key_outlined),
                title: Text('Meldet sich automatisch an'),
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.open_in_new),
              title: Text(isOpen ? 'Anzeigen' : 'Öffnen'),
              onTap: () {
                close();
                home.openApp(app);
              },
            ),
            if (canSplit)
              ListTile(
                leading: const Icon(Icons.vertical_split_outlined),
                title: const Text('Daneben anzeigen'),
                subtitle: const Text('Bildschirm teilen'),
                onTap: () {
                  close();
                  home.openBeside(app);
                },
              ),
            if (isOpen)
              ListTile(
                leading: const Icon(Icons.power_settings_new),
                title: const Text('Schließen'),
                onTap: () {
                  close();
                  home.closeApp(app.id);
                },
              ),
            ListTile(
              leading: const Icon(Icons.open_in_browser),
              title: const Text('Im Browser öffnen'),
              onTap: () {
                close();
                launchUrl(
                  Uri.parse(app.url),
                  mode: LaunchMode.externalApplication,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('Ausblenden'),
              onTap: () {
                close();
                home.closeApp(app.id);
                ref
                    .read(appSettingsProvider.notifier)
                    .setVisible(app.id, false);
              },
            ),
          ],
        ),
      );
    },
  );
}
