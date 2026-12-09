/// BBZ Cloud Mobile - App-Symbol
///
/// Linien-Icon der Desktop-App (SVG) in der App-Farbe auf einer hellen
/// Fläche derselben Farbe. Ohne SVG wird das Material-Icon gezeigt.
library;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:bbzcloud_mobil/data/models/launcher_app.dart';

class AppIcon extends StatelessWidget {
  const AppIcon({
    super.key,
    required this.color,
    required this.icon,
    this.iconAsset,
    this.size = 48,
    this.dimmed = false,
  });

  AppIcon.of(LauncherApp app, {Key? key, double size = 48, bool dimmed = false})
    : this(
        key: key,
        color: app.color,
        icon: app.icon,
        iconAsset: app.iconAsset,
        size: size,
        dimmed: dimmed,
      );

  final Color color;
  final IconData icon;
  final String? iconAsset;
  final double size;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    // Im Dunkelmodus die Farbe aufhellen, damit dunkle Markenfarben
    // (z. B. BBB-Blau) lesbar bleiben.
    final fg = dimmed
        ? scheme.outline
        : (dark ? Color.lerp(color, Colors.white, 0.35)! : color);
    final bg = Color.alphaBlend(
      fg.withValues(alpha: dark ? 0.22 : 0.13),
      scheme.surface,
    );
    final glyph = size * 0.6;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      alignment: Alignment.center,
      child: iconAsset != null
          ? SvgPicture.asset(
              iconAsset!,
              width: glyph,
              height: glyph,
              theme: SvgTheme(currentColor: fg),
            )
          : Icon(icon, size: glyph * 0.9, color: fg),
    );
  }
}
