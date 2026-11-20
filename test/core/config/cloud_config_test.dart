import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/core/config/cloud_config.dart';

void main() {
  test('recusar o appId de outra plataforma', () {
    const android = '1:123456789:android:abc123';
    const web = '1:123456789:web:abc123';
    expect(CloudConfig.appIdMatchesPlatform(android, web: false), isTrue);
    expect(CloudConfig.appIdMatchesPlatform(web, web: true), isTrue);
    expect(CloudConfig.appIdMatchesPlatform(android, web: true), isFalse);
    expect(CloudConfig.appIdMatchesPlatform(web, web: false), isFalse);
  });
}
