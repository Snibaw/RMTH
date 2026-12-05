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

  static const _intro = [
    (
      Icons.auto_stories_rounded,
      'Le livre de tes souvenirs',
      'Ton enfance, tes premiers amours, la cuisine de ta grand-mère, les voyages qui t\'ont changé… '
          'Ici, chaque page garde un morceau de ta vie. Tu écris comme si tu racontais à un proche, '
          'assis à côté de toi.',
      BookColors.terracotta,
    ),
    (
      Icons.family_restroom_rounded,
      'Ta famille',
      'Tes proches racontent aussi leurs souvenirs, et vous lisez les pages des uns et des autres. '
          'Page après page, vos histoires se répondent et tissent la mémoire de votre famille, '
          'celle qu\'on transmettra aux suivants.',
      BookColors.rose,
    ),
    (
      Icons.wb_sunny_outlined,
      'Un souvenir à la fois',
      'Chaque jour, une petite question t\'attend sur un post-it. Quelques lignes suffisent : '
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
                    for (final (icon, title, text, color) in _intro) _IntroPage(icon: icon, title: title, text: text, color: color),
                    _NamePage(
                      first: _first,
                      last: _last,
                      readerId: me?.id,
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
  const _IntroPage({required this.icon, required this.title, required this.text, required this.color});

  final IconData icon;
  final String title;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 34),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          WaxSeal(size: 86, color: color, child: Icon(icon, color: Colors.white, size: 40)),
          const SizedBox(height: 30),
          Text(title, textAlign: TextAlign.center, style: BookText.display(size: 36)),
          const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 16, horizontal: 60)),
          Text(text, textAlign: TextAlign.center, style: BookText.body(size: 18, color: BookColors.inkSoft)),
        ],
      ),
    );
  }
}

class _NamePage extends StatelessWidget {
  const _NamePage({required this.first, required this.last, required this.readerId, required this.onRecover});

  final TextEditingController first;
  final TextEditingController last;
  final int? readerId;
  final VoidCallback onRecover;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 20),
      children: [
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
          'Pour qu\'un proche t\'ajoute à sa famille, donne-lui ton numéro de lecteur :',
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
                    await Clipboard.setData(ClipboardData(text: '$readerId'));
                    showBookToast('Numéro de lecteur copié.');
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Text(readerId == null ? '…' : 'n° $readerId', style: BookText.number(size: 40, color: BookColors.leather)),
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
