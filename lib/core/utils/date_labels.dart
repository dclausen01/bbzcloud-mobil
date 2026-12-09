/// BBZ Cloud Mobile - Kurze deutsche Datumsangaben
///
/// Bewusst ohne intl-Gebietsschema: funktioniert überall gleich, auch in
/// Tests ohne geladene Lokalisierung.
library;

const _weekdays = ['Mo.', 'Di.', 'Mi.', 'Do.', 'Fr.', 'Sa.', 'So.'];

String _two(int n) => n.toString().padLeft(2, '0');

/// Tage zwischen zwei Kalendertagen, unabhängig von Sommerzeit.
int calendarDaysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

bool isSameDay(DateTime? a, DateTime? b) =>
    a != null &&
    b != null &&
    a.year == b.year &&
    a.month == b.month &&
    a.day == b.day;

/// „Heute“, „Morgen“, „Gestern“ oder „Mi., 10.12.“ (mit Jahr, wenn es
/// nicht das laufende ist).
String formatDayLabel(DateTime day, DateTime now) {
  switch (calendarDaysBetween(now, day)) {
    case 0:
      return 'Heute';
    case 1:
      return 'Morgen';
    case -1:
      return 'Gestern';
  }
  final base = '${_weekdays[day.weekday - 1]}, ${day.day}.${day.month}.';
  return day.year == now.year ? base : '$base${day.year}';
}

/// „07:30“
String formatTime(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// „Morgen, 07:30“
String formatDayTimeLabel(DateTime at, DateTime now) =>
    '${formatDayLabel(at, now)}, ${formatTime(at)}';
