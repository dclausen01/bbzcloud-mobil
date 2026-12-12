/// BBZ Cloud Mobile - Apps verwalten
///
/// Reihenfolge per Ziehen, Sichtbarkeit per Schalter, eigene Apps
/// hinzufügen, bearbeiten und löschen.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bbzcloud_mobil/data/models/launcher_app.dart';
import 'package:bbzcloud_mobil/presentation/providers/apps_provider.dart';
import 'package:bbzcloud_mobil/presentation/widgets/app_icon.dart';
import 'package:bbzcloud_mobil/presentation/widgets/custom_app_dialog.dart';

class AppsManageScreen extends ConsumerWidget {
  const AppsManageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apps = ref.watch(allAppsProvider);
    final settings = ref.watch(appSettingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Apps verwalten')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showDialog(
          context: context,
          builder: (_) => const CustomAppDialog(),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Eigene App'),
      ),
      body: apps.isEmpty
          ? const Center(child: Text('Keine Apps verfügbar'))
          : ReorderableListView.builder(
              padding: const EdgeInsets.only(top: 8, bottom: 96),
              header: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'Zum Sortieren gedrückt halten und ziehen. Ausgeblendete '
                  'Apps erscheinen nicht auf der Apps-Seite.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              itemCount: apps.length,
              // newIndex ist hier schon um das entfernte Element bereinigt.
              onReorderItem: (oldIndex, newIndex) {
                final ids = apps.map((a) => a.id).toList();
                final moved = ids.removeAt(oldIndex);
                ids.insert(newIndex, moved);
                ref.read(appSettingsProvider.notifier).reorderApps(ids);
              },
              itemBuilder: (context, index) {
                final app = apps[index];
                final visible = settings.isVisible(
                  app.id,
                  fallback: app.visibleByDefault,
                );
                return _Row(
                  key: ValueKey(app.id),
                  app: app,
                  visible: visible,
                  onVisibleChanged: (v) => ref
                      .read(appSettingsProvider.notifier)
                      .setVisible(app.id, v),
                );
              },
            ),
    );
  }
}

class _Row extends ConsumerWidget {
  const _Row({
    super.key,
    required this.app,
    required this.visible,
    required this.onVisibleChanged,
  });

  final LauncherApp app;
  final bool visible;
  final ValueChanged<bool> onVisibleChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final custom = app.custom;
    return ListTile(
      leading: AppIcon.of(app, size: 40, dimmed: !visible),
      title: Text(app.title),
      subtitle: custom != null
          ? const Text('Eigene App')
          : (app.description != null ? Text(app.description!) : null),
      onTap: custom == null
          ? () => onVisibleChanged(!visible)
          : () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              builder: (sheetContext) => SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.edit_outlined),
                      title: const Text('Bearbeiten'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        showDialog(
                          context: context,
                          builder: (_) => CustomAppDialog(existingApp: custom),
                        );
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.delete_outline,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      title: const Text('Löschen'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _confirmDelete(context, ref);
                      },
                    ),
                  ],
                ),
              ),
            ),
      trailing: Switch(value: visible, onChanged: onVisibleChanged),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eigene App löschen?'),
        content: Text('„${app.title}“ wird entfernt.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(customAppsProvider.notifier).deleteApp(app.id);
    }
  }
}
