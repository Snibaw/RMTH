/// Icônes de chapitres dessinées à la plume (U4), dans le style du papy et du logo.
/// Choisies d'après le titre du chapitre ; un livre ouvert sinon.
library;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/models/models.dart';

const _drawings = <String, String>{
  'enfance': '<circle cx="24" cy="27" r="11"/><circle cx="15" cy="15" r="5"/><circle cx="33" cy="15" r="5"/><circle cx="20" cy="25" r="1.3" fill="currentColor"/><circle cx="28" cy="25" r="1.3" fill="currentColor"/><path d="M22.5 29.5h3l-1.5 1.8z" fill="currentColor"/><path d="M24 31.3v1.2M21.8 33.4q2.2 1.4 4.4 0"/>',
  'ecole': '<rect x="9" y="11" width="30" height="22" rx="2.5"/><rect x="12.5" y="14.5" width="23" height="15" rx="1"/> <path d="M16 19.5q3-2 6 0t6 0M16 24.5h9"/><path d="M33 37l6-6M31.5 38.5l1.5-1.5"/>',
  'amour': '<path d="M18 36s-10-6.5-10-13a5.5 5.5 0 0 1 10-3.2A5.5 5.5 0 0 1 28 23c0 6.5-10 13-10 13z"/> <path d="M31 27s-6-4-6-8a3.4 3.4 0 0 1 6-2 3.4 3.4 0 0 1 6 2c0 4-6 8-6 8z" transform="translate(2 -6)"/>',
  'famille': '<path d="M24 40V24M24 30l-6-5M24 27l6-6"/><path d="M14 23a7 7 0 0 1 3-12 8 8 0 0 1 14 0 7 7 0 0 1 3 12 6 6 0 0 1-8 3 6 6 0 0 1-4 0 6 6 0 0 1-8-3z"/> <path d="M15 40h18"/>',
  'travail': '<rect x="8" y="17" width="32" height="20" rx="3"/><path d="M18 17v-3a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v3"/> <path d="M8 25q16 5 32 0"/><rect x="21.5" y="24.5" width="5" height="4" rx="1"/>',
  'voyage': '<path d="M24 8v24"/><path d="M24 10q11 9 1 20z"/><path d="M22 14q-8 7-1 14z"/> <path d="M10 33h28l-4 6H14z"/><path d="M6 42q3-2 6 0t6 0 6 0 6 0 6 0 6 0"/>',
  'maison': '<path d="M9 23L24 11l15 12"/><path d="M13 20v18h22V20"/><rect x="20.5" y="28" width="7" height="10" rx="1"/> <rect x="27" y="22" width="5" height="4"/><path d="M31 15V9h4v9"/><path d="M33 6q2-2 0-4"/>',
  'cuisine': '<path d="M9 22h30v4a10 10 0 0 1-10 10h-10a10 10 0 0 1-10-10z"/><path d="M6 22h36"/> <path d="M20 22v-2a4 4 0 0 1 8 0v2"/><path d="M17 15q-2-3 0-6M24 14q-2-3 0-6M31 15q-2-3 0-6"/><path d="M14 40h20"/>',
  'fete': '<rect x="10" y="21" width="28" height="18" rx="2"/><rect x="8" y="16" width="32" height="6" rx="1.5"/> <path d="M24 16v23"/><path d="M24 16q-9-9-11-3t11 3q9-9 11-3t-11 3"/>',
  'histoire': '<path d="M13 8h22M13 40h22"/><path d="M15 8q0 10 9 16-9 6-9 16M33 8q0 10-9 16 9 6 9 16"/> <path d="M19 36q5-4 10 0"/><path d="M20 15h8"/>',
  'loisirs': '<path d="M19 34V12l18-4v22"/><path d="M19 17l18-4"/><ellipse cx="14.5" cy="34.5" rx="5" ry="4"/><ellipse cx="32.5" cy="30.5" rx="5" ry="4"/>',
  'epreuves': '<rect x="18" y="20" width="12" height="20" rx="1.5"/><path d="M24 20v-3"/><path d="M24 15q-4-4 0-9 4 5 0 9z"/> <path d="M14 40h20"/><path d="M27 26v6"/>',
  'transmission': '<path d="M36 7c-12 2-20 12-22 26"/><path d="M36 7c-2 10-9 18-20 22"/><path d="M14 33l-4 8"/> <path d="M26 22l-6 2M31 15l-6 2"/><path d="M8 41q4-2 8 0"/>',
  'livre': '<path d="M24 13q-7-4-15-2v24q8-2 15 2 7-4 15-2V11q-8-2-15 2z"/><path d="M24 13v24"/> <path d="M13 17q4-1 7 1M13 22q4-1 7 1M28 18q3-2 7-1M28 23q3-2 7-1"/>',
};

/// Mots du titre → dessin (le premier qui correspond l'emporte).
final _rules = <(String, RegExp)>[
  ('transmission', RegExp(r'transmi|conseil|valeur|leçon|lecon|sagesse|message|petits-enfants|héritage', caseSensitive: false)),
  ('enfance', RegExp(r'enfan|naissance|bébé|bebe|jeunesse', caseSensitive: false)),
  ('ecole', RegExp(r'école|ecole|scol|étud|etud|collège|lycée|apprent', caseSensitive: false)),
  ('amour', RegExp(r'amour|couple|mariage|rencontre|cœur|coeur|sentiment', caseSensitive: false)),
  ('cuisine', RegExp(r'recette|cuisine|repas|table|plat|gourmand', caseSensitive: false)),
  ('fete', RegExp(r'fête|fete|noël|noel|anniversaire|tradition|célébr', caseSensitive: false)),
  ('travail', RegExp(r'travail|métier|metier|profession|carrière|carriere|emploi|retraite', caseSensitive: false)),
  ('voyage', RegExp(r'voyage|vacance|départ|aventure|ailleurs', caseSensitive: false)),
  ('maison', RegExp(r'maison|foyer|logement|quartier|village|ville|lieu', caseSensitive: false)),
  ('histoire', RegExp(r'histoire|guerre|armée|armee|époque|epoque|monde|société|societe|actualit|temps', caseSensitive: false)),
  ('loisirs', RegExp(r'loisir|passion|sport|musique|jeu|hobby|culture', caseSensitive: false)),
  ('epreuves', RegExp(r'épreuve|epreuve|difficult|deuil|santé|sante|courage', caseSensitive: false)),
  ('famille', RegExp(r'famille|parent|frère|frere|sœur|soeur|grand|enfants|ancêtre', caseSensitive: false)),
];

/// Nom du dessin pour un titre de chapitre.
String chapterDrawingFor(String title) {
  for (final (name, rule) in _rules) {
    if (rule.hasMatch(title)) return name;
  }
  return 'livre';
}

/// Icône dessinée d'un chapitre, à l'encre de la couleur du chapitre.
class ChapterIcon extends StatelessWidget {
  const ChapterIcon({super.key, required this.category, required this.size, required this.color});

  final Category category;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final body = _drawings[chapterDrawingFor(category.iconTitle)]!;
    // Trait un peu plus épais en petit, pour rester lisible.
    final stroke = size < 24 ? 3.0 : 2.0;
    return ExcludeSemantics(
      child: SvgPicture.string(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none" stroke="currentColor" '
        'stroke-width="$stroke" stroke-linecap="round" stroke-linejoin="round">$body</svg>',
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      ),
    );
  }
}
