/// BBZ Cloud Mobile - Eine App auf der Apps-Seite
///
/// Fasst eingebaute Apps ([AppDefinition]) und eigene Apps ([CustomApp])
/// zusammen, damit die Oberfläche nicht zwischen beiden unterscheiden muss.
library;

import 'package:flutter/material.dart';

import 'package:bbzcloud_mobil/core/constants/app_catalog.dart';
import 'package:bbzcloud_mobil/data/models/custom_app.dart';

class LauncherApp {
  const LauncherApp._({
    required this.id,
    required this.title,
    required this.url,
    required this.color,
    required this.icon,
    this.iconAsset,
    this.description,
    this.definition,
    this.custom,
  });

  factory LauncherApp.builtIn(AppDefinition d) => LauncherApp._(
    id: d.id,
    title: d.title,
    url: d.url,
    color: d.color,
    icon: d.icon,
    iconAsset: d.iconAsset,
    description: d.description,
    definition: d,
  );

  factory LauncherApp.custom(CustomApp c) => LauncherApp._(
    id: c.id,
    title: c.title,
    url: c.url,
    color: c.color,
    icon: c.icon,
    custom: c,
  );

  final String id;
  final String title;
  final String url;
  final Color color;
  final IconData icon;
  final String? iconAsset;
  final String? description;

  /// Gesetzt bei eingebauten Apps.
  final AppDefinition? definition;

  /// Gesetzt bei eigenen Apps.
  final CustomApp? custom;

  bool get isCustom => custom != null;
  bool get hasAutoLogin => definition?.hasAutoLogin ?? false;

  /// Standard-Sichtbarkeit, solange die Person nichts eingestellt hat.
  bool get visibleByDefault => !(definition?.hiddenByDefault ?? false);

  @override
  bool operator ==(Object other) => other is LauncherApp && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
