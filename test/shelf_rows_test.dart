import 'package:flutter_test/flutter_test.dart';
import 'package:raconte_moi_ton_histoire/core/utils/shelf_rows.dart';

void main() {
  test('les livres passent sur une autre planche quand la première est pleine', () {
    final rows = shelfRows(List.generate(10, (i) => i), (_) => 40, 300);
    expect(rows.map((r) => r.length), [7, 3]);
    expect(rows.expand((r) => r), List.generate(10, (i) => i));
  });

  test('une petite famille tient sur une seule planche', () {
    expect(shelfRows([1, 2, 3], (_) => 100, 300), [
      [1, 2, 3]
    ]);
  });

  test('un livre plus large que la planche a quand même sa place', () {
    expect(shelfRows([1, 2], (_) => 400, 300), [
      [1],
      [2]
    ]);
  });
}
