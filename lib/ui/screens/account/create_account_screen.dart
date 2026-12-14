import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/book_theme.dart';
import '../../../core/web/google_button.dart';
import '../../../data/models/models.dart' show defaultGoogleWebClientId;
import '../../../data/rmth_api.dart' show GoogleHasBook;
import '../../../state/providers.dart';
import '../../widgets/book_dialogs.dart';
import '../../widgets/book_page.dart';
import '../../widgets/ornaments.dart';
import 'email_auth.dart';
import '../../../core/i18n/i18n.dart';

/// Mode démo → vrai compte (Google ou e-mail). Le livre d'essai est gardé tel quel.
class CreateAccountScreen extends ConsumerStatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  ConsumerState<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends ConsumerState<CreateAccountScreen> {
  bool _busy = false;

  Future<void> _done() async {
    await ref.read(sessionProvider.notifier).reload();
    retryEverything(ref);
    showBookToast(tr('Ton compte est créé : ton livre est gardé, tu peux inviter ta famille.'));
    if (mounted) context.go(Routes.home);
  }

  Future<void> _google({String? idToken}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final config = await ref.read(configProvider.future);
      await ref.read(apiProvider).upgradeDemoWithGoogle(config.googleWebClientId, idToken: idToken);
      await _done();
    } on GoogleHasBook catch (e) {
      if (!mounted) return;
      final open = await showBookConfirm(
        context,
        title: tr('Ce compte Google a déjà un livre'),
        message: tr('On ne peut pas y verser ton livre d\'essai. Ouvrir le livre de ce compte Google ? Ton livre d\'essai sera alors abandonné.'),
        confirmLabel: tr('Ouvrir ce livre'),
        destructive: true,
      );
      if (!open) return;
      await ref.read(sessionProvider.notifier).signInWithGoogle(idToken: e.idToken);
      await ref.read(sessionProvider.notifier).reload();
      retryEverything(ref);
      if (mounted) context.go(Routes.home);
    } on ApiException catch (e) {
      if (!e.isCancelled) showBookToast(e.userMessage, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BookPage(
        backLabel: tr('Créer mon compte'),
        children: [
          Text(tr('Garder mon livre'), textAlign: TextAlign.center, style: BookText.display(size: 28)),
          const SizedBox(height: 8),
          Text(
            tr('Avec un compte, tu gardes tout ce que tu as écrit, tu retrouves ton livre sur tous tes appareils, et tu peux créer ta famille, inviter tes proches, ajouter des photos et ta voix.'),
            textAlign: TextAlign.center,
            style: BookText.body(size: 15.5),
          ),
          const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 16, horizontal: 60)),
          Center(
            child: _busy
                ? const SizedBox(height: 44, child: Center(child: CircularProgressIndicator()))
                : kIsWeb
                    ? GoogleWebButton(
                        clientId: defaultGoogleWebClientId,
                        onToken: (token) => _google(idToken: token),
                        onError: (_) => showBookToast(tr('La connexion Google n\'a pas abouti.'), error: true),
                      )
                    : FilledButton.icon(
                        onPressed: _google,
                        icon: const Icon(Icons.login_rounded),
                        label: Text(tr('Continuer avec Google')),
                      ),
          ),
          OrnamentDivider(label: tr('ou avec ton e-mail'), padding: EdgeInsets.only(top: 18, bottom: 10)),
          EmailAuthPanel(purpose: EmailAuthPurpose.upgradeDemo, onDone: _done),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

/// Fonction réservée aux comptes : en mode démo, on explique et on propose de créer son compte.
/// Renvoie vrai si l'action peut continuer (vrai compte).
Future<bool> requireAccount(BuildContext context, WidgetRef ref, String what) async {
  if (!ref.read(isDemoProvider)) return true;
  final create = await showBookConfirm(
    context,
    title: tr('Mode démo'),
    message: tr('{0} demande un compte. Crée-le en un instant (Google ou e-mail) : tu gardes tout ton livre.', [what]),
    confirmLabel: tr('Créer mon compte'),
  );
  if (create && context.mounted) context.push(Routes.createAccount);
  return false;
}
