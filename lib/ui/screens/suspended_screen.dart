import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_exception.dart';
import '../../core/router/app_router.dart';
import '../../core/router/routes.dart';
import '../../core/theme/book_theme.dart';
import '../../state/providers.dart';
import '../widgets/paper.dart';
import '../../core/i18n/i18n.dart';

/// Ce que voit un compte banni : plus rien d'autre (le serveur refuse toutes ses requêtes).
class SuspendedScreen extends ConsumerWidget {
  const SuspendedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: BookColors.paper,
      body: PaperBackground(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline_rounded, size: 56, color: BookColors.seal),
                  const SizedBox(height: 18),
                  Text(tr('Ton accès a été suspendu'), textAlign: TextAlign.center, style: BookText.heading(size: 24)),
                  const SizedBox(height: 10),
                  Text(
                    tr('Ce compte ne peut plus utiliser Raconte Moi Ton Histoire. Si tu penses que c\'est une erreur, écris à snibawdev@gmail.com.'),
                    textAlign: TextAlign.center,
                    style: BookText.body(size: 16, color: BookColors.inkSoft),
                  ),
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: () async {
                      try {
                        await ref.read(sessionProvider.notifier).signOut();
                      } catch (_) {}
                      accountBanned.value = false;
                      appRouter.go(Routes.welcome);
                    },
                    child: Text(tr('Changer de compte')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
