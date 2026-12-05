import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:units/l10n/app_localizations.dart';

export 'package:units/l10n/app_localizations.dart';

extension L10nX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);

  /// Locale tag for `intl` formatters (`de` / `en`).
  String get localeTag => Localizations.localeOf(this).languageCode;
}

/// Locale-aware date formats used across the app.
class Dates {
  const Dates(this.locale);

  factory Dates.of(BuildContext context) => Dates(context.localeTag);

  final String locale;

  /// `Mo` / `Mon`
  String weekdayShort(DateTime d) =>
      DateFormat.E(locale).format(d).replaceAll('.', '');

  /// `Montag` / `Monday`
  String weekdayLong(DateTime d) => DateFormat.EEEE(locale).format(d);

  /// `14.10.` / `10/14`
  String dayMonth(DateTime d) =>
      locale == 'de' ? DateFormat('d.M.', locale).format(d) : DateFormat.Md(locale).format(d);

  /// `14. Okt.` / `Oct 14`
  String dayMonthShort(DateTime d) => DateFormat.MMMd(locale).format(d);

  /// `Montag, 14. Oktober` / `Monday, October 14`
  String full(DateTime d) => DateFormat.MMMMEEEEd(locale).format(d);

  /// `Mo., 14. Okt.` / `Mon, Oct 14`
  String medium(DateTime d) => DateFormat.MMMEd(locale).format(d);

  /// `14.10.2026` / `10/14/2026`
  String numeric(DateTime d) => DateFormat.yMd(locale).format(d);

  /// `08:00`
  String time(DateTime d) => DateFormat.Hm(locale).format(d);

  /// `14.–18. Okt.` style week label.
  String weekRange(DateTime monday) {
    final friday = monday.add(const Duration(days: 4));
    if (monday.month == friday.month) {
      final month = DateFormat.MMM(locale).format(friday);
      return locale == 'de'
          ? '${monday.day}.–${friday.day}. $month'
          : '$month ${monday.day}–${friday.day}';
    }
    return '${dayMonthShort(monday)} – ${dayMonthShort(friday)}';
  }

  /// Relative sync time: `vor 3 min` / `3 min ago`, else time.
  String relative(DateTime time, DateTime now, AppLocalizations l10n) {
    final diff = now.difference(time);
    if (diff.inMinutes < 1) return l10n.timeJustNow;
    if (diff.inMinutes < 60) return l10n.timeMinutesAgo(diff.inMinutes);
    if (diff.inHours < 24 && now.day == time.day) return this.time(time);
    return '${dayMonthShort(time)}, ${this.time(time)}';
  }
}

/// ISO-8601 calendar week number.
int isoWeekNumber(DateTime date) {
  final day = DateTime.utc(date.year, date.month, date.day);
  final thursday = day.add(Duration(days: 4 - day.weekday));
  final firstJan = DateTime.utc(thursday.year, 1, 1);
  return 1 + thursday.difference(firstJan).inDays ~/ 7;
}
