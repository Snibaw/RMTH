import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/services/book_feedback.dart';
import '../../core/services/reminders.dart';
import '../../core/theme/book_theme.dart';
import '../../core/web/download.dart';
import '../../core/web/google_button.dart';
import '../../data/models/models.dart' show defaultGoogleWebClientId;
import 'about_screen.dart' show privacyPolicyUrl;
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';
import '../widgets/papy.dart';
import '../../core/router/routes.dart';

/// Accueil de bienvenue : trois pages qu'on tourne, puis la connexion Google.
/// Un compte connu retrouve son livre ; un nouveau confirme son prénom et son nom (pré-remplis par Google).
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
  late bool _signedIn = ref.read(apiProvider).isSignedIn;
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

  /// Connexion Google : livre retrouvé (on entre directement) ou livre neuf (on complète le nom).
  /// [idToken] : jeton déjà obtenu par le bouton Google du site web.
  Future<void> _signIn({String? idToken}) async {
    setState(() => _saving = true);
    try {
      final me = await ref.read(sessionProvider.notifier).signInWithGoogle(idToken: idToken);
      await ref.read(localStoreProvider).clearReaderData();
      if (me.firstname.trim().isNotEmpty) {
        showBookToast('Bon retour, ${me.displayName} !');
        await _complete();
        return;
      }
      final (first, last) = ref.read(apiProvider).googleName;
      _first.text = first;
      _last.text = last;
      _prefilled = true;
      if (mounted) setState(() => _signedIn = true);
    } on ApiException catch (e) {
      if (!e.isCancelled) showBookToast(e.userMessage, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _finish() async {
    final first = _first.text.trim();
    final last = _last.text.trim();
    if (first.isEmpty) {
      showBookToast('Dis-moi au moins ton prénom.', error: true);
      return;
    }
    setState(() => _saving = true);
    final me = ref.read(sessionProvider).valueOrNull;
    if (me == null || me.firstname != first || me.lastname != last) {
      final ok = await runBookAction(() => ref.read(bookActionsProvider).rename(first, last));
      if (!ok) {
        if (mounted) setState(() => _saving = false);
        return;
      }
    }
    await _complete();
  }

  Future<void> _complete() async {
    await ref.read(localStoreProvider).setOnboardingDone();
    await _askNotifications();
    if (!mounted) return;
    setState(() => _saving = false);
    context.go(Routes.home);
  }

  /// Le rappel quotidien est actif par défaut : on demande l'autorisation d'envoyer des notifications.
  Future<void> _askNotifications() async {
    if (ref.read(settingsProvider).reminderEnabled) await Reminders.requestPermission();
  }

  @override
  Widget build(BuildContext context) {
    final me = _signedIn ? ref.watch(sessionProvider).valueOrNull : null;
    if (me != null && !_prefilled) {
      _prefilled = true;
      final (gFirst, gLast) = ref.read(apiProvider).googleName;
      _first.text = me.firstname.isNotEmpty ? me.firstname : gFirst;
      _last.text = me.firstname.isNotEmpty ? me.lastname : gLast;
    }
    if (kIsWeb) return _webWelcome();
    final onLast = _index >= _intro.length;
    final total = _intro.length + 1;

    return Scaffold(
      body: PaperBackground(
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.topRight,
                child: TextButton(
                  onPressed: onLast ? null : () => _pages.jumpToPage(_intro.length),
                  child: Text(onLast ? '' : 'Passer'),
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (i) => setState(() => _index = i),
                  children: [
                    for (final (i, (icon, title, text, color)) in _intro.indexed)
                      _IntroPage(icon: icon, title: title, text: text, color: color, active: _index == i),
                    if (_signedIn) _NamePage(first: _first, last: _last) else const _SignInPage(),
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
                    if (onLast && !_signedIn)
                      FilledButton.icon(
                        onPressed: _saving ? null : _signIn,
                        icon: const Icon(Icons.login_rounded),
                        label: const Text('Continuer avec Google'),
                      )
                    else
                      FilledButton(
                        onPressed: _saving ? null : (onLast ? _finish : _next),
                        child: Text(onLast ? 'Ouvrir mon livre' : 'Tourner la page'),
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

extension on _OnboardingScreenState {
  /// Site web : une seule page de connexion qui explique l'app, puis le prénom pour un livre neuf.
  Widget _webWelcome() {
    return Scaffold(
      body: PaperBackground(
        child: SafeArea(
          child: ListView(
            // Sur un grand écran, la page garde une largeur de lecture, centrée.
            padding: EdgeInsets.symmetric(
              horizontal: math.max(24, (MediaQuery.sizeOf(context).width - 560) / 2),
              vertical: 28,
            ),
            children: [
              Center(child: Image.asset('assets/images/logo.png', height: 140, semanticLabel: 'Arbre de famille')),
              const SizedBox(height: 10),
              Text('Raconte Moi Ton Histoire', textAlign: TextAlign.center, style: BookText.display(size: 32)),
              const SizedBox(height: 4),
              Text('Le livre de souvenirs de la famille', textAlign: TextAlign.center, style: BookText.caption(size: 16)),
              const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 16, horizontal: 60)),
              if (_signedIn) ..._webName() else ..._webSignIn(),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _webSignIn() {
    return [
      const Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Papy(size: 82),
          SizedBox(width: 10),
          Expanded(
            child: _MiniBubble(
              'Bonjour, moi c\'est Papy ! Ici, chacun écrit le livre de sa vie, et sa famille le lit.',
            ),
          ),
        ],
      ),
      for (final (icon, title, text, color) in _OnboardingScreenState._intro)
        _WebPoint(icon: icon, title: title, text: text, color: color),
      const OrnamentDivider(label: 'Comment ça marche', padding: EdgeInsets.only(top: 18, bottom: 6)),
      const _WebStep(1, 'Connecte-toi avec ton compte Google. Ton livre t\'attend, sur ordinateur comme sur téléphone.'),
      const _WebStep(2, 'Réponds à une question par jour : quelques lignes, une photo, ou ta voix.'),
      const _WebStep(3, 'Invite tes proches dans ta famille avec leur code lecteur, et lisez-vous.'),
      const SizedBox(height: 24),
      Text('Ouvrir mon livre', textAlign: TextAlign.center, style: BookText.display(size: 28)),
      const SizedBox(height: 6),
      Text(
        'Si tu as déjà un livre, tu le retrouves. Sinon, on t\'en ouvre un tout neuf.',
        textAlign: TextAlign.center,
        style: BookText.caption(size: 15),
      ),
      const SizedBox(height: 16),
      Center(
        child: _saving
            ? const SizedBox(height: 44, child: Center(child: CircularProgressIndicator()))
            : GoogleWebButton(
                clientId: defaultGoogleWebClientId,
                onToken: (token) => _signIn(idToken: token),
                onError: (_) => showBookToast('La connexion Google n\'a pas abouti.', error: true),
              ),
      ),
      const SizedBox(height: 14),
      Center(
        child: OutlinedButton.icon(
          // Lien à venir (Play Store) : pour l'instant le bouton ne fait rien (choix de Snibaw).
          onPressed: () {},
          icon: const Icon(Icons.android_rounded),
          label: const Text('Télécharger l\'app Android'),
        ),
      ),
      const SizedBox(height: 26),
      Center(
        child: TextButton(
          onPressed: () => openInNewTab(privacyPolicyUrl),
          child: const Text('Politique de confidentialité'),
        ),
      ),
    ];
  }

  List<Widget> _webName() {
    return [
      const Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Papy(size: 82),
          SizedBox(width: 10),
          Expanded(child: _MiniBubble('Bienvenue ! Vérifie ton prénom, et ton livre est prêt.')),
        ],
      ),
      Text('Ce livre appartient à…', textAlign: TextAlign.center, style: BookText.display(size: 28)),
      const SizedBox(height: 14),
      TextField(
        controller: _first,
        textCapitalization: TextCapitalization.words,
        style: BookText.hand(size: 30),
        textAlign: TextAlign.center,
        decoration: const InputDecoration(labelText: 'Ton prénom'),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _last,
        textCapitalization: TextCapitalization.words,
        style: BookText.hand(size: 26),
        textAlign: TextAlign.center,
        decoration: const InputDecoration(labelText: 'Ton nom (facultatif)'),
        onSubmitted: (_) => _saving ? null : _finish(),
      ),
      const SizedBox(height: 22),
      Center(
        child: FilledButton(
          onPressed: _saving ? null : _finish,
          child: const Text('Ouvrir mon livre'),
        ),
      ),
    ];
  }
}

/// Site web : un des trois points de présentation (icône, titre, texte de Papy).
class _WebPoint extends StatelessWidget {
  const _WebPoint({required this.icon, required this.title, required this.text, required this.color});

  final IconData icon;
  final String title;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WaxSeal(size: 40, color: color, child: Icon(icon, color: Colors.white, size: 20)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: BookText.heading(size: 20)),
                const SizedBox(height: 4),
                Text(text, style: BookText.body(size: 15.5, color: BookColors.ink)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Site web : une étape numérotée de « Comment ça marche ».
class _WebStep extends StatelessWidget {
  const _WebStep(this.number, this.text);

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$number.', style: BookText.number(size: 20, color: BookColors.terracotta)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: BookText.body(size: 15.5, color: BookColors.ink))),
        ],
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

/// Dernière page sans compte : Papy explique la connexion Google (le bouton est en bas).
class _SignInPage extends StatelessWidget {
  const _SignInPage();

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
            Expanded(
              child: _MiniBubble(
                'Connecte-toi avec ton compte Google. Si tu as déjà un livre, je te le rends ; '
                'sinon, je t\'en ouvre un tout neuf.',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Center(child: Image.asset('assets/images/logo.png', height: 170, semanticLabel: 'Arbre de famille')),
        const SizedBox(height: 8),
        Text('Ouvrir mon livre', textAlign: TextAlign.center, style: BookText.display(size: 30)),
        const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 14, horizontal: 60)),
        Text(
          'Ton livre est gardé à l\'abri avec ton compte Google : tu le retrouves même en changeant de téléphone.',
          textAlign: TextAlign.center,
          style: BookText.caption(size: 15),
        ),
      ],
    );
  }
}

/// Livre neuf : prénom et nom, pré-remplis depuis Google.
class _NamePage extends StatelessWidget {
  const _NamePage({required this.first, required this.last});

  final TextEditingController first;
  final TextEditingController last;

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
            Expanded(child: _MiniBubble('Bienvenue ! Vérifie ton prénom, et ton livre est prêt.')),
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
