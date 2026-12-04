import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/theme/book_theme.dart';
import '../../state/providers.dart';
import 'ornaments.dart';
import 'paper.dart';

/// Squelette commun des pages : papier, marges, retour, tirer pour rafraîchir.
class BookPage extends StatelessWidget {
  const BookPage({
    super.key,
    required this.children,
    this.onRefresh,
    this.tint,
    this.backLabel,
    this.padding = const EdgeInsets.fromLTRB(26, 18, 22, 28),
  });

  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final Color? tint;

  /// Affiche un bouton retour avec ce libellé quand il est non nul.
  final String? backLabel;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    Widget scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      slivers: [
        if (backLabel != null) SliverToBoxAdapter(child: BackHeader(label: backLabel!)),
        SliverPadding(
          padding: padding,
          sliver: SliverList.list(children: children),
        ),
      ],
    );
    if (onRefresh != null) {
      scroll = RefreshIndicator(
        onRefresh: onRefresh!,
        color: BookColors.terracotta,
        backgroundColor: BookColors.paperLight,
        child: scroll,
      );
    }
    return PaperBackground(
      tint: tint,
      child: SafeArea(bottom: false, child: scroll),
    );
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
              tooltip: 'Retour',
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
        children: const [SizedBox(height: 160), Center(child: _TurningPages())],
      ),
      error: (error, _) => BookPage(
        backLabel: backLabel,
        onRefresh: () async => retryEverything(ref),
        children: [
          const SizedBox(height: 110),
          const Center(child: WaxSeal(size: 56, child: Icon(Icons.menu_book_rounded, color: BookColors.paperLight))),
          const SizedBox(height: 20),
          Text('Une page manque à l\'appel', textAlign: TextAlign.center, style: BookText.display(size: 26)),
          const SizedBox(height: 10),
          Text(describeError(error), textAlign: TextAlign.center, style: BookText.caption(size: 16)),
          const SizedBox(height: 24),
          Center(
            child: FilledButton.icon(
              onPressed: () => retryEverything(ref),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Réessayer'),
            ),
          ),
        ],
      ),
    );
  }
}

class _TurningPages extends StatelessWidget {
  const _TurningPages();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(
          width: 34,
          height: 34,
          child: CircularProgressIndicator(strokeWidth: 2, color: BookColors.gold),
        ),
        const SizedBox(height: 16),
        Text('On feuillette le livre…', style: BookText.caption(size: 16)),
      ],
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
            child: Text(label.toUpperCase(), style: BookText.label(size: 9.5, color: BookColors.inkSoft).copyWith(letterSpacing: 1.4)),
          ),
        ],
      ),
    );
  }
}
