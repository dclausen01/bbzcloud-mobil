import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/core/utils/date_labels.dart';

void main() {
  final now = DateTime(2026, 12, 9, 10, 30); // Mittwoch

  test('relative Tage', () {
    expect(formatDayLabel(DateTime(2026, 12, 9), now), 'Heute');
    expect(formatDayLabel(DateTime(2026, 12, 10, 23), now), 'Morgen');
    expect(formatDayLabel(DateTime(2026, 12, 8), now), 'Gestern');
  });

  test('sonst Wochentag und Datum, Jahr nur wenn anders', () {
    expect(formatDayLabel(DateTime(2026, 12, 14), now), 'Mo., 14.12.');
    expect(formatDayLabel(DateTime(2027, 1, 4), now), 'Mo., 4.1.2027');
  });

  test('Uhrzeit zweistellig', () {
    expect(formatDayTimeLabel(DateTime(2026, 12, 10, 7, 5), now),
        'Morgen, 07:05');
  });

  test('Tageszählung über die Zeitumstellung', () {
    expect(
      calendarDaysBetween(DateTime(2026, 3, 28, 23), DateTime(2026, 3, 30, 1)),
      2,
    );
  });
}
