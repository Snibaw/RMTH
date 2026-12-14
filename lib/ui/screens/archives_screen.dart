import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../widgets/book_page.dart';
import '../widgets/memory_card.dart';
import '../widgets/ornaments.dart';
import '../../core/i18n/i18n.dart';

enum _Whose { all, mine, relatives }

/// Archives : le fichier de la bibliothèque. On cherche et on filtre les souvenirs.
class ArchivesScreen extends ConsumerStatefulWidget {
  const ArchivesScreen({super.key});

  @override
  ConsumerState<ArchivesScreen> createState() => _ArchivesScreenState();
}

class _ArchivesScreenState extends ConsumerState<ArchivesScreen> {
  static const _pageSize = 30;

  final _controller = TextEditingController();
  Timer? _recentTimer;
  String _query = '';
  _Whose _whose = _Whose.all;
  int _limit = _pageSize;

  @override
  void dispose() {
    _recentTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _search(String value) {
    setState(() {
      _query = value;
      _limit = _pageSize;
    });
    _recentTimer?.cancel();
    _recentTimer = Timer(const Duration(seconds: 2), () => ref.read(localStoreProvider).addRecentSearch(value));
  }

  List<Answer> _filtered(Library library) {
    Iterable<Answer> list = library.search(_query, limit: 100000);
    if (_whose == _Whose.mine) list = list.where((a) => a.userId == library.me.id);
    if (_whose == _Whose.relatives) list = list.where((a) => a.userId != library.me.id);
    return list.toList();
  }

  bool get _hasFilters => _whose != _Whose.all;

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(localStoreProvider);
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      builder: (library) {
        final results = _filtered(library);
        final searching = _query.trim().isNotEmpty || _hasFilters;

        final header = <Widget>[
          SectionLabel(tr('Archives'), color: BookColors.sage),
          const SizedBox(height: 6),
          Text(tr('L\'index des souvenirs'), style: BookText.display(size: 33)),
          const SizedBox(height: 6),
          Text(tr('Retrouve une histoire par un mot, un lieu ou un prénom.'), style: BookText.caption(size: 15)),
          const SizedBox(height: 20),
        ];

        final body = _indexView(library, store, results, searching);

        return BookPage(onRefresh: () => refreshBook(ref), children: [...header, ...body]);
      },
    );
  }

  List<Widget> _indexView(Library library, LocalStore store, List<Answer> results, bool searching) {
    final recent = store.recentSearches;
    final shown = results.take(_limit).toList();
    return [
      TextField(
        controller: _controller,
        onChanged: _search,
        onSubmitted: (v) => store.addRecentSearch(v),
        textInputAction: TextInputAction.search,
        style: BookText.body(size: 17),
        decoration: InputDecoration(
          hintText: tr('Chercher dans le livre…'),
          prefixIcon: _MagnifierIcon(active: _query.isNotEmpty),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  tooltip: tr('Effacer'),
                  icon: const Icon(Icons.close_rounded, color: BookColors.inkFaint),
                  onPressed: () {
                    _controller.clear();
                    _search('');
                  },
                ),
        ),
      ),
      if (_query.isEmpty && recent.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Icon(Icons.history_rounded, size: 16, color: BookColors.inkFaint),
            for (final r in recent)
              ActionChip(
                label: Text(r),
                labelStyle: BookText.body(size: 13.5, color: BookColors.inkSoft),
                backgroundColor: BookColors.paperLight,
                side: const BorderSide(color: BookColors.line),
                shape: const StadiumBorder(),
                onPressed: () {
                  _controller.text = r;
                  _search(r);
                },
              ),
            TextButton(onPressed: store.clearRecentSearches, child: Text(tr('Oublier'))),
          ],
        ),
      ],
      const SizedBox(height: 12),
      Wrap(
        runSpacing: 6,
        children: [
          _Chip(tr('Tout'), _whose == _Whose.all, () => setState(() => _whose = _Whose.all)),
          _Chip(tr('Mes pages'), _whose == _Whose.mine, () => setState(() => _whose = _Whose.mine)),
          _Chip(tr('Mes proches'), _whose == _Whose.relatives, () => setState(() => _whose = _Whose.relatives)),
        ],
      ),
      OrnamentDivider(
        label: searching ? pluralize(results.length, tr('page trouvée'), tr('pages trouvées')) : tr('Derniers souvenirs'),
        padding: const EdgeInsets.only(top: 22, bottom: 18),
      ),
      if (results.isEmpty)
        IllustratedEmpty(
          icon: Icons.inventory_2_outlined,
          text: searching
              ? tr('Le tiroir est vide : aucune fiche ne parle de « {0} ».', [_query.trim()])
              : tr('Aucun souvenir n\'a encore été écrit. La première page t\'attend !'),
        ),
      for (final answer in shown) MemoryCard(answer: answer, library: library, highlight: _query),
      if (results.length > shown.length)
        Center(
          child: OutlinedButton.icon(
            onPressed: () => setState(() => _limit += _pageSize),
            icon: const Icon(Icons.expand_more_rounded),
            label: Text(tr('Voir plus ({0})', [results.length - shown.length])),
          ),
        ),
    ];
  }
}

/// La loupe du champ de recherche grossit légèrement quand on cherche.
class _MagnifierIcon extends StatelessWidget {
  const _MagnifierIcon({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: active ? 1.25 : 1,
      duration: BookMotion.scaled(const Duration(milliseconds: 220)),
      child: Icon(Icons.search_rounded, color: active ? BookColors.leather : BookColors.inkFaint),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, this.selected, this.onTap);

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => onTap(),
        labelStyle: BookText.label(size: 12, color: selected ? Colors.white : BookColors.inkSoft).copyWith(letterSpacing: 0.3),
        selectedColor: BookColors.sage,
        backgroundColor: BookColors.paperLight,
        side: BorderSide(color: selected ? BookColors.sage : BookColors.line),
        shape: const StadiumBorder(),
      ),
    );
  }
}
