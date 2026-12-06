import 'package:units/core/auth/totp.dart';

/// Contents of the WebUntis "data access" QR code
/// (`untis://setschool?url=…&school=…&user=…&key=…`).
class UntisQrData {
  const UntisQrData({
    required this.server,
    required this.school,
    required this.username,
    required this.secret,
  });

  /// Host only, e.g. `mese.webuntis.com`.
  final String server;
  final String school;
  final String username;

  /// Base32 TOTP secret.
  final String secret;

  /// Finds and reads a setschool link in [raw] (scanned text or pasted).
  /// Returns null when it is missing or incomplete.
  static UntisQrData? parse(String raw) {
    final match = RegExp(r'untis://setschool\S*', caseSensitive: false).firstMatch(raw.trim());
    if (match == null) return null;
    final Uri uri;
    try {
      uri = Uri.parse(match.group(0)!);
    } on FormatException {
      return null;
    }
    String param(List<String> names) {
      for (final entry in uri.queryParameters.entries) {
        if (names.contains(entry.key.toLowerCase())) return entry.value.trim();
      }
      return '';
    }

    var server = param(['url', 'server']);
    server = server.replaceFirst(RegExp(r'^https?://', caseSensitive: false), '');
    server = server.split('/').first.trim();
    final school = param(['school', 'schoolname']);
    final user = param(['user', 'username']);
    final secret = param(['key', 'secret']).replaceAll(' ', '').toUpperCase();
    if (server.isEmpty || school.isEmpty || user.isEmpty || !Totp.isValidSecret(secret)) {
      return null;
    }
    return UntisQrData(server: server, school: school, username: user, secret: secret);
  }
}
