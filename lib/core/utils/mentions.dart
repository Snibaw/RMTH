import 'package:flutter/services.dart' show TextEditingValue;

import '../../data/models/models.dart';

/// Citer un proche dans une page : on tape « @ » puis les premières lettres de son prénom,
/// et une liste propose les proches qui correspondent.

/// Le « @… » en cours de frappe juste avant le curseur : position du « @ » et lettres tapées.
({int start, String query})? mentionQueryAt(TextEditingValue value) {
  final cursor = value.selection.baseOffset;
  final text = value.text;
  if (!value.selection.isCollapsed || cursor < 1 || cursor > text.length) return null;
  final at = text.lastIndexOf('@', cursor - 1);
  if (at < 0) return null;
  // Le « @ » commence un mot (début de texte, après un espace ou une ponctuation ouvrante).
  if (at > 0 && !RegExp(r'[\s(«"“\x27’]').hasMatch(text[at - 1])) return null;
  final query = text.substring(at + 1, cursor);
  // Jusqu'à deux mots (« @Marie Du ») et pas de retour à la ligne.
  if (query.length > 30 || query.contains('\n') || query.split(' ').length > 2) return null;
  return (start: at, query: query);
}

/// Les proches qui correspondent aux lettres tapées après « @ » (accents et majuscules ignorés).
List<Person> mentionCandidates(List<Person> people, ({int start, String query})? query, {int max = 4}) {
  if (query == null) return const [];
  final typed = foldForSearch(query.query);
  final matches = people.where((p) {
    final name = foldForSearch(p.displayName);
    return typed.isEmpty || name.startsWith(typed) || name.contains(' $typed');
  }).toList();
  return matches.take(max).toList();
}

/// Les proches cités dans [text] avec « @Prénom » (le nom affiché complet).
List<UserId> mentionsIn(String text, List<Person> people) {
  final folded = foldForSearch(text);
  return [
    for (final p in people)
      if (p.displayName.trim().isNotEmpty && folded.contains('@${foldForSearch(p.displayName)}')) p.id,
  ];
}

/// Minuscules sans accents, pour comparer des prénoms.
String foldForSearch(String input) {
  const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyy';
  final buffer = StringBuffer();
  for (final ch in input.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    if (i < 0) {
      buffer.write(ch);
    } else if (ch == 'œ') {
      buffer.write('oe');
    } else if (ch == 'æ') {
      buffer.write('ae');
    } else {
      buffer.write(to[i]);
    }
  }
  return buffer.toString();
}
