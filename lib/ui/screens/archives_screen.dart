import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../widgets/book_page.dart';
import '../widgets/memory_card.dart';
import '../widgets/ornaments.dart';

enum _View { cards, timeline, bookmarks, cloud }

enum _Whose { all, mine, theirs }

/// Archives : le fichier de la bibliothèque. On cherche, on filtre, on retrouve ses signets.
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
  _View _view = _View.cards;
  _Whose _whose = _Whose.all;
  int? _chapter;
  int? _author;
  int? _family;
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
    if (_whose == _Whose.theirs) list = list.where((a) => a.userId != library.me.id);
    if (_chapter != null) list = list.where((a) => library.question(a.questionId)?.categoryId == _chapter);
    if (_author != null) list = list.where((a) => a.userId == _author);
    if (_family != null) {
      final ids = library.memberIdsOf(_family!);
      list = list.where((a) => ids.contains(a.userId));
    }
    return list.toList();
  }

  bool get _hasFilters => _whose != _Whose.all || _chapter != null || _author != null || _family != null;

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(localStoreProvider);
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      builder: (library) {
        final results = _filtered(library);
        final searching = _query.trim().isNotEmpty || _hasFilters;

        final header = <Widget>[
          const SectionLabel('Archives', color: BookColors.sage),
          const SizedBox(height: 6),
          Text('L\'index des souvenirs', style: BookText.display(size: 33)),
          const SizedBox(height: 6),
          Text('Retrouve une histoire par un mot, un lieu ou un prénom.', style: BookText.caption(size: 15)),
          const SizedBox(height: 16),
          _DrawerTabs(
            value: _view,
            bookmarks: store.bookmarks.length,
            onChanged: (v) {
              BookFeedback.tap();
              setState(() => _view = v);
            },
          ),
          const SizedBox(height: 16),
        ];

        final List<Widget> body = switch (_view) {
          _View.cards => _indexView(library, store, results, searching),
          _View.timeline => _timelineView(library, results),
          _View.bookmarks => _bookmarksView(library, store),
          _View.cloud => _cloudView(library),
        };

        return BookPage(onRefresh: () => refreshBook(ref), children: [...header, ...body]);
      },
    );
  }

  List<Widget> _indexView(Library library, LocalStore store, List<Answer> results, bool searching) {
    final recent = store.recentSearches;
    final authors = {for (final a in library.answers) a.userId}.map(library.person).toList()
      ..sort((a, b) => a.displayName.compareTo(b.displayName));
    final shown = results.take(_limit).toList();
    return [
      TextField(
        controller: _controller,
        onChanged: _search,
        onSubmitted: (v) => store.addRecentSearch(v),
        textInputAction: TextInputAction.search,
        style: BookText.body(size: 17),
        decoration: InputDecoration(
          hintText: 'Chercher dans le livre…',
          prefixIcon: _MagnifierIcon(active: _query.isNotEmpty),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Effacer',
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
            TextButton(onPressed: store.clearRecentSearches, child: const Text('Oublier')),
          ],
        ),
      ],
      const SizedBox(height: 12),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _Chip('Tout', _whose == _Whose.all, () => setState(() => _whose = _Whose.all)),
            _Chip('Mes pages', _whose == _Whose.mine, () => setState(() => _whose = _Whose.mine)),
            _Chip('Les leurs', _whose == _Whose.theirs, () => setState(() => _whose = _Whose.theirs)),
            const SizedBox(width: 8),
            _MenuChip<int>(
              label: _chapter == null ? 'Chapitre' : library.category(_chapter!)?.title ?? 'Chapitre',
              active: _chapter != null,
              items: {for (final c in library.categories) c.id: c.title},
              onSelected: (v) => setState(() => _chapter = v),
            ),
            if (authors.length > 1)
              _MenuChip<int>(
                label: _author == null ? 'Auteur' : library.person(_author!).displayName,
                active: _author != null,
                items: {for (final p in authors) p.id: p.displayName},
                onSelected: (v) => setState(() => _author = v),
              ),
            if (library.families.length > 1)
              _MenuChip<int>(
                label: _family == null ? 'Famille' : library.family(_family!)?.name ?? 'Famille',
                active: _family != null,
                items: {for (final f in library.families) f.id: f.name},
                onSelected: (v) => setState(() => _family = v),
              ),
          ],
        ),
      ),
      OrnamentDivider(
        label: searching ? pluralize(results.length, 'page trouvée', 'pages trouvées') : 'Derniers souvenirs',
        padding: const EdgeInsets.only(top: 22, bottom: 18),
      ),
      if (results.isEmpty)
        IllustratedEmpty(
          icon: Icons.inventory_2_outlined,
          text: searching
              ? 'Le tiroir est vide : aucune fiche ne parle de « ${_query.trim()} ».'
              : 'Aucun souvenir n\'a encore été écrit. La première page t\'attend !',
        ),
      for (final answer in shown) MemoryCard(answer: answer, library: library, highlight: _query),
      if (results.length > shown.length)
        Center(
          child: OutlinedButton.icon(
            onPressed: () => setState(() => _limit += _pageSize),
            icon: const Icon(Icons.expand_more_rounded),
            label: Text('Voir plus (${results.length - shown.length})'),
          ),
        ),
    ];
  }

  List<Widget> _timelineView(Library library, List<Answer> results) {
    final dated = results.where((a) => a.lastUpdated != null).toList()
      ..sort((a, b) => b.lastUpdated!.compareTo(a.lastUpdated!));
    if (dated.isEmpty) {
      return const [IllustratedEmpty(icon: Icons.timeline_rounded, text: 'La frise se remplira avec les pages écrites.')];
    }
    final out = <Widget>[];
    String? month;
    for (final a in dated.take(_limit * 2)) {
      final m = frenchMonthYear(a.lastUpdated!.toLocal());
      if (m != month) {
        month = m;
        out.add(Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 10),
          child: Row(
            children: [
              Container(width: 12, height: 12, decoration: const BoxDecoration(color: BookColors.sage, shape: BoxShape.circle)),
              const SizedBox(width: 10),
              Text(m[0].toUpperCase() + m.substring(1), style: BookText.heading(size: 20)),
            ],
          ),
        ));
      }
      out.add(Container(
        margin: const EdgeInsets.only(left: 5),
        padding: const EdgeInsets.only(left: 18),
        decoration: const BoxDecoration(border: Border(left: BorderSide(color: BookColors.line, width: 2))),
        child: MemoryCard(answer: a, library: library),
      ));
    }
    if (dated.length > _limit * 2) {
      out.add(Center(
        child: OutlinedButton(onPressed: () => setState(() => _limit += _pageSize), child: const Text('Remonter le temps')),
      ));
    }
    return out;
  }

  List<Widget> _bookmarksView(Library library, LocalStore store) {
    final ids = store.bookmarks;
    final answers = [
      for (final id in ids) ...library.answers.where((a) => a.id == id),
    ];
    if (answers.isEmpty) {
      return const [
        IllustratedEmpty(
          icon: Icons.bookmark_border_rounded,
          title: 'Aucun signet',
          text: 'Corne le coin d\'une page (en haut à droite d\'un souvenir) pour la retrouver ici.',
        ),
      ];
    }
    return [for (final a in answers) MemoryCard(answer: a, library: library)];
  }

  List<Widget> _cloudView(Library library) {
    final words = library.wordCloud(familyId: _family);
    if (words.isEmpty) {
      return const [
        IllustratedEmpty(
          icon: Icons.cloud_outlined,
          text: 'Les prénoms et les lieux qui reviennent dans vos pages apparaîtront ici.',
        ),
      ];
    }
    final max = words.first.$2;
    return [
      Text('Les prénoms et les lieux qui reviennent le plus. Touche un mot pour retrouver ses pages.', style: BookText.caption(size: 14.5)),
      const SizedBox(height: 16),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 6,
        children: [
          for (var i = 0; i < words.length; i++)
            InkWell(
              onTap: () {
                _controller.text = words[i].$1;
                setState(() {
                  _view = _View.cards;
                  _query = words[i].$1;
                });
              },
              child: Text(
                words[i].$1,
                style: BookText.hand(
                  size: 18 + 22 * (words[i].$2 / max),
                  color: BookColors.deepen(BookColors.chapter(i), 0.25),
                ),
              ),
            ),
        ],
      ),
    ];
  }
}

/// Onglets du fichier : fiches, frise, signets, nuage de mots.
class _DrawerTabs extends StatelessWidget {
  const _DrawerTabs({required this.value, required this.bookmarks, required this.onChanged});

  final _View value;
  final int bookmarks;
  final ValueChanged<_View> onChanged;

  @override
  Widget build(BuildContext context) {
    final tabs = [
      (_View.cards, Icons.style_outlined, 'Fiches'),
      (_View.timeline, Icons.timeline_rounded, 'Frise'),
      (_View.bookmarks, Icons.bookmark_border_rounded, bookmarks == 0 ? 'Signets' : 'Signets ($bookmarks)'),
      (_View.cloud, Icons.cloud_outlined, 'Nuage'),
    ];
    return Row(
      children: [
        for (final (v, icon, label) in tabs)
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(v),
              child: AnimatedContainer(
                duration: BookMotion.scaled(const Duration(milliseconds: 200)),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: EdgeInsets.only(top: v == value ? 8 : 12, bottom: 8),
                decoration: BoxDecoration(
                  color: v == value ? const Color(0xFFF7EBD3) : BookColors.paperShade,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                  border: Border.all(color: v == value ? BookColors.goldLight : BookColors.line),
                ),
                child: Column(
                  children: [
                    Icon(icon, size: 18, color: v == value ? BookColors.leather : BookColors.inkFaint),
                    const SizedBox(height: 2),
                    FittedBox(
                      child: Text(label, style: BookText.label(size: 11.5, color: v == value ? BookColors.leather : BookColors.inkFaint)),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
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

class _MenuChip<T> extends StatelessWidget {
  const _MenuChip({required this.label, required this.active, required this.items, required this.onSelected});

  final String label;
  final bool active;
  final Map<T, String> items;
  final ValueChanged<T?> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: PopupMenuButton<T?>(
        color: BookColors.paperLight,
        onSelected: onSelected,
        itemBuilder: (context) => [
          PopupMenuItem<T?>(value: null, child: Text('Tous', style: BookText.body(size: 15))),
          for (final e in items.entries) PopupMenuItem<T?>(value: e.key, child: Text(e.value, style: BookText.body(size: 15))),
        ],
        child: Chip(
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label),
              const Icon(Icons.arrow_drop_down_rounded, size: 18),
            ],
          ),
          labelStyle: BookText.label(size: 12, color: active ? Colors.white : BookColors.inkSoft).copyWith(letterSpacing: 0.3),
          backgroundColor: active ? BookColors.sage : BookColors.paperLight,
          side: BorderSide(color: active ? BookColors.sage : BookColors.line),
          shape: const StadiumBorder(),
        ),
      ),
    );
  }
}

