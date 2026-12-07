import 'dart:ui' show PlatformDispatcher;

import 'package:intl/intl.dart';

/// The few texts of the watch app, in German and English.
class WearStrings {
  const WearStrings._(this.languageCode);

  /// Uses the phone app's language when known, else the watch's.
  factory WearStrings.of(String? phoneLanguage) {
    final code =
        phoneLanguage ?? PlatformDispatcher.instance.locale.languageCode;
    return WearStrings._(code == 'de' ? 'de' : 'en');
  }

  final String languageCode;

  bool get _de => languageCode == 'de';

  String get now => _de ? 'JETZT' : 'NOW';
  String get next => _de ? 'ALS NÄCHSTES' : 'UP NEXT';
  String get today => _de ? 'Heute' : 'Today';
  String get tomorrow => _de ? 'Morgen' : 'Tomorrow';
  String get cancelled => _de ? 'Entfall' : 'Cancelled';
  String get exam => _de ? 'Prüfung' : 'Exam';
  String get changed => _de ? 'Geändert' : 'Changed';
  String get noLessons => _de ? 'Keine Stunden' : 'No lessons';
  String get schoolOver => _de ? 'Schluss für heute' : 'Done for today';
  String get absences => _de ? 'Fehlstunden' : 'Absences';
  String get nextExam => _de ? 'Nächste Prüfung' : 'Next exam';
  String get nextDeadline => _de ? 'Nächste Abgabe' : 'Next deadline';
  String get emptyTitle => 'Schulpult';
  String get emptyBody => _de
      ? 'Öffne Schulpult auf deinem Handy. Der Stundenplan kommt dann automatisch auf die Uhr.'
      : 'Open Schulpult on your phone. Your timetable then appears here automatically.';
  String get staleHint => _de
      ? 'Öffne Schulpult am Handy, um zu aktualisieren.'
      : 'Open Schulpult on your phone to refresh.';

  String minutesLeft(int minutes) =>
      _de ? 'noch $minutes min' : '$minutes min left';

  String inMinutes(int minutes) {
    if (minutes < 60) return _de ? 'in $minutes min' : 'in $minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    final text = m == 0 ? '$h h' : '$h h $m min';
    return _de ? 'in $text' : 'in $text';
  }

  String startsAt(String time) => _de ? 'ab $time' : 'from $time';

  String fromPhone(String time) =>
      _de ? 'Vom Handy · $time' : 'From phone · $time';

  String hours(int hours, int limit) => '$hours / $limit h';

  String time(DateTime t) => DateFormat.Hm(languageCode).format(t);

  /// "Heute", "Morgen" or "Mo., 7. Dez." / "Mon, Dec 7".
  String dayLabel(DateTime day, DateTime now) {
    final start = DateTime(now.year, now.month, now.day);
    final diff = DateTime(
      day.year,
      day.month,
      day.day,
    ).difference(start).inDays;
    if (diff == 0) return today;
    if (diff == 1) return tomorrow;
    return DateFormat.MMMEd(languageCode).format(day);
  }

  String shortDate(DateTime day) => DateFormat.MMMEd(languageCode).format(day);
}
