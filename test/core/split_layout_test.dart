import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/presentation/widgets/split_layout.dart';

void main() {
  test('Querformat: nebeneinander, Trenner dazwischen', () {
    final l = SplitLayout.of(const Size(1012, 700), 0.5);
    expect(l.axis, Axis.horizontal);
    expect(l.first, const Rect.fromLTWH(0, 0, 500, 700));
    expect(l.divider, const Rect.fromLTWH(500, 0, SplitLayout.gap, 700));
    expect(l.second, const Rect.fromLTRB(512, 0, 1012, 700));
  });

  test('Hochformat: übereinander', () {
    final l = SplitLayout.of(const Size(740, 1012), 1 / 3);
    expect(l.axis, Axis.vertical);
    expect(l.first.height, 333);
    expect(l.second.top, 345);
    expect(l.second.bottom, 1012);
    expect(l.first.width, 740);
  });

  test('Trenner rastet ein oder beendet die Teilung', () {
    double? to(double r) => switch (SplitLayout.snap(r)) {
      SplitSnapTo(:final ratio) => ratio,
      SplitSnapClose() => null,
    };
    expect(to(0.45), 0.5);
    expect(to(0.30), closeTo(1 / 3, 1e-9));
    expect(to(0.75), closeTo(2 / 3, 1e-9));

    final left = SplitLayout.snap(0.05);
    expect(left, isA<SplitSnapClose>());
    expect((left as SplitSnapClose).keepSide, isTrue);
    final right = SplitLayout.snap(0.95) as SplitSnapClose;
    expect(right.keepSide, isFalse);
  });
}
