/// Range des livres sur autant de planches que nécessaire, dans l'ordre : chaque planche
/// est remplie avant de passer à la suivante. [widthOf] compte l'espace après le livre.
List<List<T>> shelfRows<T>(Iterable<T> books, double Function(T book) widthOf, double available) {
  final rows = <List<T>>[[]];
  var used = 0.0;
  for (final book in books) {
    final width = widthOf(book);
    if (used + width > available && rows.last.isNotEmpty) {
      rows.add([]);
      used = 0;
    }
    rows.last.add(book);
    used += width;
  }
  return rows;
}
