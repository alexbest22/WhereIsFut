import 'dart:typed_data';

abstract final class AvatarLimits {
  static const edge = 512;
  static const maxBytes = 64 * 1024;
  static void validate(Uint8List bytes) {
    if (bytes.length < 4 ||
        bytes.length > maxBytes ||
        bytes[0] != 0xff ||
        bytes[1] != 0xd8 ||
        bytes[2] != 0xff) {
      throw const FormatException('Use uma foto JPEG de até 64 KB.');
    }
  }
}
