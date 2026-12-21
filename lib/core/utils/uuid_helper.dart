import 'dart:math';

/// Generates an RFC 4122 version 4 UUID string.
/// Matches the backend's `uuidRegex` so local IDs and PostgreSQL UUIDs stay identical.
String generateUuidV4() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant 10

  String hex(int byte) => byte.toRadixString(16).padLeft(2, '0');
  final buffer = StringBuffer();
  for (var i = 0; i < 16; i++) {
    if (i == 4 || i == 6 || i == 8 || i == 10) buffer.write('-');
    buffer.write(hex(bytes[i]));
  }
  return buffer.toString();
}
