import '../api/webuntis_client.dart';
import '../models/untis_models.dart';

/// Details about the logged-in student that WebUntis exposes only through
/// undocumented endpoints. Every field is optional.
class ProfileDetails {
  const ProfileDetails({
    this.studentName = '',
    this.className = '',
    this.classTeacher = '',
    this.schoolName = '',
    this.schoolYear,
  });

  final String studentName;
  final String className;
  final String classTeacher;
  final String schoolName;
  final SchoolYear? schoolYear;
}

/// Reads the student's full name, class, class teacher and school year from
/// the various places WebUntis may expose them. Failures are swallowed: each
/// strategy is best effort.
class ProfileEnricher {
  const ProfileEnricher._();

  static Future<ProfileDetails> load(
    WebUntisClient client, {
    required UntisSession session,
    required MasterData masterData,
    required DateTime now,
  }) async {
    var studentName = '';
    var schoolName = '';
    SchoolYear? schoolYear;
    try {
      final appData = await client.getAppData();
      studentName = studentNameFromAppData(appData);
      schoolName = schoolNameFromAppData(appData);
      schoolYear = schoolYearFromAppData(appData);
    } catch (_) {
      // Endpoint missing or forbidden.
    }

    var className = '';
    var classTeacher = '';
    try {
      final elements = await client.getClassPageConfigElements(now);
      final own = _ownElement(elements, session.klasseId);
      if (own != null) {
        className = _string(own['displayname'] ?? own['name']);
        classTeacher = classTeacherFromElement(own);
      }
    } catch (_) {
      // Not offered by this server.
    }

    if (classTeacher.isEmpty || className.isEmpty) {
      try {
        final klassen = await client.getKlassenRaw();
        final own = _ownElement(klassen, session.klasseId);
        if (own != null) {
          if (className.isEmpty) className = _string(own['name']);
          if (classTeacher.isEmpty) {
            classTeacher = _teacherNameById(
              own['teacher1'],
              masterData,
            );
            final second = _teacherNameById(own['teacher2'], masterData);
            if (classTeacher.isNotEmpty && second.isNotEmpty) {
              classTeacher = '$classTeacher, $second';
            } else if (classTeacher.isEmpty) {
              classTeacher = second;
            }
          }
        }
      } catch (_) {
        // Students often lack permission for getKlassen.
      }
    }

    if (className.isEmpty && session.klasseId != 0) {
      for (final klasse in masterData.klassen) {
        if (klasse.id == session.klasseId) {
          className = klasse.displayName;
          break;
        }
      }
    }

    return ProfileDetails(
      studentName: studentName,
      className: className,
      classTeacher: classTeacher,
      schoolName: schoolName,
      schoolYear: schoolYear,
    );
  }

  static String studentNameFromAppData(Map<String, dynamic> data) {
    final user = data['user'];
    if (user is Map) {
      final person = user['person'];
      if (person is Map) {
        final display = _string(person['displayName']);
        if (display.isNotEmpty) return display;
        final first = _string(person['firstName'] ?? person['foreName']);
        final last = _string(person['lastName'] ?? person['longName']);
        final joined = '$first $last'.trim();
        if (joined.isNotEmpty) return joined;
      }
      final name = _string(user['displayName'] ?? user['name']);
      if (name.isNotEmpty && !name.contains('@')) return name;
    }
    return '';
  }

  static String schoolNameFromAppData(Map<String, dynamic> data) {
    final tenant = data['tenant'];
    if (tenant is Map) return _string(tenant['displayName'] ?? tenant['name']);
    return '';
  }

  static SchoolYear? schoolYearFromAppData(Map<String, dynamic> data) {
    final raw = data['currentSchoolYear'];
    if (raw is Map) {
      final year = SchoolYear.fromJson(Map<String, dynamic>.from(raw));
      if (year.startDate > 0 && year.endDate > 0) return year;
    }
    return null;
  }

  /// Parses `classteacher` / `classteacher2` of a page-config element.
  static String classTeacherFromElement(Map<String, dynamic> element) {
    final names = <String>[
      _personName(element['classteacher']),
      _personName(element['classteacher2']),
    ].where((n) => n.isNotEmpty).toList();
    return names.join(', ');
  }

  static String _personName(Object? raw) {
    if (raw is String) return raw.trim();
    if (raw is! Map) return '';
    final display = _string(raw['displayname'] ?? raw['displayName']);
    if (display.isNotEmpty) return display;
    final fore = _string(raw['forename'] ?? raw['foreName']);
    final long = _string(raw['longName'] ?? raw['longname']);
    final joined = '$fore $long'.trim();
    if (joined.isNotEmpty) return joined;
    return _string(raw['name']);
  }

  static Map<String, dynamic>? _ownElement(
    List<Map<String, dynamic>> elements,
    int klasseId,
  ) {
    if (elements.isEmpty) return null;
    for (final element in elements) {
      final id = element['id'];
      if (id is num && id.toInt() == klasseId && klasseId != 0) return element;
    }
    // "My timetable" page configs often only contain the own class.
    return elements.length == 1 ? elements.first : null;
  }

  static String _teacherNameById(Object? rawId, MasterData masterData) {
    if (rawId is! num || rawId.toInt() == 0) return '';
    final id = rawId.toInt();
    for (final teacher in masterData.teachers) {
      if (teacher.id == id) {
        return teacher.longName.isNotEmpty ? teacher.longName : teacher.name;
      }
    }
    return '';
  }

  static String _string(Object? value) => value?.toString().trim() ?? '';
}
