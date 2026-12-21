import 'package:flutter_test/flutter_test.dart';
import 'package:skill_app/api.dart';

void main() {
  test('formatCount abbreviates large numbers', () {
    expect(formatCount(950), '950');
    expect(formatCount(12500), '12.5K');
    expect(formatCount(4890132), '4.9M');
  });
}
