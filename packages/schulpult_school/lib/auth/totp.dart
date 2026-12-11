import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Time-based one-time passwords (RFC 6238, HMAC-SHA1) as WebUntis uses
/// them for the app login with a shared secret.
abstract final class Totp {
  static const _alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

  /// Decodes RFC 4648 Base32 (case-insensitive; spaces, dashes and padding
  /// are ignored). Throws [FormatException] on other characters.
  static Uint8List base32Decode(String input) {
    final clean = input.toUpperCase().replaceAll(RegExp(r'[\s=-]'), '');
    final out = <int>[];
    var buffer = 0;
    var bits = 0;
    for (final char in clean.split('')) {
      final value = _alphabet.indexOf(char);
      if (value < 0) throw FormatException('Invalid Base32 character', input);
      buffer = (buffer << 5) | value;
      bits += 5;
      if (bits >= 8) {
        bits -= 8;
        out.add((buffer >> bits) & 0xff);
      }
    }
    return Uint8List.fromList(out);
  }

  static bool isValidSecret(String secret) {
    try {
      return base32Decode(secret).length >= 10;
    } on FormatException {
      return false;
    }
  }

  /// The code for [time] from the raw key bytes.
  static String codeFromKey(List<int> key, DateTime time, {int digits = 6, int period = 30}) {
    final counter = time.millisecondsSinceEpoch ~/ 1000 ~/ period;
    final message = ByteData(8)..setInt64(0, counter);
    final hash = Hmac(sha1, key).convert(message.buffer.asUint8List()).bytes;
    final offset = hash.last & 0x0f;
    final binary = ((hash[offset] & 0x7f) << 24) |
        ((hash[offset + 1] & 0xff) << 16) |
        ((hash[offset + 2] & 0xff) << 8) |
        (hash[offset + 3] & 0xff);
    var mod = 1;
    for (var i = 0; i < digits; i++) {
      mod *= 10;
    }
    return (binary % mod).toString().padLeft(digits, '0');
  }

  /// The code for [time] from a Base32 [secret].
  static String code(String secret, DateTime time, {int digits = 6, int period = 30}) =>
      codeFromKey(base32Decode(secret), time, digits: digits, period: period);
}
