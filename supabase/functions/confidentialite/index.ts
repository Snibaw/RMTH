// Politique de confidentialité, à une adresse publique (le dépôt GitHub est privé) :
// https://paqejdxlfjlnfszfxbem.supabase.co/functions/v1/confidentialite
// Supabase sert le HTML de ses fonctions en texte brut : la page est donc en texte simple.
// C'est la seule version de la politique : la modifier ici (et la date).

const TEXTE = `RACONTE MOI TON HISTOIRE : POLITIQUE DE CONFIDENTIALITÉ
Dernière mise à jour : 9 décembre 2026

Raconte Moi Ton Histoire est un livre de souvenirs que l'on écrit en famille. Cette page explique quelles données l'application garde, pourquoi, qui y a accès et comment les effacer.

RESPONSABLE
L'application est éditée et gérée par Romain, à titre personnel, pour sa famille et ses proches. Pour le joindre : Réglages › « Une idée, un souci ? » dans l'application.

DONNÉES GARDÉES
- Compte : prénom, nom et adresse e-mail du compte Google utilisé pour se connecter.
- Profil : photo de profil, date de naissance (si tu la donnes), date de ta dernière visite, ton code lecteur.
- Contenu du livre : pages écrites, enregistrements de voix, photos (avec leur légende et leur année ; la position GPS et les autres informations techniques des photos sont retirées avant l'envoi), petits mots, réactions, questions posées, liens de parenté indiqués, familles rejointes.
- Brouillons : gardés sur le téléphone et sur le serveur pour les retrouver sur un autre appareil.
- Sécurité : le nombre d'actions récentes de chaque compte (pour repérer un robot) et les suspensions éventuelles. Ces compteurs sont effacés au bout d'un jour.
- Rapports techniques : quand l'application plante, le type d'erreur, la version de l'application et le modèle du téléphone. Jamais le contenu des pages.
- Signalements et messages envoyés depuis « Une idée, un souci ? » : le texte envoyé, la version de l'application et le modèle du téléphone.

QUI Y A ACCÈS
- Les pages ne sont visibles que par leur auteur et par les membres des familles qu'il a rejointes, selon le réglage choisi pour chaque page (toutes ses familles, une seule, ou lui seul). Une capsule temporelle reste fermée jusqu'à sa date.
- Les membres de tes familles voient ton nom, ta photo de profil, ta date de naissance, ta date de dernière visite et ton code lecteur.
- On n'entre dans une famille que sur invitation d'un de ses membres. En acceptant, tes pages partagées avec « toutes mes familles » lui deviennent visibles.
- L'administrateur (Romain) voit les signalements, les messages envoyés, les rapports techniques, les alertes de sécurité et la place occupée sur le serveur. Il ne lit pas les pages des livres.
- Rien n'est public. Aucune donnée n'est vendue ni utilisée pour de la publicité.

HÉBERGEMENT ET PRESTATAIRES
- Supabase (base de données et fichiers), serveurs en Europe.
- Google : connexion avec le compte Google (Google ne reçoit pas le contenu du livre) ; les polices de caractères peuvent être téléchargées depuis Google au premier lancement ; Firebase Cloud Messaging (Google) transmet aux téléphones un signal vide pour les notifications : il ne contient ni texte ni nom, seulement l'identifiant technique du téléphone.
- GitHub : une sauvegarde chiffrée de la base et des fichiers est faite chaque nuit et gardée 90 jours.

DURÉE DE CONSERVATION
- Tout est gardé tant que le compte existe.
- Les pages mises à la corbeille sont effacées définitivement après 30 jours ; leurs photos et voix sont effacées du serveur dans les jours qui suivent.
- Un compte supprimé est effacé tout de suite du service ; ses données peuvent rester jusqu'à 90 jours dans les sauvegardes chiffrées, puis disparaissent.

MINEURS
Avant 15 ans, il faut l'accord d'un parent pour utiliser l'application.

TES DROITS
Depuis l'application (Réglages) :
- effacer toutes tes pages ;
- supprimer ton compte : le compte et tout son contenu (pages, photos, voix) sont effacés.
Pour obtenir une copie de tes données, les faire corriger, ou pour toute autre demande : Réglages › « Une idée, un souci ? ». Une réponse est donnée sous un mois.
Tu peux aussi saisir la CNIL (www.cnil.fr).
`;

Deno.serve(() =>
  new Response(TEXTE, {
    status: 200,
    headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "public, max-age=3600" },
  })
);
