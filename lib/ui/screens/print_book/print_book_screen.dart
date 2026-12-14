import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/services/book_pdf.dart';
import '../../../core/theme/book_theme.dart';
import '../../../core/utils/app_log.dart';
import '../../../core/utils/formatters.dart' show formatFrenchMonthYear;
import '../../../data/library.dart';
import '../../../data/models/book_layout.dart';
import '../../../data/models/models.dart';
import '../../../state/providers.dart';
import '../../widgets/book_dialogs.dart' show showBookToast;
import '../../widgets/book_page.dart' show AsyncBook;
import 'book_plan.dart';
import 'book_sheets.dart';
import 'cover_editor.dart';
import '../../../core/i18n/i18n.dart';

/// Petit badge doré : la fonction sera payante plus tard (elle est ouverte à tous pour l'instant).
class VipBadge extends StatelessWidget {
  const VipBadge({super.key, this.size = 10});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tr('Fonction VIP'),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: size * 0.7, vertical: size * 0.2),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFE9C77F), Color(0xFFC3936A)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.workspace_premium_rounded, size: size * 1.2, color: const Color(0xFF4A2F1F)),
            SizedBox(width: size * 0.25),
            Text('VIP', style: BookText.label(size: size, color: const Color(0xFF4A2F1F))),
          ],
        ),
      ),
    );
  }
}

/// Livre de famille à imprimer : on fait défiler le livre comme un PDF et on règle chaque élément
/// directement sur sa page (masquer, espace au-dessus, taille des photos). Les réglages sont
/// partagés par toute la famille et ne touchent pas aux souvenirs eux-mêmes.
class PrintBookScreen extends ConsumerStatefulWidget {
  const PrintBookScreen({super.key, required this.familyId});

  final int familyId;

  @override
  ConsumerState<PrintBookScreen> createState() => _PrintBookScreenState();
}

class _PrintBookScreenState extends ConsumerState<PrintBookScreen> {
  BookLayout? _layout;
  Object? _loadError;
  String? _selected;
  Timer? _saveTimer;
  bool _dirty = false;
  double? _pdfProgress;
  final _keys = <String, GlobalKey>{};
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final json = await ref.read(apiProvider).getFamilyBook(widget.familyId);
      if (mounted) setState(() => _layout = BookLayout.fromJson(json));
    } catch (e) {
      AppLog.warn('Livre à imprimer non chargé', e);
      // Sans réglages enregistrés (ou hors ligne) : on part de la mise en page par défaut.
      if (mounted) setState(() => _layout = BookLayout());
      _loadError = e;
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    if (_dirty) _save();
    _scroll.dispose();
    super.dispose();
  }

  void _change(void Function(BookLayout l) edit) {
    final layout = _layout;
    if (layout == null) return;
    setState(() => edit(layout));
    _dirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 900), _save);
  }

  Future<void> _save() async {
    final layout = _layout;
    if (layout == null) return;
    _dirty = false;
    try {
      await ref.read(apiProvider).saveFamilyBook(widget.familyId, layout.toJson());
    } catch (e) {
      AppLog.warn('Livre à imprimer non enregistré', e);
      _dirty = true;
    }
  }

  GlobalKey _keyOf(String id) => _keys[id] ??= GlobalKey();

  void _select(String id) {
    if (id == 'cover') {
      setState(() => _selected = null);
      _editCover();
      return;
    }
    setState(() => _selected = _selected == id ? null : id);
  }

  void _toggleHidden(String key) => _change((l) => l.hidden.contains(key) ? l.hidden.remove(key) : l.hidden.add(key));

  void _gap(int delta) {
    final key = _selected;
    if (key == null) return;
    _change((l) => l.gaps[key] = (l.gapOf(key) + delta).clamp(0, 3));
  }

  void _size(int delta) {
    final key = _selected;
    if (key == null) return;
    _change((l) => l.photoSizes[key] = (l.photoSizeOf(key) + delta).clamp(0, 3));
  }

  Future<void> _editCover() async {
    final layout = _layout;
    final content = _content();
    if (layout == null || content == null) return;
    await showCoverEditor(context, layout: layout, content: content, onChanged: () => _change((_) {}));
  }

  BookContent? _content() {
    final library = ref.read(libraryProvider).valueOrNull;
    final family = library?.family(widget.familyId);
    final layout = _layout;
    if (library == null || family == null || layout == null) return null;
    return BookContent.build(library: library, social: ref.read(socialProvider).valueOrNull, family: family, layout: layout);
  }

  Future<void> _openPlan(BookContent content) async {
    final layout = _layout;
    if (layout == null) return;
    final goTo = await Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (_) => BookPlanScreen(content: content, layout: layout, onChanged: () => _change((_) {})),
    ));
    if (!mounted) return;
    setState(() {});
    if (goTo != null) _scrollTo(goTo);
  }

  void _scrollTo(String id) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[id]?.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 350), alignment: 0.05);
    });
  }

  Future<void> _options() async {
    final layout = _layout;
    if (layout == null) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: BookColors.paperLight,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) {
          Widget row(String title, String subtitle, bool value, void Function(BookLayout, bool) set) => SwitchListTile(
                title: Text(title, style: BookText.body()),
                subtitle: subtitle.isEmpty ? null : Text(subtitle, style: BookText.caption()),
                value: value,
                activeThumbColor: BookColors.paperLight,
                activeTrackColor: BookColors.terracotta,
                onChanged: (v) {
                  _change((l) => set(l, v));
                  setSheet(() {});
                },
              );
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                    child: Text(tr('Dans tout le livre'), style: BookText.heading(size: 20)),
                  ),
                  row(tr('Post-it'), tr('Les petits mots laissés sur les pages'), layout.showPostits, (l, v) => l.showPostits = v),
                  row(tr('Photos'), '', layout.showPhotos, (l, v) => l.showPhotos = v),
                  row(tr('Nom de l\'auteur'), tr('Au-dessus de chaque réponse'), layout.showAuthors, (l, v) => l.showAuthors = v),
                  row(tr('Date des souvenirs'), tr('« été 1972 », « vers 1965 »'), layout.showDates, (l, v) => l.showDates = v),
                  row(tr('Sommaire'), '', layout.showToc, (l, v) => l.showToc = v),
                  row(tr('Grand texte'), tr('Plus facile à lire'), layout.bigText, (l, v) => l.bigText = v),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    child: TextButton.icon(
                      onPressed: () {
                        _change((l) {
                          l.hidden.clear();
                          l.gaps.clear();
                          l.photoSizes.clear();
                        });
                        Navigator.pop(context);
                        showBookToast(tr('Tout est réaffiché, espaces et tailles d\'origine.'));
                      },
                      icon: const Icon(Icons.restart_alt_rounded),
                      label: Text(tr('Tout réafficher et remettre les espaces')),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _makePdf(BookContent content) async {
    final layout = _layout;
    if (layout == null || _pdfProgress != null) return;
    if (content.printed(layout).isEmpty) {
      showBookToast(tr('Le livre est vide : affiche au moins une question.'), error: true);
      return;
    }
    setState(() => _pdfProgress = 0);
    try {
      final api = ref.read(apiProvider);
      final bytes = await BookPdf(
        content: content,
        layout: layout,
        photoBytes: api.fileBytes,
        onProgress: (p) => mounted ? setState(() => _pdfProgress = p) : null,
      ).build();
      final name = 'livre-${_slug(content.family.name)}.pdf';
      await SharePlus.instance.share(ShareParams(
        title: content.titleOf(layout),
        files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: name)],
        fileNameOverrides: [name],
      ));
    } catch (e) {
      AppLog.warn('PDF du livre non créé', e);
      showBookToast(kIsWeb ? tr('Le PDF n\'a pas pu être créé sur le site.') : tr('Le PDF n\'a pas pu être créé.'), error: true);
    } finally {
      if (mounted) setState(() => _pdfProgress = null);
    }
  }

  static String _slug(String s) {
    final lower = s.toLowerCase().trim();
    final clean = lower.replaceAll(RegExp(r'[^a-z0-9àâäéèêëîïôöùûüç]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    return clean.isEmpty ? 'famille' : clean;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE9E1CF),
      body: AsyncBook<Library>(
        value: ref.watch(libraryProvider),
        backLabel: tr('Famille'),
        builder: (library) {
          final family = library.family(widget.familyId);
          final layout = _layout;
          if (family == null) {
            return Center(child: Text(tr('Tu ne fais pas (ou plus) partie de cette famille.')));
          }
          if (layout == null) return const Center(child: CircularProgressIndicator());
          final social = ref.watch(socialProvider).valueOrNull;
          final content = BookContent.build(library: library, social: social, family: family, layout: layout);
          return SafeArea(
            child: Column(
              children: [
                _TopBar(
                  family: family,
                  busy: _pdfProgress,
                  onPlan: () => _openPlan(content),
                  onOptions: _options,
                  onPdf: () => _makePdf(content),
                ),
                Expanded(
                  child: content.chapters.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text(
                              tr('Le livre se remplira avec les pages écrites par les membres de « {0} ».', [family.name]),
                              textAlign: TextAlign.center,
                              style: BookText.prose(),
                            ),
                          ),
                        )
                      : _pages(content, layout, library),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  child: _selected == null ? const SizedBox(width: double.infinity) : _toolbar(content, layout),
                ),
                if (_loadError != null && _selected == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(tr('Réglages de la famille non chargés : la mise en page part de zéro.'), style: BookText.caption(size: 12)),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _pages(BookContent content, BookLayout layout, Library library) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(constraints.maxWidth - 28, 560.0);
        final s = width / BookSpec.pageWidth;
        final printed = content.printed(layout);
        final names = content.namesOf(layout);
        String authorOf(UserId id) => library.person(id).displayName;
        final sheets = <Widget>[
          CoverSheet(scale: s, layout: layout, title: content.titleOf(layout), names: names, selected: _selected, onSelect: _select),
          TitleSheet(
            scale: s,
            title: content.titleOf(layout),
            subtitle: layout.subtitle,
            names: names,
            printedOn: tr('Imprimé en {0}', [formatFrenchMonthYear(DateTime.now())]),
          ),
          if (layout.showToc) TocSheet(scale: s, chapters: printed),
        ];
        for (final (i, chapter) in content.chapters.indexed) {
          final shown = printed.where((c) => c.category.id == chapter.category.id).firstOrNull;
          final answers = shown?.questions.fold<int>(0, (n, q) => n + q.answers.where((a) => !layout.isHidden(a.key)).length) ?? 0;
          final authors = <String>{
            for (final q in shown?.questions ?? const <BookQuestion>[])
              for (final a in q.answers)
                if (!layout.isHidden(a.key)) a.author.displayName,
          };
          sheets.add(KeyedSubtree(
            key: _keyOf('chapter:${chapter.category.id}'),
            child: Opacity(
              opacity: shown == null ? 0.5 : 1,
              child: ChapterSheet(
                scale: s,
                number: shown == null ? i + 1 : printed.indexOf(shown) + 1,
                chapter: chapter,
                subtitle: shown == null
                    ? tr('Toutes les questions de ce chapitre sont masquées : il ne sera pas imprimé.')
                    : chapterSubtitle(shown.questions.length, answers, authors.toList()),
              ),
            ),
          ));
          for (final q in chapter.questions) {
            sheets.add(KeyedSubtree(
              key: _keyOf(q.key),
              child: QuestionSheet(
                scale: s,
                chapter: chapter,
                question: q,
                layout: layout,
                selected: _selected,
                onSelect: _select,
                onHide: _toggleHidden,
                authorOf: authorOf,
              ),
            ));
          }
        }
        // Tout le livre d'un seul tenant : on le fait défiler comme un PDF.
        return Scrollbar(
          controller: _scroll,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
            child: Center(
              child: Column(
                children: [
                  for (final sheet in sheets) Padding(padding: const EdgeInsets.only(bottom: 18), child: sheet),
                  Text(tr('Fin du livre'), style: BookText.caption()),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _toolbar(BookContent content, BookLayout layout) {
    final key = _selected!;
    final kind = key.split(':').first;
    final hidden = layout.isHidden(key);
    final label = switch (kind) {
      'q' => tr('La question'),
      'a' => tr('Une réponse'),
      'm' => tr('Une photo'),
      'c' => tr('Un post-it'),
      _ => '',
    };
    final light = IconButton.styleFrom(foregroundColor: BookColors.paperLight);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
      decoration: BoxDecoration(color: BookColors.ink, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Expanded(child: Text(label, style: BookText.body(size: 14, color: BookColors.paperLight))),
          if (kind == 'm' && !hidden) ...[
            IconButton(style: light, tooltip: tr('Photo plus petite'), onPressed: layout.photoSizeOf(key) > 0 ? () => _size(-1) : null, icon: const Icon(Icons.photo_size_select_small_rounded)),
            IconButton(style: light, tooltip: tr('Photo plus grande'), onPressed: layout.photoSizeOf(key) < 3 ? () => _size(1) : null, icon: const Icon(Icons.photo_size_select_large_rounded)),
          ],
          if (!hidden) ...[
            IconButton(style: light, tooltip: kind == 'q' ? tr('Moins d\'espace sous la question') : tr('Moins d\'espace au-dessus'), onPressed: layout.gapOf(key) > 0 ? () => _gap(-1) : null, icon: const Icon(Icons.compress_rounded)),
            IconButton(style: light, tooltip: kind == 'q' ? tr('Plus d\'espace sous la question') : tr('Plus d\'espace au-dessus'), onPressed: layout.gapOf(key) < 3 ? () => _gap(1) : null, icon: const Icon(Icons.expand_rounded)),
          ],
          if (kind == 'q')
            IconButton(style: light, tooltip: tr('Déplacer la question'), onPressed: () => _openPlan(content), icon: const Icon(Icons.swap_vert_rounded)),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: BookColors.paperLight,
              side: const BorderSide(color: BookColors.gold),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: () => _toggleHidden(key),
            child: Text(hidden ? tr('Afficher') : tr('Masquer')),
          ),
          IconButton(style: light, tooltip: tr('Fermer'), onPressed: () => setState(() => _selected = null), icon: const Icon(Icons.close_rounded)),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.family, required this.busy, required this.onPlan, required this.onOptions, required this.onPdf});

  final Family family;
  final double? busy;
  final VoidCallback onPlan;
  final VoidCallback onOptions;
  final VoidCallback onPdf;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 6, 10, 6),
      decoration: const BoxDecoration(
        color: BookColors.paper,
        border: Border(bottom: BorderSide(color: BookColors.paperEdge)),
      ),
      child: Row(
        children: [
          IconButton(tooltip: tr('Retour'), onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back_rounded, color: BookColors.leatherDark)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(tr('LIVRE À IMPRIMER'), style: BookText.label(size: 10.5)),
                    const SizedBox(width: 6),
                    const VipBadge(size: 9),
                  ],
                ),
                Text(family.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: BookText.heading(size: 18)),
              ],
            ),
          ),
          IconButton(tooltip: tr('Toutes les pages : déplacer, masquer'), onPressed: onPlan, icon: const Icon(Icons.view_list_rounded, color: BookColors.leatherDark)),
          IconButton(tooltip: tr('Réglages du livre'), onPressed: onOptions, icon: const Icon(Icons.tune_rounded, color: BookColors.leatherDark)),
          const SizedBox(width: 2),
          FilledButton.icon(
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
            onPressed: busy == null ? onPdf : null,
            icon: busy == null
                ? const Icon(Icons.picture_as_pdf_rounded, size: 18)
                : SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, value: busy == 0 ? null : busy)),
            label: const Text('PDF'),
          ),
        ],
      ),
    );
  }
}
