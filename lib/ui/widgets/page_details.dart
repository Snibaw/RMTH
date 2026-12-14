import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../core/i18n/i18n.dart';

extension PageDetailsText on PageDetails {
  bool get isSealedInFuture => sealedUntil != null && sealedUntil!.isAfter(DateTime.now());

  /// Résumé court pour le titre du panneau.
  String get summary => [
        if (visibility != PageVisibility.families) visibility == PageVisibility.private ? tr('seulement moi') : tr('une famille'),
        if (memoryYear != null) memoryDateLabel(memoryYear, memoryPrecision, memorySeason),
        if (memoryPlace.trim().isNotEmpty) memoryPlace.trim(),
      ].join(' · ');
}

/// Panneau « Détails de la page » : qui la lit, quand et où.
class PageDetailsEditor extends StatefulWidget {
  const PageDetailsEditor({super.key, required this.details, required this.library, required this.onChanged});

  final PageDetails details;
  final Library library;
  final ValueChanged<PageDetails> onChanged;

  @override
  State<PageDetailsEditor> createState() => _PageDetailsEditorState();
}

class _PageDetailsEditorState extends State<PageDetailsEditor> {
  late final _year = TextEditingController(text: widget.details.memoryYear?.toString() ?? '');
  late final _place = TextEditingController(text: widget.details.memoryPlace);

  @override
  void dispose() {
    _year.dispose();
    _place.dispose();
    super.dispose();
  }

  PageDetails get d => widget.details;

  void _set(PageDetails next) => widget.onChanged(next);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(tr('Qui peut lire cette page ?')),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            // Toutes les familles, ou seulement moi : pas d'entre-deux.
            for (final v in const [PageVisibility.families, PageVisibility.private])
              ChoiceChip(
                label: Text(v.label),
                selected: d.visibility == v,
                onSelected: (_) => _set(d.copyWith(visibility: v, familyId: () => null)),
              ),
          ],
        ),
        if (d.visibility == PageVisibility.family)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(tr('Pour l\'instant, une seule de tes familles lit cette page. Choisis l\'une des deux options.'),
                style: BookText.caption(size: 13)),
          ),
        const SizedBox(height: 14),
        _Label(tr('Quand et où ?')),
        Row(
          children: [
            SizedBox(
              width: 110,
              child: TextField(
                controller: _year,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: InputDecoration(labelText: tr('Année'), counterText: '', hintText: '1965'),
                onChanged: (v) {
                  final year = int.tryParse(v.trim());
                  _set(d.copyWith(memoryYear: () => year != null && year >= 1850 && year <= 2100 ? year : null));
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _place,
                maxLength: 120,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: tr('Lieu'), counterText: '', hintText: tr('Quimper, la ferme…')),
                onChanged: (v) => _set(d.copyWith(memoryPlace: v)),
              ),
            ),
          ],
        ),
        // Les grands-parents se souviennent rarement de l'année exacte : « vers 1965 »,
        // « les années 60 », et la saison si on s'en souvient.
        if (d.memoryYear != null) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in MemoryPrecision.values)
                ChoiceChip(
                  label: Text(p.label),
                  selected: d.memoryPrecision == p,
                  onSelected: (_) => _set(d.copyWith(memoryPrecision: p)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final season in Season.values)
                ChoiceChip(
                  label: Text(season.label),
                  selected: d.memorySeason == season,
                  onSelected: (on) => _set(d.copyWith(memorySeason: () => on ? season : null)),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              tr('Dans le livre : {0}', [memoryDateLabel(d.memoryYear, d.memoryPrecision, d.memorySeason)]),
              style: BookText.caption(size: 13),
            ),
          ),
        ],
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: BookText.label(size: 11, color: BookColors.inkSoft)),
      );
}
