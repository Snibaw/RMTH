import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/services/reminders.dart';
import '../../core/theme/book_theme.dart';
import '../../core/web/download.dart';
import '../../core/web/google_button.dart';
import '../../data/models/models.dart' show Person, defaultGoogleWebClientId;
import 'about_screen.dart' show privacyPolicyUrl;
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/captcha.dart';
import 'account/email_auth.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';
import '../widgets/papy.dart';
import '../../core/router/app_router.dart' show pendingLink;
import '../../core/router/routes.dart';
import '../../core/i18n/i18n.dart';

/// Fiche de l'app Android sur Google Play (lien du site web).
const playStoreUrl = 'https://play.google.com/store/apps/details?id=fr.rmth.raconte_moi_ton_histoire';

/// Accueil de bienvenue : une seule page (Papy, « Comment ça marche », la connexion).
/// Trois façons d'ouvrir son livre : Google (principale), e-mail + mot de passe, ou essai sans compte.
/// Un compte connu retrouve son livre ; un nouveau confirme son prénom et son nom (pré-remplis par Google).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _first = TextEditingController();
  final _last = TextEditingController();
  bool _saving = false;
  late bool _signedIn = ref.read(apiProvider).isSignedIn;
  bool _prefilled = false;
  bool _showEmail = false;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  /// Connexion Google : livre retrouvé (on entre directement) ou livre neuf (on complète le nom).
  /// [idToken] : jeton déjà obtenu par le bouton Google du site web.
  Future<void> _signIn({String? idToken}) async {
    setState(() => _saving = true);
    try {
      final me = await ref.read(sessionProvider.notifier).signInWithGoogle(idToken: idToken);
      await _opened(me);
    } on ApiException catch (e) {
      if (!e.isCancelled) showBookToast(e.userMessage, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toggleEmail() => setState(() => _showEmail = !_showEmail);

  /// Connexion par e-mail réussie (formulaire e-mail).
  Future<void> _emailDone() async {
    final me = await ref.read(sessionProvider.notifier).reload();
    await _opened(me);
  }

  /// Essai sans compte : on explique ce que permet le mode démo, puis on ouvre un livre privé.
  Future<void> _startDemo() async {
    final ok = await showBookConfirm(
      context,
      title: tr('Essayer sans compte'),
      message: tr('Tu peux écrire ton livre et répondre aux questions, en texte seulement.\n\nTon livre reste privé : pas de famille, pas de post-it, pas de photo ni de voix. Tu pourras créer ton compte plus tard (Réglages) sans rien perdre.\n\nUn livre d\'essai laissé sans visite pendant 30 jours est effacé.'),
      confirmLabel: tr('C\'est parti'),
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    try {
      final config = await ref.read(configProvider.future);
      if (!mounted) return;
      final captcha = await askCaptcha(context, config.turnstileSiteKey);
      if (captcha == null) return;
      await ref.read(apiProvider).startDemo(captcha: captcha.isEmpty ? null : captcha);
      final me = await ref.read(sessionProvider.notifier).reload();
      await _opened(me);
    } on ApiException catch (e) {
      if (!e.isCancelled) showBookToast(e.userMessage, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Un livre vient de s'ouvrir : livre connu → on entre ; livre neuf → on complète le prénom.
  Future<void> _opened(Person me) async {
    {
      await ref.read(localStoreProvider).clearReaderData();
      if (me.firstname.trim().isNotEmpty) {
        showBookToast(tr('Bon retour, {0} !', [me.displayName]));
        await _complete();
        return;
      }
      final (first, last) = ref.read(apiProvider).googleName;
      _first.text = first;
      _last.text = last;
      _prefilled = true;
      if (mounted) setState(() => _signedIn = true);
    }
  }

  Future<void> _finish() async {
    final first = _first.text.trim();
    final last = _last.text.trim();
    if (first.isEmpty) {
      showBookToast(tr('Dis-moi au moins ton prénom.'), error: true);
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
    // Arrivé par le QR code d'une carte de lecteur : on reprend là où on allait.
    final link = pendingLink;
    pendingLink = null;
    if (link != null) context.push(link);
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
    return _welcome();
  }
}

extension on _OnboardingScreenState {
  /// Une seule page de connexion qui explique l'app, puis le prénom pour un livre neuf.
  Widget _welcome() {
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
              Center(child: Image.asset('assets/images/logo.png', height: 140, semanticLabel: tr('Arbre de famille'))),
              const SizedBox(height: 10),
              Text(tr('Raconte Moi Ton Histoire'), textAlign: TextAlign.center, style: BookText.display(size: 32)),
              const SizedBox(height: 4),
              Text(tr('Le livre de souvenirs de la famille'), textAlign: TextAlign.center, style: BookText.caption(size: 16)),
              const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 16, horizontal: 60)),
              if (_signedIn) ..._name() else ..._signInSection(),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _signInSection() {
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Papy(size: 82, animated: false),
          SizedBox(width: 10),
          Expanded(
            child: _MiniBubble(
              tr('Bonjour, moi c\'est Papy ! Ici, chacun écrit le livre de sa vie, et sa famille le lit.'),
            ),
          ),
        ],
      ),
      OrnamentDivider(label: tr('Comment ça marche'), padding: EdgeInsets.only(top: 18, bottom: 6)),
      _WebStep(1, tr('Connecte-toi avec Google ou ton e-mail. Ton livre t\'attend, sur ordinateur comme sur téléphone.')),
      _WebStep(2, tr('Réponds à une question par jour : quelques lignes, une photo, ou ta voix.')),
      _WebStep(3, tr('Invite tes proches dans ta famille (code lecteur ou QR code), et lisez vos livres les uns des autres.')),
      const SizedBox(height: 24),
      Text(tr('Ouvrir mon livre'), textAlign: TextAlign.center, style: BookText.display(size: 28)),
      const SizedBox(height: 6),
      Text(
        tr('Si tu as déjà un livre, tu le retrouves. Sinon, on t\'en ouvre un tout neuf.'),
        textAlign: TextAlign.center,
        style: BookText.caption(size: 15),
      ),
      const SizedBox(height: 16),
      Center(
        child: _saving
            ? const SizedBox(height: 44, child: Center(child: CircularProgressIndicator()))
            : kIsWeb
                ? GoogleWebButton(
                    clientId: defaultGoogleWebClientId,
                    onToken: (token) => _signIn(idToken: token),
                    onError: (_) => showBookToast(tr('La connexion Google n\'a pas abouti.'), error: true),
                  )
                : FilledButton.icon(
                    onPressed: _signIn,
                    icon: const Icon(Icons.login_rounded),
                    label: Text(tr('Continuer avec Google')),
                  ),
      ),
      const SizedBox(height: 12),
      if (!_saving)
        Center(
          child: OutlinedButton.icon(
            onPressed: _toggleEmail,
            icon: const Icon(Icons.mail_outline_rounded),
            label: Text(tr('Avec mon e-mail')),
          ),
        ),
      if (_showEmail && !_saving)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: EmailAuthPanel(purpose: EmailAuthPurpose.welcome, onDone: _emailDone),
        ),
      const SizedBox(height: 12),
      if (!_saving)
        Center(
          child: OutlinedButton.icon(
            onPressed: _startDemo,
            icon: const Icon(Icons.auto_stories_outlined),
            label: Text(tr('Essayer sans compte')),
          ),
        ),
      const SizedBox(height: 14),
      if (kIsWeb)
      Center(
        child: TextButton(
          onPressed: () => openInNewTab(playStoreUrl),
          child: Text(tr('Télécharger l\'app Android')),
        ),
      ),
      const SizedBox(height: 26),
      if (kIsWeb)
      Center(
        child: TextButton(
          onPressed: () => openInNewTab(privacyPolicyUrl),
          child: Text(tr('Politique de confidentialité')),
        ),
      ),
    ];
  }

  List<Widget> _name() {
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Papy(size: 82, animated: false),
          SizedBox(width: 10),
          Expanded(child: _MiniBubble(tr('Bienvenue ! Vérifie ton prénom, et ton livre est prêt.'))),
        ],
      ),
      Text(tr('Ce livre appartient à…'), textAlign: TextAlign.center, style: BookText.display(size: 28)),
      const SizedBox(height: 14),
      TextField(
        controller: _first,
        textCapitalization: TextCapitalization.words,
        style: BookText.hand(size: 30),
        textAlign: TextAlign.center,
        decoration: InputDecoration(labelText: tr('Ton prénom')),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _last,
        textCapitalization: TextCapitalization.words,
        style: BookText.hand(size: 26),
        textAlign: TextAlign.center,
        decoration: InputDecoration(labelText: tr('Ton nom (facultatif)')),
        onSubmitted: (_) => _saving ? null : _finish(),
      ),
      const SizedBox(height: 22),
      Center(
        child: FilledButton(
          onPressed: _saving ? null : _finish,
          child: Text(tr('Ouvrir mon livre')),
        ),
      ),
    ];
  }
}

/// Une étape numérotée de « Comment ça marche ».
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
