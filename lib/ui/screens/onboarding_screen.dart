import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/book_feedback.dart';
import '../../core/services/reminders.dart';
import '../../core/theme/book_theme.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';
import '../widgets/papy.dart';
import 'settings_screen.dart';

/// Accueil de bienvenue au premier lancement : trois pages qu'on tourne, puis le prénom.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pages = PageController();
  final _first = TextEditingController();
  final _last = TextEditingController();
  int _index = 0;
  bool _saving = false;
  bool _prefilled = false;

  /// Papy présente l'app en trois pages, à la première personne.
  static const _intro = [
    (
      Icons.auto_stories_rounded,
      'Le livre de tes souvenirs',
      'Bonjour, moi c\'est Papy ! Ici, chacun a son livre de souvenirs. Ton enfance, tes premiers amours, '
          'la cuisine de ta grand-mère, les voyages qui t\'ont changé… Tu écris comme si tu me racontais tout ça, '
          'assis à côté de moi.',
      BookColors.terracotta,
    ),
    (
      Icons.family_restroom_rounded,
      'Ta famille',
      'Tes proches ont aussi leur livre. Vous lisez les pages des uns et des autres, et page après page, '
          'vos histoires se répondent. C\'est comme ça qu\'on garde la mémoire de la famille, '
          'pour la transmettre aux suivants.',
      BookColors.rose,
    ),
    (
      Icons.wb_sunny_outlined,
      'Un souvenir à la fois',
      'Chaque jour, je te laisse une petite question sur un post-it. Quelques lignes suffisent : '
          'un souvenir après l\'autre, tu laisses à ceux que tu aimes un peu de ton histoire.',
      BookColors.sage,
    ),
  ];

  @override
  void dispose() {
    _pages.dispose();
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  void _next() {
    BookFeedback.play(BookSound.page);
    _pages.nextPage(duration: BookMotion.scaled(const Duration(milliseconds: 420)), curve: Curves.easeInOutCubic);
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    final first = _first.text.trim();
    final last = _last.text.trim();
    final me = ref.read(sessionProvider).valueOrNull;
    if (first.isNotEmpty && (me == null || me.firstname != first || me.lastname != last)) {
      await runBookAction(() => ref.read(bookActionsProvider).rename(first, last));
    }
    await ref.read(localStoreProvider).setOnboardingDone();
    await _askNotifications();
    if (!mounted) return;
    setState(() => _saving = false);
    context.go('/accueil');
  }

  Future<void> _recover() async {
    final done = await recoverBook(context, ref);
    if (!done || !mounted) return;
    await ref.read(localStoreProvider).setOnboardingDone();
    await _askNotifications();
    if (mounted) context.go('/accueil');
  }

  /// Le rappel quotidien est actif par défaut : on demande l'autorisation d'envoyer des notifications.
  Future<void> _askNotifications() async {
    if (ref.read(settingsProvider).reminderEnabled) await Reminders.requestPermission();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).valueOrNull;
    if (me != null && !_prefilled) {
      _prefilled = true;
      _first.text = me.firstname;
      _last.text = me.lastname;
    }
    final total = _intro.length + 1;

    return Scaffold(
      body: PaperBackground(
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.topRight,
                child: TextButton(
                  onPressed: _index < _intro.length ? () => _pages.jumpToPage(_intro.length) : null,
                  child: Text(_index < _intro.length ? 'Passer' : ''),
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (i) => setState(() => _index = i),
                  children: [
                    for (final (i, (icon, title, text, color)) in _intro.indexed)
                      _IntroPage(icon: icon, title: title, text: text, color: color, active: _index == i),
                    _NamePage(
                      first: _first,
                      last: _last,
                      readerId: me?.readerCode,
                      onRecover: _recover,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                child: Row(
                  children: [
                    for (var i = 0; i < total; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.only(right: 6),
                        width: i == _index ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == _index ? BookColors.terracotta : BookColors.paperEdge,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    const Spacer(),
                    FilledButton(
                      onPressed: _saving ? null : (_index < _intro.length ? _next : _finish),
                      child: Text(_index < _intro.length ? 'Tourner la page' : 'Ouvrir mon livre'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IntroPage extends StatelessWidget {
  const _IntroPage({required this.icon, required this.title, required this.text, required this.color, required this.active});

  final IconData icon;
  final String title;
  final String text;
  final Color color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final papy = (box.maxHeight * 0.3).clamp(110.0, 170.0);
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 26),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title, textAlign: TextAlign.center, style: BookText.display(size: 34)),
                const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 14, horizontal: 60)),
                PapySays(
                  text: text,
                  active: active,
                  papySize: papy,
                  accent: WaxSeal(size: 40, color: color, child: Icon(icon, color: Colors.white, size: 20)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NamePage extends StatelessWidget {
  const _NamePage({required this.first, required this.last, required this.readerId, required this.onRecover});

  final TextEditingController first;
  final TextEditingController last;
  final String? readerId;
  final VoidCallback onRecover;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 20),
      children: [
        const Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Papy(size: 82),
            SizedBox(width: 10),
            Expanded(child: _MiniBubble('À toi ! Dis-moi ton prénom, et ton livre est prêt.')),
          ],
        ),
        const SizedBox(height: 14),
        Text('Ce livre appartient à…', textAlign: TextAlign.center, style: BookText.display(size: 30)),
        const SizedBox(height: 18),
        TextField(
          controller: first,
          textCapitalization: TextCapitalization.words,
          style: BookText.hand(size: 30),
          textAlign: TextAlign.center,
          decoration: const InputDecoration(labelText: 'Ton prénom'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: last,
          textCapitalization: TextCapitalization.words,
          style: BookText.hand(size: 26),
          textAlign: TextAlign.center,
          decoration: const InputDecoration(labelText: 'Ton nom (facultatif)'),
        ),
        const OrnamentDivider(label: 'J\'ai été invité', padding: EdgeInsets.only(top: 30, bottom: 12)),
        Text(
          'Pour qu\'un proche t\'ajoute à sa famille, donne-lui ton code lecteur :',
          textAlign: TextAlign.center,
          style: BookText.caption(size: 15),
        ),
        const SizedBox(height: 8),
        Center(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: readerId == null
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: readerId!));
                    showBookToast('Code lecteur copié.');
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Text(readerId == null ? '…' : readerId!, style: BookText.number(size: 40, color: BookColors.leather)),
            ),
          ),
        ),
        Text(
          'Son invitation arrivera dans l\'onglet Familles, dans une enveloppe.',
          textAlign: TextAlign.center,
          style: BookText.caption(size: 14, color: BookColors.inkFaint),
        ),
        const OrnamentDivider(label: 'J\'ai déjà un livre', padding: EdgeInsets.only(top: 26, bottom: 8)),
        Center(
          child: OutlinedButton.icon(
            onPressed: onRecover,
            icon: const Icon(Icons.restore_page_outlined),
            label: const Text('Retrouver mon livre'),
          ),
        ),
      ],
    );
  }
}

/// Petite bulle de Papy, à côté de lui (pointe à gauche).
class _MiniBubble extends StatelessWidget {
  const _MiniBubble(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 40),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: BookColors.paperLight,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(18),
          topRight: Radius.circular(18),
          bottomRight: Radius.circular(18),
          bottomLeft: Radius.circular(4),
        ),
        border: Border.all(color: BookColors.paperEdge),
        boxShadow: [BoxShadow(color: BookColors.ink.withValues(alpha: 0.08), blurRadius: 4, offset: const Offset(0, 1.5))],
      ),
      child: Text(text, style: BookText.body(size: 16, color: BookColors.ink)),
    );
  }
}
