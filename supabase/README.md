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

Authentification : connexion anonyme au premier lancement (un profil est créé automatiquement),
puis e-mail facultatif (lien magique) pour retrouver son livre sur un autre téléphone.

## Secrets GitHub nécessaires

- `SUPABASE_ACCESS_TOKEN` : jeton personnel (supabase.com › Account › Access Tokens)
- `SUPABASE_DB_PASSWORD` : mot de passe de la base
