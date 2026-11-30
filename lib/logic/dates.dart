import 'package:intl/intl.dart';

/// Date helpers. All cycle maths works on calendar days (no time component),
/// and day differences are computed in UTC so daylight-saving changes never
/// produce off-by-one errors.

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime todayDate() => dateOnly(DateTime.now());

DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

int daysBetween(DateTime from, DateTime to) => DateTime.utc(to.year, to.month, to.day)
    .difference(DateTime.utc(from.year, from.month, from.day))
    .inDays;

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime maxDate(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

String dateKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime? tryParseKey(String key) {
  final parts = key.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  if (m < 1 || m > 12 || d < 1 || d > 31) return null;
  return DateTime(y, m, d);
}

String fmtShort(DateTime d) => DateFormat('MMM d').format(d);

String fmtLong(DateTime d) => DateFormat('EEEE, MMMM d').format(d);

String fmtMonth(DateTime d) => DateFormat('MMMM yyyy').format(d);

String fmtMonthShort(DateTime d) => DateFormat('MMM yyyy').format(d);

String weekdayLetter(DateTime d) => DateFormat('E').format(d).substring(0, 1);

String plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';
