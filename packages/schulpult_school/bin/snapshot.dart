import 'dart:convert';
import 'dart:io';
import 'package:schulpult_school/api/webuntis_client.dart';
import 'package:schulpult_school/api/eduvidual_client.dart';

Future<void> main() async {
  final input = jsonDecode(await stdin.transform(utf8.decoder).join()) as Map;
  final today = DateTime.parse(input['today'] as String);
  final until = today.add(const Duration(days: 31));
  final result = <String, Object>{};
  final errors = <String>[];
  final untis = input['webuntis'] as Map?;
  final edu = input['eduvidual'] as Map?;
  if (untis != null && untis['username'] != '') {
    final client = WebUntisClient();
    try {
      final server = untis['server'] as String;
      final school = untis['school'] as String;
      final user = untis['username'] as String;
      final secret = untis['secret'] as String? ?? '';
      final session = secret.isNotEmpty
          ? await client.loginWithSecret(server: server, school: school, username: user, secret: secret)
          : await client.login(server: server, school: school, username: user, password: untis['password'] as String);
      final exams = await client.getExams(today, until);
      final tasks = <Map<String, dynamic>>[];
      final changes = <Map<String, dynamic>>[];
      // WebUntis timetable requests are bounded to one school week.
      for (var start = today; !start.isAfter(until); start = start.add(const Duration(days: 7))) {
        final end = start.add(const Duration(days: 6));
        final stop = end.isAfter(until) ? until : end;
        tasks.addAll((await client.getHomeworks(start, stop)).map((item) => item.toJson()));
        final lessons = await client.getTimetable(elementId: session.personId,
            elementType: session.personType == 0 ? 5 : session.personType, start: start, end: stop);
        changes.addAll(lessons.where((item) =>
            item.isCancelled || item.isIrregular || item.isRoomChanged || item.isTeacherSubstituted)
            .map((item) => {...item.toJson(), 'cancelled': item.isCancelled,
              'irregular': item.isIrregular, 'roomChanged': item.isRoomChanged,
              'teacherChanged': item.isTeacherSubstituted}));
      }
      result['webuntis'] = {'exams': exams.map((item) => item.toJson()).toList(), 'tasks': tasks, 'changes': changes};
    } catch (error) {
      errors.add('WebUntis: ${error.runtimeType}');
    } finally {
      client.close();
    }
  }
  if (edu != null && edu['username'] != '') {
    final client = EduvidualClient();
    try {
      await client.login(username: edu['username'] as String, password: edu['password'] as String);
      final assignments = await client.assignments(await client.courses());
      final items = <Map<String, dynamic>>[];
      for (final item in assignments) {
        if (item.due != null && (item.due!.isBefore(today) || item.due!.isAfter(until.add(const Duration(days: 1))))) {
          continue;
        }
        final instance = item.assignId;
        final status = instance == null ? null : await client.submissionStatus(instance);
        items.add({...item.withSubmission(status).toJson(), 'key': item.withSubmission(status).key,
          'completed': status?.isSubmitted ?? false, 'due': item.due?.toUtc().toIso8601String()});
      }
      result['eduvidual'] = items;
    } catch (error) {
      errors.add('Eduvidual: ${error.runtimeType}');
    } finally {
      client.close();
    }
  }
  stdout.write(jsonEncode({...result, 'errors': errors}));
}
