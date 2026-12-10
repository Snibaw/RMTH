import 'package:cloudflare_turnstile/cloudflare_turnstile.dart';
import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';

/// Hôte déclaré dans le widget Turnstile (Cloudflare) : sur Android, la vérification est chargée
/// comme si elle venait du site, sinon Cloudflare la refuse.
const _turnstileHost = 'https://rmth.pages.dev/';

/// Petite vérification anti-robot (Cloudflare Turnstile) avant une inscription, le mode démo ou
/// une connexion par mot de passe. Renvoie le jeton, '' si le serveur n'en demande pas
/// (clé absente), ou null si le lecteur a fermé la fenêtre.
Future<String?> askCaptcha(BuildContext context, String siteKey) async {
  if (siteKey.isEmpty) return '';
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Petite vérification', style: BookText.display(size: 24)),
      content: SizedBox(
        width: 300,
        height: 110,
        child: Column(
          children: [
            Text('On vérifie que tu n\'es pas un robot…', style: BookText.caption(size: 14)),
            const SizedBox(height: 10),
            CloudflareTurnstile(
              siteKey: siteKey,
              baseUrl: _turnstileHost,
              options: TurnstileOptions(language: 'fr', theme: TurnstileTheme.light),
              onTokenReceived: (token) {
                if (Navigator.of(dialogContext).canPop()) Navigator.of(dialogContext).pop(token);
              },
              onError: (error) {
                if (Navigator.of(dialogContext).canPop()) Navigator.of(dialogContext).pop();
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Annuler')),
      ],
    ),
  );
}
