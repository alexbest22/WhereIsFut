import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/core/config/emulator_config.dart';

void main() {
  test('aceitar somente os endereços locais usados no desenvolvimento', () {
    for (final host in ['10.0.2.2', '127.0.0.1', 'localhost']) {
      expect(EmulatorConfig(host: host).host, host);
    }
    for (final host in [
      '0.0.0.0',
      'firebase.google.com',
      '127.0.0.1.example.com',
    ]) {
      expect(() => EmulatorConfig(host: host), throwsArgumentError);
    }
    expect(EmulatorConfig.projectId, startsWith('demo-'));
  });

  test('usar o host do AVD no Android e o próprio computador na web', () {
    expect(EmulatorConfig.defaultHost(web: false), '10.0.2.2');
    expect(EmulatorConfig.defaultHost(web: true), '127.0.0.1');
  });
}
