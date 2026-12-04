import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raconte_moi_ton_histoire/core/utils/formatters.dart';

void main() {
  test('chiffres romains', () {
    expect(toRoman(1), 'I');
    expect(toRoman(4), 'IV');
    expect(toRoman(9), 'IX');
    expect(toRoman(14), 'XIV');
    expect(toRoman(0), '');
  });

  test('date en français', () {
    expect(formatFrenchDate(DateTime(2026, 10, 4)), '4 octobre 2026');
    expect(formatFrenchDate(null), '');
  });

  test('couleurs hexadécimales, y compris le format Unity #RRGGBBAA', () {
    expect(parseHexColor('#FF0000'), const Color(0xFFFF0000));
    expect(parseHexColor('00FF0080'), const Color(0x8000FF00));
    expect(parseHexColor('#abc'), const Color(0xFFAABBCC));
    expect(parseHexColor('nope'), isNull);
  });

  test('jours écoulés', () {
    final now = DateTime.utc(2026, 12, 4);
    expect(daysSince(DateTime.utc(2026, 12, 1), now: now), 3);
    expect(daysSince(null), isNull);
  });
}
