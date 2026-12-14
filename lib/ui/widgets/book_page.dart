import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/theme/book_theme.dart';
import '../../state/providers.dart';
import 'ornaments.dart';
import 'paper.dart';
import '../../core/i18n/i18n.dart';

/// Demande de remonter en haut de la page principale d'un onglet (on touche l'onglet où l'on est déjà).
/// La valeur porte la racine de l'onglet (« /accueil »…) et un compteur pour répéter la demande.
final scrollToTopRequest = ValueNotifier<(String, int)>(('', 0));

/// Squelette commun des pages : papier, marges, retour, tirer pour rafraîchir.
/// Sur une tablette, le texte garde une largeur de page de livre au lieu de s'étirer.
class BookPage extends StatefulWidget {
  const BookPage({
    super.key,
    required this.children,
    this.onRefresh,
    this.tint,
    this.backLabel,
    this.bottom,
    this.padding = const EdgeInsets.fromLTRB(26, 18, 22, 28),
    this.maxWidth = 720,
  });

  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final Color? tint;

  /// Affiche un bouton retour avec ce libellé quand il est non nul.
  final String? backLabel;

  /// Posé en bas de la page, sur le même papier, hors du défilement (flèches de pages).
  final Widget? bottom;
  final EdgeInsetsGeometry padding;

  /// Largeur maximale du texte (tablette, paysage).
  final double maxWidth;

  @override
  State<BookPage> createState() => _BookPageState();
}

class _BookPageState extends State<BookPage> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    scrollToTopRequest.addListener(_onScrollToTop);
  }

  @override
  void dispose() {
    scrollToTopRequest.removeListener(_onScrollToTop);
    _scroll.dispose();
    super.dispose();
  }

  void _onScrollToTop() {
    if (!mounted || !_scroll.hasClients || _scroll.offset <= 0) return;
    String root;
    try {
      final segments = GoRouterState.of(context).uri.pathSegments;
      // Seule la page principale de l'onglet touché remonte.
      if (segments.length != 1) return;
      root = '/${segments.first}';
    } catch (_) {
      return;
    }
    if (root != scrollToTopRequest.value.$1) return;
    _scroll.animateTo(0, duration: BookMotion.scaled(const Duration(milliseconds: 450)), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    // Largeur réellement donnée à la page (et non celle de l'écran) : dans une double page,
    // chaque moitié garde ses propres marges.
    return LayoutBuilder(builder: (context, constraints) => _build(context, constraints.maxWidth));
  }

  Widget _build(BuildContext context, double width) {
    final side = width > widget.maxWidth + 80 ? (width - widget.maxWidth) / 2 : 0.0;
    final padding = widget.padding.add(EdgeInsets.symmetric(horizontal: side));
    Widget scroll = CustomScrollView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      slivers: [
        if (widget.backLabel != null)
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: side),
            sliver: SliverToBoxAdapter(child: BackHeader(label: widget.backLabel!)),
          ),
        SliverPadding(
          padding: padding,
          sliver: SliverList.list(children: widget.children),
        ),
      ],
    );
    if (widget.onRefresh != null) {
      scroll = RefreshIndicator(
        onRefresh: widget.onRefresh!,
        color: BookColors.terracotta,
        backgroundColor: BookColors.paperLight,
        child: scroll,
      );
    }
    Widget page = SafeArea(bottom: false, child: scroll);
    if (widget.bottom != null) page = Column(children: [Expanded(child: page), widget.bottom!]);
    // Pas de retour par balayage : on revient en arrière avec le bouton en haut à gauche.
    if (widget.backLabel != null) page = PopScope(canPop: false, child: page);
    return PaperBackground(tint: widget.tint, child: page);
  }
}

class BackHeader extends StatelessWidget {
  const BackHeader({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 22, 0),
      child: Row(
        children: [
          Material(
            color: BookColors.paperLight,
            shape: const CircleBorder(side: BorderSide(color: BookColors.line)),
            child: IconButton(
              tooltip: tr('Retour'),
              icon: const Icon(Icons.chevron_left_rounded, color: BookColors.inkSoft),
              onPressed: () => context.pop(),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: BookText.heading(size: 20)),
          ),
        ],
      ),
    );
  }
}

/// Affiche une [AsyncValue] du livre : chargement, erreur avec « Réessayer », ou contenu.
class AsyncBook<T> extends ConsumerWidget {
  const AsyncBook({super.key, required this.value, required this.builder, this.backLabel});

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final String? backLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return value.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      skipError: true,
      data: builder,
      loading: () => BookPage(
        backLabel: backLabel,
        children: const [SizedBox(height: 20), PseudoTextLoader()],
      ),
      error: (error, _) => BookPage(
        backLabel: backLabel,
        onRefresh: () async => retryEverything(ref),
        children: [
          const SizedBox(height: 110),
          const Center(child: WaxSeal(size: 56, child: Icon(Icons.menu_book_rounded, color: BookColors.paperLight))),
          const SizedBox(height: 20),
          Text(tr('Une page manque à l\'appel'), textAlign: TextAlign.center, style: BookText.display(size: 26)),
          const SizedBox(height: 10),
          Text(describeError(error), textAlign: TextAlign.center, style: BookText.caption(size: 16)),
          const SizedBox(height: 24),
          Center(
            child: FilledButton.icon(
              onPressed: () => retryEverything(ref),
              icon: const Icon(Icons.refresh_rounded),
              label: Text(tr('Réessayer')),
            ),
          ),
        ],
      ),
    );
  }
}

/// Chargement en faux texte : une page de lignes grisées qui pulse doucement.
class PseudoTextLoader extends StatefulWidget {
  const PseudoTextLoader({super.key, this.lines = 14});

  final int lines;

  @override
  State<PseudoTextLoader> createState() => _PseudoTextLoaderState();
}

class _PseudoTextLoaderState extends State<PseudoTextLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final Animation<double> _opacity =
      _pulse.drive(CurveTween(curve: Curves.easeInOut)).drive(Tween(begin: 0.45, end: 0.85));

  @override
  void initState() {
    super.initState();
    if (!BookMotion.none) _pulse.repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final widths = [0.35, 0.8, 1.0, 0.95, 0.6, 0.0, 1.0, 0.92, 0.97, 0.4, 0.0, 0.88, 1.0, 0.7];
    return Semantics(
      label: tr('Chargement du livre'),
      // FadeTransition : seule l'opacité change à chaque image, les lignes ne sont pas reconstruites.
      child: FadeTransition(
        opacity: _opacity,
        child: RepaintBoundary(
          child: LayoutBuilder(
            builder: (context, constraints) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(width: 70, height: 7, decoration: _bar(BookColors.gold.withValues(alpha: 0.45))),
                const SizedBox(height: 14),
                Container(
                    width: constraints.maxWidth * 0.62,
                    height: 18,
                    decoration: _bar(BookColors.ink.withValues(alpha: 0.18))),
                const SizedBox(height: 30),
                for (var i = 0; i < widget.lines; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Container(
                      width: constraints.maxWidth * widths[i % widths.length],
                      height: widths[i % widths.length] == 0 ? 4 : 8,
                      decoration: _bar(widths[i % widths.length] == 0
                          ? Colors.transparent
                          : BookColors.inkSoft.withValues(alpha: 0.14)),
                    ),
                  ),
                const SizedBox(height: 10),
                Center(child: Text(tr('On feuillette le livre…'), style: BookText.caption(size: 15))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static BoxDecoration _bar(Color color) => BoxDecoration(color: color, borderRadius: BorderRadius.circular(5));
}

/// État vide illustré : un petit dessin (bougie, tiroir, plume…) et une phrase.
class IllustratedEmpty extends StatelessWidget {
  const IllustratedEmpty({super.key, required this.icon, required this.text, this.title, this.action});

  final IconData icon;
  final String? title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [BookColors.ochre.withValues(alpha: 0.22), Colors.transparent]),
                ),
              ),
              Icon(icon, size: 48, color: BookColors.leather.withValues(alpha: 0.75)),
            ],
          ),
          if (title != null) ...[
            const SizedBox(height: 8),
            Text(title!, textAlign: TextAlign.center, style: BookText.heading(size: 21)),
          ],
          const SizedBox(height: 6),
          Text(text, textAlign: TextAlign.center, style: BookText.caption(size: 15.5)),
          if (action != null) ...[const SizedBox(height: 14), action!],
        ],
      ),
    );
  }
}

/// Titre de section en petites capitales dorées.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.color = BookColors.gold});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(), style: BookText.label(color: color));
}

/// Texte d'état vide, en italique.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
      child: Text(text, textAlign: TextAlign.center, style: BookText.caption(size: 16)),
    );
  }
}

/// Petite case de statistique (pages, familles, jours…).
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.color = BookColors.terracotta});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      decoration: BoxDecoration(
        color: BookColors.paperLight.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: BookColors.goldLight.withValues(alpha: 0.7)),
      ),
      child: Column(
        children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: BookText.number(size: 30, color: color))),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label.toUpperCase(),
                style: BookText.label(size: 9.5, color: BookColors.inkSoft).copyWith(letterSpacing: 1.4)),
          ),
        ],
      ),
    );
  }
}
