import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';

extension PageDetailsText on PageDetails {
  bool get isSealedInFuture => sealedUntil != null && sealedUntil!.isAfter(DateTime.now());

  /// Résumé court pour le titre du panneau.
  String get summary => [
        if (visibility != PageVisibility.families) visibility == PageVisibility.private ? 'privée' : 'une famille',
        if (memoryYear != null) memoryDateLabel(memoryYear, memoryPrecision, memorySeason),
        if (memoryPlace.trim().isNotEmpty) memoryPlace.trim(),
        if (mentions.isNotEmpty) mentions.length == 1 ? '1 personne' : '${mentions.length} personnes',
        if (isSealedInFuture) 'capsule',
      ].join(' · ');
}

/// Panneau « Détails de la page » : qui la lit, quand et où, de qui elle parle, capsule temporelle.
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
    final library = widget.library;
    final people = library.knownPeople.where((p) => p.id != library.me.id).toList()
      ..sort((a, b) => a.displayName.compareTo(b.displayName));
    final sealed = d.isSealedInFuture;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label('Qui peut lire cette page ?'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final v in PageVisibility.values)
              if (v != PageVisibility.family || library.families.isNotEmpty)
                ChoiceChip(
                  label: Text(v.label),
                  selected: d.visibility == v,
                  onSelected: (_) => _set(d.copyWith(
                    visibility: v,
                    familyId: () => v == PageVisibility.family ? (d.familyId ?? library.families.first.id) : null,
                  )),
                ),
          ],
        ),
        if (d.visibility == PageVisibility.family && library.families.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: DropdownButton<int>(
              value: d.familyId,
              isExpanded: true,
              items: [for (final f in library.families) DropdownMenuItem(value: f.id, child: Text(f.name))],
              onChanged: (id) => _set(d.copyWith(familyId: () => id)),
            ),
          ),
        const SizedBox(height: 14),
        _Label('Quand et où ?'),
        Row(
          children: [
            SizedBox(
              width: 110,
              child: TextField(
                controller: _year,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: const InputDecoration(labelText: 'Année', counterText: '', hintText: '1965'),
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
                decoration: const InputDecoration(labelText: 'Lieu', counterText: '', hintText: 'Quimper, la ferme…'),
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
              'Dans le livre : ${memoryDateLabel(d.memoryYear, d.memoryPrecision, d.memorySeason)}',
              style: BookText.caption(size: 13),
            ),
          ),
        ],
        if (people.isNotEmpty) ...[
          const SizedBox(height: 14),
          _Label('De qui parle cette page ?'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in people)
                FilterChip(
                  label: Text(p.displayName),
                  selected: d.mentions.contains(p.id),
                  onSelected: (on) => _set(d.copyWith(
                    mentions: on ? [...d.mentions, p.id] : d.mentions.where((m) => m != p.id).toList(),
                  )),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        _Label('Capsule temporelle'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: sealed,
          title: Text(sealed ? 'S\'ouvrira le ${formatFrenchDate(d.sealedUntil)}' : 'Sceller cette page jusqu\'à une date',
              style: BookText.body(size: 15)),
          subtitle: Text('Personne d\'autre ne la lira avant.', style: BookText.caption(size: 13)),
          onChanged: (on) async {
            if (!on) {
              _set(d.copyWith(sealedUntil: () => null, recipientId: () => null));
              return;
            }
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              initialDate: DateTime(now.year + 1, now.month, now.day),
              firstDate: now.add(const Duration(days: 1)),
              lastDate: DateTime(now.year + 80),
              helpText: 'Date d\'ouverture',
            );
            if (picked != null) _set(d.copyWith(sealedUntil: () => DateTime(picked.year, picked.month, picked.day, 8)));
          },
        ),
        if (sealed && people.isNotEmpty)
          DropdownButton<String>(
            value: d.recipientId ?? '',
            isExpanded: true,
            items: [
              const DropdownMenuItem(value: '', child: Text('Pour toute la famille')),
              for (final p in people) DropdownMenuItem(value: p.id, child: Text('Seulement pour ${p.displayName}')),
            ],
            onChanged: (id) => _set(d.copyWith(recipientId: () => id == null || id.isEmpty ? null : id)),
          ),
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
