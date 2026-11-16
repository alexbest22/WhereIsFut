import 'dart:convert';
import 'dart:math';

String createOperationId() {
  final random = Random.secure();
  return base64UrlEncode(List<int>.generate(24, (_) => random.nextInt(256)));
}
