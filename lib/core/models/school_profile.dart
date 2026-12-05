/// One school + login combination. The password is stored separately in
/// secure storage under the profile id.
class SchoolProfile {
  const SchoolProfile({
    required this.id,
    required this.server,
    required this.schoolLoginName,
    required this.username,
    this.schoolDisplayName = '',
    this.schoolAddress = '',
    this.studentDisplayName = '',
    this.className = '',
    this.studentNameOverride = '',
    this.classTeacherAuto = '',
    this.classTeacherOverride = '',
    this.isSelfAuthorized = false,
    this.colorIndex = 0,
    this.isDemo = false,
    this.lastUsedAt,
  });

  final String id;

  /// Host such as `htbla-grieskirchen.webuntis.com`.
  final String server;

  /// WebUntis login name of the school (`school=` parameter).
  final String schoolLoginName;
  final String username;
  final String schoolDisplayName;
  final String schoolAddress;

  /// Full name as reported by WebUntis (if available).
  final String studentDisplayName;
  final String className;

  /// Manually entered full name (wins over [studentDisplayName]).
  final String studentNameOverride;

  /// Class teacher detected from WebUntis.
  final String classTeacherAuto;

  /// Manually entered class teacher (wins over [classTeacherAuto]).
  final String classTeacherOverride;
  final bool isSelfAuthorized;
  final int colorIndex;
  final bool isDemo;
  final DateTime? lastUsedAt;

  String get effectiveStudentName {
    if (studentNameOverride.trim().isNotEmpty) return studentNameOverride.trim();
    if (studentDisplayName.trim().isNotEmpty) return studentDisplayName.trim();
    return username;
  }

  String get effectiveClassTeacher {
    if (classTeacherOverride.trim().isNotEmpty) {
      return classTeacherOverride.trim();
    }
    return classTeacherAuto.trim();
  }

  String get schoolLabel => schoolDisplayName.trim().isNotEmpty
      ? schoolDisplayName.trim()
      : schoolLoginName;

  /// Initials for avatars.
  String get initials {
    final source = effectiveStudentName.trim();
    final parts = source
        .split(RegExp(r'[\s._-]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  factory SchoolProfile.fromJson(Map<String, dynamic> json) {
    String str(String key) => json[key]?.toString() ?? '';
    final rawIndex = json['colorIndex'];
    return SchoolProfile(
      id: str('id'),
      server: str('server'),
      schoolLoginName: str('schoolLoginName'),
      username: str('username'),
      schoolDisplayName: str('schoolDisplayName'),
      schoolAddress: str('schoolAddress'),
      studentDisplayName: str('studentDisplayName'),
      className: str('className'),
      studentNameOverride: str('studentNameOverride'),
      classTeacherAuto: str('classTeacherAuto'),
      classTeacherOverride: str('classTeacherOverride'),
      isSelfAuthorized: json['isSelfAuthorized'] == true,
      colorIndex: rawIndex is num ? rawIndex.toInt() : 0,
      isDemo: json['isDemo'] == true,
      lastUsedAt: DateTime.tryParse(str('lastUsedAt')),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'server': server,
        'schoolLoginName': schoolLoginName,
        'username': username,
        'schoolDisplayName': schoolDisplayName,
        'schoolAddress': schoolAddress,
        'studentDisplayName': studentDisplayName,
        'className': className,
        'studentNameOverride': studentNameOverride,
        'classTeacherAuto': classTeacherAuto,
        'classTeacherOverride': classTeacherOverride,
        'isSelfAuthorized': isSelfAuthorized,
        'colorIndex': colorIndex,
        'isDemo': isDemo,
        'lastUsedAt': lastUsedAt?.toIso8601String(),
      };

  SchoolProfile copyWith({
    String? server,
    String? schoolLoginName,
    String? username,
    String? schoolDisplayName,
    String? schoolAddress,
    String? studentDisplayName,
    String? className,
    String? studentNameOverride,
    String? classTeacherAuto,
    String? classTeacherOverride,
    bool? isSelfAuthorized,
    int? colorIndex,
    DateTime? lastUsedAt,
  }) {
    return SchoolProfile(
      id: id,
      server: server ?? this.server,
      schoolLoginName: schoolLoginName ?? this.schoolLoginName,
      username: username ?? this.username,
      schoolDisplayName: schoolDisplayName ?? this.schoolDisplayName,
      schoolAddress: schoolAddress ?? this.schoolAddress,
      studentDisplayName: studentDisplayName ?? this.studentDisplayName,
      className: className ?? this.className,
      studentNameOverride: studentNameOverride ?? this.studentNameOverride,
      classTeacherAuto: classTeacherAuto ?? this.classTeacherAuto,
      classTeacherOverride: classTeacherOverride ?? this.classTeacherOverride,
      isSelfAuthorized: isSelfAuthorized ?? this.isSelfAuthorized,
      colorIndex: colorIndex ?? this.colorIndex,
      isDemo: isDemo,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    );
  }
}

/// A school found via the public WebUntis school search.
class SchoolSearchResult {
  const SchoolSearchResult({
    required this.displayName,
    required this.loginName,
    required this.server,
    this.address = '',
    this.schoolId = 0,
  });

  final String displayName;
  final String loginName;
  final String server;
  final String address;
  final int schoolId;

  factory SchoolSearchResult.fromJson(Map<String, dynamic> json) {
    var server = json['server']?.toString() ?? '';
    if (server.isEmpty) {
      final url = Uri.tryParse(json['serverUrl']?.toString() ?? '');
      server = url?.host ?? '';
    }
    final rawId = json['schoolId'];
    return SchoolSearchResult(
      displayName: json['displayName']?.toString() ?? '',
      loginName: json['loginName']?.toString() ?? '',
      server: server,
      address: json['address']?.toString() ?? '',
      schoolId: rawId is num ? rawId.toInt() : int.tryParse('$rawId') ?? 0,
    );
  }
}
