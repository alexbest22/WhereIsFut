import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/core/utils/decimal.dart';

void main() {
  test('usar vírgula como separador decimal', () {
    expect(decimal(60, 1), '60,0');
    expect(decimal(62.25, 1), '62,3');
    expect(decimal(1.5, 1), '1,5');
    expect(decimal(-0.5, 1), '-0,5');
  });
}
