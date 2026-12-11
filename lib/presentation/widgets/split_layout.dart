/// BBZ Cloud Mobile - Aufteilung des geteilten Bildschirms
///
/// Reine Geometrie, damit sie sich ohne Widgets testen lässt: wo die beiden
/// Hälften und der Trenner liegen und wo der Trenner beim Loslassen
/// einrastet.
library;

import 'package:flutter/painting.dart';

/// Was nach dem Ziehen des Trenners passiert.
sealed class SplitSnap {
  const SplitSnap();
}

/// Trenner rastet bei [ratio] ein.
class SplitSnapTo extends SplitSnap {
  const SplitSnapTo(this.ratio);
  final double ratio;
}

/// Bis an den Rand gezogen: Teilung beenden. [keepSide] = die zweite Hälfte
/// bleibt (der Trenner wurde zur ersten hin geschoben).
class SplitSnapClose extends SplitSnap {
  const SplitSnapClose({required this.keepSide});
  final bool keepSide;
}

class SplitLayout {
  const SplitLayout({
    required this.first,
    required this.second,
    required this.divider,
    required this.axis,
  });

  /// Breite (bzw. Höhe) des Trenners zwischen den Hälften.
  static const double gap = 12;

  /// Rastpunkte für den Anteil der ersten Hälfte.
  static const List<double> snapPoints = [1 / 3, 1 / 2, 2 / 3];

  /// Unter bzw. über diesem Anteil wird die Teilung beim Loslassen beendet.
  static const double closeThreshold = 0.15;

  final Rect first;
  final Rect second;
  final Rect divider;

  /// [Axis.horizontal] = nebeneinander, [Axis.vertical] = übereinander.
  final Axis axis;

  /// Nebeneinander, solange die Fläche breiter als hoch ist (Querformat),
  /// sonst übereinander: Im Hochformat wären die Hälften zu schmal.
  static Axis axisFor(Size size) =>
      size.width >= size.height ? Axis.horizontal : Axis.vertical;

  factory SplitLayout.of(Size size, double ratio) {
    final axis = axisFor(size);
    final total = axis == Axis.horizontal ? size.width : size.height;
    final usable = (total - gap).clamp(0.0, double.infinity);
    final firstExtent = (usable * ratio).roundToDouble();
    final secondStart = firstExtent + gap;
    if (axis == Axis.horizontal) {
      return SplitLayout(
        axis: axis,
        first: Rect.fromLTWH(0, 0, firstExtent, size.height),
        divider: Rect.fromLTWH(firstExtent, 0, gap, size.height),
        second: Rect.fromLTRB(secondStart, 0, size.width, size.height),
      );
    }
    return SplitLayout(
      axis: axis,
      first: Rect.fromLTWH(0, 0, size.width, firstExtent),
      divider: Rect.fromLTWH(0, firstExtent, size.width, gap),
      second: Rect.fromLTRB(0, secondStart, size.width, size.height),
    );
  }

  /// Wohin der Trenner beim Loslassen an Anteil [ratio] springt.
  static SplitSnap snap(double ratio) {
    if (ratio < closeThreshold) return const SplitSnapClose(keepSide: true);
    if (ratio > 1 - closeThreshold) {
      return const SplitSnapClose(keepSide: false);
    }
    var best = snapPoints.first;
    for (final p in snapPoints) {
      if ((p - ratio).abs() < (best - ratio).abs()) best = p;
    }
    return SplitSnapTo(best);
  }
}
