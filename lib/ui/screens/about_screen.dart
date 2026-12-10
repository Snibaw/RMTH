import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_info.dart';
import '../../core/theme/book_theme.dart';
import '../../data/rmth_api.dart' show RmthApi;
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';
import 'settings_screen.dart' show sendFeedback;

/// Adresse publique de la politique de confidentialité (demandée par le Play Store et par Google),
/// sur le site web (source unique : web/confidentialite/index.html).
const privacyPolicyUrl = '${RmthApi.siteUrl}/confidentialite';

/// « À propos » : confidentialité, conditions d'utilisation et contact.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget title(String text) => Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 6),
          child: Text(text, style: BookText.heading(size: 19)),
        );
    Widget para(String text) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(text, style: BookText.prose(size: 16, color: BookColors.ink)),
        );

    return Scaffold(
      body: BookPage(
        backLabel: 'À propos',
        children: [
          Center(child: Image.asset('assets/images/logo.png', height: 110, semanticLabel: 'Arbre de famille')),
          const SizedBox(height: 8),
          Center(child: Text('Raconte Moi Ton Histoire', style: BookText.display(size: 26))),
          Center(child: Text('Version $appVersion', style: BookText.caption(size: 14))),
          const SizedBox(height: 6),
          para('Un livre de souvenirs à écrire en famille : chacun raconte sa vie, page après page, '
              'et ses proches la lisent.'),

          const OrnamentDivider(label: 'Confidentialité', padding: EdgeInsets.only(top: 16, bottom: 4)),
          title('Ce que l\'app garde'),
          para('Ton prénom, ton nom et l\'adresse de ton compte (Google ou e-mail ; aucune en mode démo) ; tes pages, tes photos, tes enregistrements '
              'de voix, tes petits mots et réactions ; les familles dont tu fais partie. Si l\'app plante, '
              'un rapport technique (l\'erreur, la version de l\'app et du téléphone) est envoyé, sans le contenu de tes pages.'),
          title('Qui peut lire tes pages'),
          para('Seulement toi et les membres des familles que tu as rejointes, selon ce que tu choisis pour chaque page '
              '(toutes mes familles, ou seulement moi). '
              'Rien n\'est public, rien n\'est vendu, il n\'y a pas de publicité.'),
          title('Où sont les données'),
          para('Sur les serveurs de Supabase (base de données et fichiers), accessibles uniquement par l\'app avec ton compte. '
              'La connexion passe par Google ou par ton e-mail ; Google ne reçoit pas le contenu de ton livre.'),
          title('Tes droits'),
          para('Dans Réglages, tu peux effacer tes pages ou supprimer ton compte : tout ce qu\'il contient est alors effacé. '
              'Pour obtenir une copie de tes données, ou pour toute question, écris-nous (ci-dessous).'),

          const OrnamentDivider(label: 'Conditions d\'utilisation', padding: EdgeInsets.only(top: 16, bottom: 4)),
          para('L\'app est offerte pour garder les souvenirs d\'une famille. Tu restes propriétaire de ce que tu écris, '
              'enregistres et photographies ; tu n\'y mets que ce que tu as le droit de partager.'),
          para('Les petits mots blessants peuvent être signalés : ils disparaissent pour toi et sont examinés, puis retirés si besoin.'),
          para('Le service est fourni tel quel, sans garantie : pense à télécharger tes données de temps en temps.'),

          const OrnamentDivider(label: 'Contact', padding: EdgeInsets.only(top: 16, bottom: 8)),
          Center(
            child: FilledButton.icon(
              onPressed: () => sendFeedback(context, ref),
              icon: const Icon(Icons.mail_outline_rounded),
              label: const Text('Écrire à l\'équipe'),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: SelectableText(
              'ou par e-mail : snibawdev@gmail.com',
              textAlign: TextAlign.center,
              style: BookText.caption(size: 13),
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: SelectableText(
              'Politique de confidentialité en ligne :\n$privacyPolicyUrl',
              textAlign: TextAlign.center,
              style: BookText.caption(size: 13),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}
