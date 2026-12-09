/// BBZ Cloud Mobile - Apps
///
/// Eingebaute Apps aus [AppCatalog], eigene Apps aus der Datenbank sowie
/// Sichtbarkeit und Reihenfolge (SharedPreferences).
library;

import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/core/utils/app_logger.dart';
import 'package:bbzcloud_mobil/data/models/custom_app.dart';
import 'package:bbzcloud_mobil/data/models/launcher_app.dart';
import 'package:bbzcloud_mobil/data/models/user.dart';
import 'package:bbzcloud_mobil/data/services/database_service.dart';
import 'package:bbzcloud_mobil/presentation/providers/user_provider.dart';

const String _appSettingsKey = 'bbzcloud_app_settings';

/// App settings (visibility and order)
class AppSettings {
  final Map<String, bool> visibility;
  final Map<String, int> order;

  const AppSettings({
    required this.visibility,
    required this.order,
  });

  factory AppSettings.empty() {
    return const AppSettings(visibility: {}, order: {});
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      visibility: Map<String, bool>.from(json['visibility'] ?? {}),
      order: Map<String, int>.from(json['order'] ?? {}),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'visibility': visibility,
      'order': order,
    };
  }

  bool isVisible(String appId, {bool fallback = true}) =>
      visibility[appId] ?? fallback;
}

/// App settings provider
final appSettingsProvider = StateNotifierProvider<AppSettingsNotifier, AppSettings>((ref) {
  return AppSettingsNotifier();
});

class AppSettingsNotifier extends StateNotifier<AppSettings> {
  AppSettingsNotifier() : super(AppSettings.empty()) {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_appSettingsKey);
      
      if (jsonString != null) {
        final json = jsonDecode(jsonString) as Map<String, dynamic>;
        state = AppSettings.fromJson(json);
        logger.info('Loaded app settings');
      }
    } catch (error, stackTrace) {
      logger.error('Error loading app settings', error, stackTrace);
    }
  }

  Future<void> _saveSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = jsonEncode(state.toJson());
      await prefs.setString(_appSettingsKey, jsonString);
    } catch (error, stackTrace) {
      logger.error('Error saving app settings', error, stackTrace);
    }
  }

  /// Sichtbarkeit einer App setzen.
  Future<void> setVisible(String appId, bool visible) async {
    final newVisibility = Map<String, bool>.from(state.visibility);
    newVisibility[appId] = visible;
    
    state = AppSettings(
      visibility: newVisibility,
      order: state.order,
    );
    
    await _saveSettings();
    logger.info('Sichtbarkeit $appId: $visible');
  }

  /// Reorder apps
  Future<void> reorderApps(List<String> appIds) async {
    final newOrder = <String, int>{};
    
    for (int i = 0; i < appIds.length; i++) {
      newOrder[appIds[i]] = i;
    }
    
    state = AppSettings(
      visibility: state.visibility,
      order: newOrder,
    );
    
    await _saveSettings();
    logger.info('Reordered ${appIds.length} apps');
  }
}

/// Custom apps provider
final customAppsProvider = StateNotifierProvider<CustomAppsNotifier, AsyncValue<List<CustomApp>>>((ref) {
  final notifier = CustomAppsNotifier(ref);
  
  // Watch for user changes and reload apps
  ref.listen<AsyncValue<User?>>(
    userProvider,
    (previous, next) {
      next.whenData((user) {
        if (previous?.value?.id != user?.id) {
          notifier.reload();
        }
      });
    },
  );
  
  return notifier;
});

class CustomAppsNotifier extends StateNotifier<AsyncValue<List<CustomApp>>> {
  CustomAppsNotifier(this.ref) : super(const AsyncValue.loading()) {
    _loadCustomApps();
  }

  final Ref ref;
  final _database = DatabaseService.instance;

  /// Load custom apps from database
  Future<void> _loadCustomApps() async {
    state = const AsyncValue.loading();
    
    try {
      final userState = ref.read(userProvider);
      final userId = userState.value?.id;
      
      final apps = await _database.getCustomApps(userId);
      state = AsyncValue.data(apps);
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
    }
  }

  /// Add custom app with optimistic update
  Future<void> addApp(CustomApp app) async {
    // Save previous state for rollback
    final previousState = state;
    
    try {
      // Optimistic update: Add to state immediately
      state.whenData((apps) {
        state = AsyncValue.data([...apps, app]);
      });
      
      // Persist to database
      await _database.saveCustomApp(app);
      
      // Verify by reloading (but don't fail if reload has issues)
      try {
        await reload();
      } catch (reloadError) {
        logger.warning('Reload after add failed, but app was saved', reloadError);
        // Keep optimistic state since save succeeded
      }
    } catch (error, stackTrace) {
      // Rollback to previous state on failure
      state = previousState;
      logger.error('Failed to add custom app', error, stackTrace);
      rethrow;
    }
  }

  /// Update custom app with optimistic update
  Future<void> updateApp(CustomApp app) async {
    // Save previous state for rollback
    final previousState = state;
    
    try {
      // Optimistic update: Replace in state immediately
      state.whenData((apps) {
        final updatedApps = apps.map((a) => a.id == app.id ? app : a).toList();
        state = AsyncValue.data(updatedApps);
      });
      
      // Persist to database
      await _database.updateCustomApp(app);
      
      // Verify by reloading (but don't fail if reload has issues)
      try {
        await reload();
      } catch (reloadError) {
        logger.warning('Reload after update failed, but app was updated', reloadError);
        // Keep optimistic state since update succeeded
      }
    } catch (error, stackTrace) {
      // Rollback to previous state on failure
      state = previousState;
      logger.error('Failed to update custom app', error, stackTrace);
      rethrow;
    }
  }

  /// Delete custom app with optimistic update
  Future<void> deleteApp(String appId) async {
    // Save previous state for rollback
    final previousState = state;
    
    try {
      // Optimistic update: Remove from state immediately
      state.whenData((apps) {
        final filteredApps = apps.where((a) => a.id != appId).toList();
        state = AsyncValue.data(filteredApps);
      });
      
      // Persist to database
      await _database.deleteCustomApp(appId);
      
      // Verify by reloading (but don't fail if reload has issues)
      try {
        await reload();
      } catch (reloadError) {
        logger.warning('Reload after delete failed, but app was deleted', reloadError);
        // Keep optimistic state since delete succeeded
      }
    } catch (error, stackTrace) {
      // Rollback to previous state on failure
      state = previousState;
      logger.error('Failed to delete custom app', error, stackTrace);
      rethrow;
    }
  }

  /// Reload custom apps
  Future<void> reload() async {
    await _loadCustomApps();
  }
}

/// Eingebaute Apps, die zur Rolle der angemeldeten Person passen.
final roleAppsProvider = Provider<List<AppDefinition>>((ref) {
  final user = ref.watch(userProvider).valueOrNull;
  if (user == null) return const [];
  return AppCatalog.forRole(user.role);
});

/// Alle Apps (eingebaut + eigene) in der eingestellten Reihenfolge.
final allAppsProvider = Provider<List<LauncherApp>>((ref) {
  final builtIn = ref.watch(roleAppsProvider);
  final customApps =
      ref.watch(customAppsProvider).valueOrNull ?? const <CustomApp>[];
  final settings = ref.watch(appSettingsProvider);

  final apps = <LauncherApp>[
    for (final d in builtIn) LauncherApp.builtIn(d),
    for (final c in customApps) LauncherApp.custom(c),
  ];

  // Ohne eigene Reihenfolge: Katalog-Reihenfolge, eigene Apps dahinter.
  final defaultOrder = <String, int>{
    for (var i = 0; i < apps.length; i++) apps[i].id: i,
  };
  int orderOf(LauncherApp a) =>
      settings.order[a.id] ?? (1000 + defaultOrder[a.id]!);

  apps.sort((a, b) => orderOf(a).compareTo(orderOf(b)));
  return apps;
});

/// Nur die sichtbaren Apps.
final visibleAppsProvider = Provider<List<LauncherApp>>((ref) {
  final settings = ref.watch(appSettingsProvider);
  return ref
      .watch(allAppsProvider)
      .where((a) => settings.isVisible(a.id, fallback: a.visibleByDefault))
      .toList(growable: false);
});

/// Eine App nach ID (eingebaut oder eigene), unabhängig von der Sichtbarkeit.
final launcherAppByIdProvider =
    Provider.family<LauncherApp?, String>((ref, id) {
  for (final a in ref.watch(allAppsProvider)) {
    if (a.id == id) return a;
  }
  return null;
});
