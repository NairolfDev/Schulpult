import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/grades.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';

/// Offline WebUntis replacement with a realistic HTL week. Used for the
/// "try without login" demo profile, screenshots and widget tests.
class DemoUntisClient extends WebUntisClient {
  DemoUntisClient({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      super(requestTimeout: const Duration(seconds: 1));

  final DateTime Function() _clock;

  @override
  bool get isDemo => true;

  static const _slots = <(int, int)>[
    (800, 850),
    (850, 940),
    (955, 1045),
    (1045, 1135),
    (1145, 1235),
    (1235, 1325),
    (1345, 1435),
    (1435, 1525),
    (1535, 1625),
    (1625, 1715),
  ];

  static const _subjects = <String, (int, String)>{
    'AM': (11, 'Angewandte Mathematik'),
    'D': (12, 'Deutsch'),
    'E': (13, 'Englisch'),
    'POS': (14, 'Programmieren & Software Engineering'),
    'DBI': (15, 'Datenbanken & Informationssysteme'),
    'NVS': (16, 'Netzwerktechnik & Verteilte Systeme'),
    'SYP': (17, 'Systemplanung & Projektentwicklung'),
    'BSPK': (18, 'Bewegung & Sport'),
    'GGP': (19, 'Geografie, Geschichte & Politische Bildung'),
    'RK': (20, 'Religion'),
    'WIR': (21, 'Wirtschaft & Recht'),
    'ITP': (22, 'Informationstechnische Projekte'),
  };

  static const _teachers = <String, (int, String)>{
    'MAY': (31, 'Prof. Mag. Mayer'),
    'HUB': (32, 'Prof. Huber'),
    'SMI': (33, 'Prof. Smith'),
    'GRU': (34, 'Prof. DI Gruber'),
    'WEB': (35, 'Prof. Weber'),
    'BAU': (36, 'Prof. Bauer'),
    'LEI': (37, 'Prof. Leitner'),
    'FUC': (38, 'Prof. Fuchs'),
    'HOF': (39, 'Prof. Hofer'),
    'PIC': (40, 'Prof. Pichler'),
  };

  static const _rooms = <String, (int, String)>{
    '112': (51, 'Klassenraum 112'),
    'EDV1': (52, 'EDV-Saal 1'),
    'EDV2': (53, 'EDV-Saal 2'),
    'NWL': (54, 'Netzwerklabor'),
    'TH1': (55, 'Turnhalle 1'),
    '204': (56, 'Raum 204'),
    '301': (57, 'Raum 301'),
  };

  /// weekday (1..5) -> (first slot index, length, subject, teacher, room)
  static const _week = <int, List<(int, int, String, String, String)>>{
    1: [
      (0, 2, 'AM', 'MAY', '112'),
      (2, 1, 'D', 'HUB', '112'),
      (3, 1, 'E', 'SMI', '112'),
      (4, 2, 'POS', 'GRU', 'EDV1'),
      (6, 2, 'NVS', 'LEI', 'NWL'),
    ],
    2: [
      (0, 2, 'DBI', 'WEB', 'EDV2'),
      (2, 1, 'GGP', 'BAU', '112'),
      (3, 1, 'AM', 'MAY', '112'),
      (4, 2, 'BSPK', 'FUC', 'TH1'),
      (6, 2, 'SYP', 'HOF', 'EDV1'),
    ],
    3: [
      (0, 2, 'POS', 'GRU', 'EDV1'),
      (2, 1, 'E', 'SMI', '112'),
      (3, 1, 'D', 'HUB', '112'),
      (4, 1, 'RK', 'PIC', '204'),
      (5, 1, 'WIR', 'BAU', '112'),
    ],
    4: [
      (0, 2, 'NVS', 'LEI', 'NWL'),
      (2, 1, 'AM', 'MAY', '112'),
      (3, 2, 'DBI', 'WEB', 'EDV2'),
      (6, 3, 'ITP', 'GRU', 'EDV1'),
    ],
    5: [
      (0, 2, 'SYP', 'HOF', 'EDV1'),
      (2, 1, 'D', 'HUB', '112'),
      (3, 1, 'E', 'SMI', '112'),
      (4, 1, 'GGP', 'BAU', '112'),
    ],
  };

  static UntisEntity _subject(String key) => UntisEntity(
    id: _subjects[key]!.$1,
    name: key,
    longName: _subjects[key]!.$2,
    type: 3,
  );

  static UntisEntity _teacher(String key, {String orgName = ''}) => UntisEntity(
    id: _teachers[key]!.$1,
    name: key,
    longName: _teachers[key]!.$2,
    type: 2,
    orgName: orgName,
  );

  static UntisEntity _room(String key, {String orgName = ''}) => UntisEntity(
    id: _rooms[key]!.$1,
    name: key,
    longName: _rooms[key]!.$2,
    type: 4,
    orgName: orgName,
  );

  static const _klasse = UntisEntity(
    id: 7,
    name: '4AHIF',
    longName: '4AHIF',
    type: 1,
  );

  DateTime get _today {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }

  DateTime get _thisMonday {
    final t = _today;
    return t.subtract(Duration(days: t.weekday - 1));
  }

  @override
  Future<UntisSession> loginWithSecret({
    required String server,
    required String school,
    required String username,
    required String secret,
    String? corsProxyUrl,
    DateTime? now,
  }) =>
      login(server: server, school: school, username: username, password: '');

  @override
  Future<UntisSession> login({
    required String server,
    required String school,
    required String username,
    required String password,
    String? corsProxyUrl,
  }) async {
    final demo = UntisSession(
      server: 'demo.webuntis.com',
      school: 'demo',
      username: username.isEmpty ? 'max.mustermann' : username,
      sessionId: 'demo-session',
      personId: 4242,
      personType: 5,
      klasseId: _klasse.id,
    );
    session = demo;
    return demo;
  }

  @override
  Future<void> logout() async {
    session = null;
  }

  @override
  Future<List<UntisLesson>> getTimetable({
    required int elementId,
    required int elementType,
    required DateTime start,
    required DateTime end,
  }) async {
    final lessons = <UntisLesson>[];
    var day = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    while (!day.isAfter(last)) {
      lessons.addAll(_lessonsFor(day));
      day = DateTime(day.year, day.month, day.day + 1);
    }
    return lessons;
  }

  /// Demo holiday: the whole week three weeks from now (with both weekends).
  UntisHoliday get _holiday {
    final monday = _thisMonday;
    final start = monday.add(const Duration(days: 19));
    final end = monday.add(const Duration(days: 30));
    final month = monday.add(const Duration(days: 21)).month;
    final name = switch (month) {
      12 || 1 => 'Weihnachtsferien',
      2 => 'Semesterferien',
      3 || 4 => 'Osterferien',
      5 || 6 => 'Pfingstferien',
      7 || 8 => 'Sommerferien',
      _ => 'Herbstferien',
    };
    return UntisHoliday(
      id: 1,
      name: name,
      startDate: formatUntisDate(start),
      endDate: formatUntisDate(end),
    );
  }

  List<UntisLesson> _lessonsFor(DateTime day) {
    final template = _week[day.weekday];
    if (template == null || _holiday.contains(day)) return const [];
    final date = formatUntisDate(day);
    final weekOffset = AppDemoWeek.offset(day, _thisMonday);
    final lessons = <UntisLesson>[];
    var block = 0;
    for (final (first, length, subject, teacher, room) in template) {
      block++;
      for (var i = 0; i < length; i++) {
        final slot = _slots[first + i];
        final id = date * 100 + first + i;
        var code = '';
        String? substText;
        String? lstype;
        var teacherEntity = _teacher(teacher);
        var roomEntity = _room(room);
        String? info;
        String? lessonText;

        // Deterministic variety so every week looks realistic.
        final variant = (weekOffset * 7 + day.weekday + block) % 11;
        if (day.weekday == 3 && subject == 'D' && weekOffset == 0) {
          code = 'cancelled';
          info = 'Lehrausgang der 4BHIF';
        } else if (day.weekday == 4 && subject == 'AM' && weekOffset >= 0) {
          code = 'irregular';
          teacherEntity = _teacher('BAU', orgName: 'MAY');
          substText = 'Vertretung durch BAU';
        } else if (day.weekday == 1 && subject == 'E') {
          code = 'irregular';
          roomEntity = _room('301', orgName: '112');
          substText = 'Raumänderung: 301 statt 112';
        } else if (day.weekday == 2 && subject == 'AM' && weekOffset == 1) {
          lstype = 'ex';
          lessonText = '2. Schularbeit';
        } else if (variant == 0 && weekOffset < 0) {
          code = 'cancelled';
        }
        if (subject == 'POS' && i == 0) lessonText ??= 'REST-APIs mit Dart';

        lessons.add(
          UntisLesson(
            id: id,
            date: date,
            startTime: slot.$1,
            endTime: slot.$2,
            subjects: [_subject(subject)],
            teachers: [teacherEntity],
            rooms: [roomEntity],
            classes: const [_klasse],
            code: code.isEmpty ? null : code,
            substText: substText,
            lstype: lstype ?? 'ls',
            info: info,
            lessonText: lessonText,
            lessonNumber: _subjects[subject]!.$1 * 10 + day.weekday,
            activityType: 'Unterricht',
          ),
        );
      }
    }
    return lessons;
  }

  @override
  Future<MasterData> getMasterData() async {
    return MasterData(
      teachers: [for (final k in _teachers.keys) _teacher(k)],
      klassen: const [_klasse],
      rooms: [for (final k in _rooms.keys) _room(k)],
      subjects: [for (final k in _subjects.keys) _subject(k)],
      timegrid: [
        for (var i = 0; i < _slots.length; i++)
          TimegridSlot(
            name: '${i + 1}',
            startTime: _slots[i].$1,
            endTime: _slots[i].$2,
          ),
      ],
    );
  }

  @override
  Future<SchoolYear?> getCurrentSchoolyear() async =>
      SchoolYear.fallbackFor(_today);

  @override
  Future<Map<String, dynamic>> getAppData() async => {
    'user': {
      'person': {'displayName': 'Max Mustermann'},
    },
  };

  @override
  Future<List<Map<String, dynamic>>> getKlassenRaw() async => [
    {'id': _klasse.id, 'name': _klasse.name, 'teacher1': 34},
  ];

  @override
  Future<List<Map<String, dynamic>>> getClassPageConfigElements(
    DateTime date,
  ) async => [
    {
      'id': _klasse.id,
      'name': _klasse.name,
      'classteacher': {'id': 34, 'name': 'GRU', 'longName': 'Prof. DI Gruber'},
    },
  ];

  @override
  Future<List<UntisAbsence>> getAbsences(DateTime start, DateTime end) async {
    // Anchored to school days of earlier weeks (never a weekend).
    final monday = _thisMonday;
    DateTime weeksAgo(int weeks, int weekday) =>
        monday.subtract(Duration(days: weeks * 7 - weekday));
    UntisAbsence absence(
      int id,
      DateTime day,
      int from,
      int to,
      String reason,
      bool excused,
    ) {
      return UntisAbsence(
        id: id,
        startDate: formatUntisDate(day),
        endDate: formatUntisDate(day),
        startTime: from,
        endTime: to,
        reason: reason,
        isExcused: excused,
        excuseStatus: excused ? 'entschuldigt' : 'offen',
      );
    }

    final all = [
      // Unexcused: 8 + 6 + 2 + 3 + 2 = 21 lessons.
      absence(1, weeksAgo(10, 1), 800, 1325, 'Krankheit', true),
      absence(2, weeksAgo(7, 3), 800, 1135, 'Arzttermin', true),
      absence(3, weeksAgo(6, 0), 800, 1525, 'Krankheit', false),
      absence(4, weeksAgo(6, 1), 800, 1325, 'Krankheit', false),
      absence(5, weeksAgo(3, 0), 1345, 1525, 'Privater Grund', false),
      absence(6, weeksAgo(1, 3), 800, 1045, 'Verspätung / Bus', false),
      absence(7, weeksAgo(1, 4), 800, 940, 'Krankheit', false),
    ];
    final s = formatUntisDate(start);
    final e = formatUntisDate(end);
    return all.where((a) => a.startDate >= s && a.startDate <= e).toList();
  }

  @override
  Future<void> reportAbsence({
    required DateTime start,
    required DateTime end,
    required String reason,
    String note = '',
    bool wholeDay = true,
  }) async {
    throw const UntisPermissionException('Demo: reporting is disabled');
  }

  @override
  Future<List<UntisExam>> getExams(DateTime start, DateTime end) async {
    final monday = _thisMonday;
    DateTime d(int offset) => monday.add(Duration(days: offset));
    final all = [
      UntisExam(
        id: 9001,
        name: '1. Test',
        examType: 'Test',
        date: formatUntisDate(d(-6)),
        startTime: 955,
        endTime: 1045,
        subject: 'POS',
        grade: '2',
      ),
      UntisExam(
        id: 9002,
        name: '1. Schularbeit',
        examType: 'Schularbeit',
        date: formatUntisDate(d(-12)),
        startTime: 800,
        endTime: 940,
        subject: 'E',
      ),
      UntisExam(
        id: 9003,
        name: '2. Schularbeit',
        examType: 'Schularbeit',
        date: formatUntisDate(d(8)),
        startTime: 1045,
        endTime: 1135,
        subject: 'AM',
        text: 'Kapitel 4–6, Integralrechnung',
      ),
      UntisExam(
        id: 9004,
        name: 'Mündliche Wiederholung',
        examType: 'Mündlich',
        date: formatUntisDate(d(3)),
        startTime: 800,
        endTime: 850,
        subject: 'NVS',
      ),
    ];
    final s = formatUntisDate(start);
    final e = formatUntisDate(end);
    return all.where((x) => x.date >= s && x.date <= e).toList();
  }

  @override
  Future<List<UntisHomework>> getHomeworks(DateTime start, DateTime end) async {
    final monday = _thisMonday;
    return [
      UntisHomework(
        id: 1,
        date: formatUntisDate(monday),
        dueDate: formatUntisDate(monday.add(const Duration(days: 2))),
        subject: 'POS',
        text: 'Async-Client fertigstellen und Tests schreiben',
        teacher: 'HUB',
        remark: 'Abgabe als Git-Link im Moodle-Kurs',
      ),
      UntisHomework(
        id: 2,
        date: formatUntisDate(monday),
        dueDate: formatUntisDate(monday.add(const Duration(days: 3))),
        subject: 'DBI',
        text: 'ER-Diagramm für das Projekt abgeben',
        teacher: 'GRU',
        attachments: const [UntisAttachment(id: 2, name: 'ER_Vorlage.pdf')],
      ),
      UntisHomework(
        id: 3,
        date: formatUntisDate(monday.subtract(const Duration(days: 5))),
        dueDate: formatUntisDate(monday.subtract(const Duration(days: 1))),
        subject: 'E',
        text: 'Essay "Technology and society" (250 words)',
        completed: true,
      ),
    ];
  }

  @override
  Future<List<UntisHoliday>> getHolidays() async => [_holiday];

  @override
  Future<List<UntisNewsItem>> getNews(DateTime day) async {
    if (day.weekday > 5 || _holiday.contains(day)) return const [];
    return const [
      UntisNewsItem(
        subject: 'Heute an der Schule',
        text: '<p>Die Bibliothek ist ab 13:00 Uhr geschlossen.</p>'
            '<p>Anmeldung zum Robotik-Wettbewerb bis Freitag im Sekretariat.</p>',
      ),
    ];
  }

  @override
  Future<LessonExtraInfo> getLessonExtraInfo(UntisLesson lesson) async {
    return switch (lesson.subjectKey) {
      'POS' => const LessonExtraInfo(
          topic: 'REST-APIs mit Dart: http-Paket, JSON-Serialisierung, Fehlerbehandlung',
          homework: ['Async-Client fertigstellen und Tests schreiben'],
        ),
      'AM' => const LessonExtraInfo(topic: 'Integralrechnung: Partielle Integration'),
      'E' => const LessonExtraInfo(topic: 'Unit 7 – Technology and society'),
      'DBI' => const LessonExtraInfo(
          topic: 'Normalformen (1NF–3NF)',
          attachments: [UntisAttachment(id: 2, name: 'ER_Vorlage.pdf')],
        ),
      _ => const LessonExtraInfo(),
    };
  }

  @override
  Future<List<UntisClassRegEvent>> getClassRegEvents(
    DateTime start,
    DateTime end,
  ) async {
    return [
      UntisClassRegEvent(
        id: 1,
        date: formatUntisDate(_thisMonday),
        subject: 'POS',
        category: 'Mitarbeit',
        text: 'Sehr gute Präsentation',
      ),
    ];
  }

  @override
  Future<List<UntisMessage>> getMessages() async {
    final t = _today;
    return [
      UntisMessage(
        id: 1,
        subject: 'Exkursion nächste Woche',
        sender: 'Direktion',
        sentDateTime: DateTime(t.year, t.month, t.day, 8, 15),
        body: 'Treffpunkt um 07:45 Uhr vor dem Haupteingang.',
        hasAttachments: true,
      ),
      UntisMessage(
        id: 2,
        subject: 'Elternsprechtag',
        sender: 'Administration',
        sentDateTime: t.subtract(const Duration(days: 4)),
        body: 'Der Elternsprechtag findet am Freitag ab 14:00 Uhr statt.',
        isRead: true,
      ),
    ];
  }

  @override
  Future<UntisMessage> getMessageDetail(UntisMessage message) async {
    final body = switch (message.id) {
      1 => '<p>Liebe Schülerinnen und Schüler,</p><p>die Exkursion ins '
          'Technische Museum findet nächsten Mittwoch statt. Treffpunkt ist um '
          '07:45 Uhr vor dem Haupteingang, Rückkehr gegen 15:00 Uhr.</p>'
          '<p>Infos und Anmeldung: <a href="https://www.technischesmuseum.at">'
          'technischesmuseum.at</a></p>',
      _ => message.body,
    };
    return message.copyWith(
      body: body,
      isRead: true,
      fullLoaded: true,
      attachments: message.id == 1
          ? const [UntisAttachment(id: 1, name: 'Einverstaendnis_Exkursion.pdf')]
          : const [],
    );
  }

  @override
  Future<List<UntisGrade>> getGrades(DateTime start, DateTime end) async =>
      const [];

  @override
  Future<Map<String, String>> probeEndpoints() async => {
    'timetable': 'ok',
    'schoolyear': 'ok',
    'appData': 'ok',
    'absences': 'ok',
    'exams': 'ok',
    'homeworks': 'ok',
    'classreg': 'ok',
    'messages': 'ok',
    'grades': 'ok',
    'classTeacher': 'ok',
    'holidays': 'ok',
    'news': 'ok',
  };
}

/// Sample grade book for the demo profile, so the calculator and the
/// self-assessment statistics have something to show.
abstract final class DemoGradeBook {
  static GradeBook sample(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    DateTime ago(int days) => today.subtract(Duration(days: days));
    var id = 0;
    GradeEntry entry(
      String subject,
      String longName,
      GradeCategory category,
      String title,
      int daysAgo, {
      double? estimate,
      double? estimatePercent,
      double? actual,
      double? actualPercent,
      GradeEntryStatus status = GradeEntryStatus.done,
    }) => GradeEntry(
      id: 'demo-${++id}',
      subject: subject,
      subjectLongName: longName,
      category: category,
      title: title,
      date: ago(daysAgo),
      estimateGrade: estimate,
      estimatePercent: estimatePercent,
      actualGrade: actual,
      actualPercent: actualPercent,
      status: status,
    );

    const am = 'Angewandte Mathematik';
    const pos = 'Programmieren & Software Engineering';
    const d = 'Deutsch';
    const dbi = 'Datenbanken & Informationssysteme';
    const nvs = 'Netzwerktechnik & Verteilte Systeme';
    return GradeBook(
      entries: [
        entry(
          'AM',
          am,
          GradeCategory.schoolwork,
          '1. Schularbeit',
          63,
          estimate: 3,
          actualPercent: 71,
        ),
        entry(
          'AM',
          am,
          GradeCategory.test,
          'Test Vektoren',
          41,
          estimate: 2,
          actual: 2,
        ),
        entry(
          'AM',
          am,
          GradeCategory.participation,
          'Mitarbeit Okt.',
          33,
          actual: 2,
        ),
        entry(
          'POS',
          pos,
          GradeCategory.test,
          'Test Streams',
          50,
          estimatePercent: 70,
          actualPercent: 88,
        ),
        entry(
          'POS',
          pos,
          GradeCategory.project,
          'Projekt Chat-App',
          26,
          estimate: 2,
          actual: 1,
        ),
        entry(
          'POS',
          pos,
          GradeCategory.oral,
          'Stundenwiederholung',
          12,
          actual: 2,
        ),
        entry(
          'D',
          d,
          GradeCategory.schoolwork,
          '1. Schularbeit',
          56,
          estimate: 2,
          actual: 3,
        ),
        entry('D', d, GradeCategory.homework, 'Erörterung', 30, actual: 2),
        entry(
          'DBI',
          dbi,
          GradeCategory.test,
          'Test SQL-Joins',
          37,
          estimate: 3,
          actualPercent: 79,
        ),
        entry(
          'DBI',
          dbi,
          GradeCategory.participation,
          'Mitarbeit',
          19,
          actual: 1,
        ),
        entry(
          'NVS',
          nvs,
          GradeCategory.test,
          'Test Subnetting',
          23,
          estimate: 4,
          actual: 3,
        ),
        entry(
          'NVS',
          nvs,
          GradeCategory.test,
          'Test Routing',
          8,
          estimate: 3,
          status: GradeEntryStatus.awaitingResult,
        ),
      ],
      targetGrades: const {'AM': 2, 'NVS': 2},
    );
  }
}

/// Week distance helper for deterministic demo variations.
class AppDemoWeek {
  const AppDemoWeek._();

  static int offset(DateTime day, DateTime thisMonday) {
    final monday = DateTime(
      day.year,
      day.month,
      day.day,
    ).subtract(Duration(days: day.weekday - 1));
    return (monday.difference(thisMonday).inHours / (24 * 7)).round();
  }
}
