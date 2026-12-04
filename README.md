# Raconte-moi ton histoire

**Un livre de souvenirs familiaux, écrit à plusieurs mains.** Application mobile Flutter (Android).

Chaque jour, l'application propose une question (« Quel est ton tout premier souvenir d'enfance ? », « À quoi ressemblait la maison où tu as grandi ? »…). Chaque membre de la famille y répond, et les réponses forment petit à petit un livre commun, rangé par chapitres de vie : Enfance, Adolescence, etc. Le but est de transmettre les histoires de famille avant qu'elles ne se perdent.

> **Projet test.** C'est ma première utilisation de Claude (Anthropic) comme assistant de développement. J'ai réécrit en Flutter / Dart une première version de l'application que j'avais faite sous Unity (C#), pour me former à cette stack.

## Fonctionnalités

- **Sommaire et chapitres** : progression par chapitre, pages numérotées, page déjà écrite marquée d'un sceau de cire.
- **Souvenir du jour** : une question non encore écrite, différente chaque jour.
- **Lecture et écriture** : lecture des réponses de la famille (avec lettrines), écriture sur papier réglé, modification et suppression de sa page.
- **Archives** : recherche plein texte sur les souvenirs, les questions et les auteurs, sans tenir compte des accents.
- **Familles** : les familles apparaissent comme des livres sur une étagère. On peut créer une famille, inviter quelqu'un par son numéro de lecteur, accepter ou refuser une invitation, retirer un membre ou quitter la famille.
- **Profil (ex-libris)** : statistiques, derniers souvenirs, changement de nom.
- **Hors ligne** : une popup s'affiche quand l'API n'est pas joignable, avec un bouton pour réessayer.

L'interface reprend le vocabulaire visuel d'un livre ancien : papier crème légèrement texturé, ombre de reliure, marque-pages en soie pour la navigation, transitions en « page tournée », sommaire avec points de conduite.

## Stack technique

| Besoin | Choix |
|---|---|
| UI | Flutter 3 / Dart 3, Material 3 avec un thème personnalisé |
| État | Riverpod (`FutureProvider`, `AsyncNotifier`) |
| Navigation | go_router (`StatefulShellRoute`, une pile par onglet) |
| Réseau | Dio, client REST qui gère l'enveloppe `{success, message, user_message}` |
| Persistance locale | shared_preferences (identifiant du lecteur) |
| Typographie | Cormorant Garamond et EB Garamond (google_fonts) |
| Tests | flutter_test (logique métier et formatage) |

## Architecture

```
lib/
├── core/
│   ├── api/         Client HTTP, erreurs typées (réseau / serveur / refus métier)
│   ├── router/      Routes, navigation par onglet, transition « page tournée »
│   ├── theme/       Couleurs, typographies, thème Material
│   └── utils/       Dates en français, chiffres romains, couleurs hexadécimales
├── data/
│   ├── models/      Modèles et désérialisation JSON
│   ├── rmth_api.dart  Endpoints de l'API
│   └── library.dart   Agrégat métier : pages, progression, question du jour, recherche
├── state/           Providers Riverpod et actions (écriture, familles, invitations)
└── ui/
    ├── widgets/     Papier, marque-pages, sceaux, lettrines, dialogues…
    └── screens/     Accueil, Chapitre, Question, Écriture, Archives, Familles, Profil
```

Toutes les règles métier sont regroupées dans `Library`, une classe pure Dart qui se teste sans interface. Les écrans ne font qu'afficher son contenu.

## Lancer le projet

```bash
flutter pub get
flutter run
```

Pour se connecter en tant qu'un lecteur existant (débogage) :

```bash
flutter run --dart-define=RMTH_USER_ID=12
```

Pour lancer les tests :

```bash
flutter test
```

## Feuille de route

- Authentification et API propre (l'API actuelle, écrite par un proche, identifie le lecteur par son seul identifiant)
- Version web
- Mode hors ligne avec cache local
- Rappels quotidiens (notifications)
- Publication sur le Play Store

## Auteur

Romain Perrier, ingénieur logiciel full stack.
