# Supabase

Back-end de l'app : base Postgres, authentification et API (PostgREST) hébergées par Supabase.

- `migrations/` : le schéma, en SQL. Toute modification passe par un **nouveau** fichier de migration ;
  un push sur `main` l'applique au projet (Action « Supabase - appliquer le schéma »).
- `scripts/import_catalogue.py` : recopie chapitres et questions depuis l'ancienne API
  (Action « Supabase - importer le catalogue », à lancer à la main).
- Action « Supabase - ping quotidien » : évite la mise en pause de l'offre gratuite.

## Modèle

| Table | Contenu | Accès depuis l'app |
|---|---|---|
| `categories`, `questions` | le catalogue | lecture pour tous |
| `profiles` | prénom, nom, code lecteur (6 caractères) | le sien, ceux de ses familles et des personnes qui l'invitent ; on ne modifie que son prénom et son nom |
| `answers` | une page par question et par lecteur | lecture des siennes et de celles de ses familles ; écriture des siennes (upsert sur `user_id, question_id`) |
| `families`, `family_members`, `invitations` | familles et invitations en attente | lecture seule ; écriture par les fonctions ci-dessous |

Fonctions (RPC) : `create_family(p_name)`, `invite_to_family(p_family_id, p_reader_code)`,
`accept_invitation(p_invitation_id)`, `decline_invitation(p_invitation_id)`, `leave_family(p_family_id)`,
`remove_member(p_family_id, p_user_id)`.

Depuis la migration `20261206190000_nouvelles_fonctions.sql` : pages personnalisées (visibilité,
capsules, destinataire, année/lieu, mentions), corbeille, versions, brouillons serveur, réactions,
notes, signalements, photos et voix (bucket privé `media`, dossier `<uid>/`), questions sur mesure,
rôles de famille, codes de famille, livres de proches (`create_managed_book`), liens de lecture
(`public_book`, lisible sans compte), packs, configuration distante (`app_config`), avis,
fil d'activité (`my_activity`), suppression du compte, ménage nocturne (pg_cron) et
statistiques (schéma `stats`, à lire dans l'éditeur SQL de Supabase).

Authentification : connexion anonyme au premier lancement (un profil est créé automatiquement),
puis connexion Google facultative pour sauvegarder et retrouver son livre sur un autre téléphone.

Fonction `functions/plume` : assistant d'écriture (relances, mise au propre) avec Claude.
Elle ne sert que si `app_config.features.ai` vaut `true` et que le secret `ANTHROPIC_API_KEY` existe.

Pages web publiques (`docs/`, GitHub Pages) : `lire.html#JETON` (lien de lecture) et
`rejoindre.html#CODE` (ouvre l'app sur l'écran « Rejoindre une famille »).

**Attention (offre gratuite)** : aucune sauvegarde automatique de la base, et 1 Go de stockage
pour les photos et les voix, sans limite dans l'app pour l'instant.

## Secrets GitHub nécessaires

- `SUPABASE_ACCESS_TOKEN` : jeton personnel (supabase.com › Account › Access Tokens)
- `SUPABASE_DB_PASSWORD` : mot de passe de la base
- facultatifs : `GOOGLE_WEB_CLIENT_ID` et `GOOGLE_WEB_CLIENT_SECRET` (connexion Google),
  `ANTHROPIC_API_KEY` (assistant d'écriture)
