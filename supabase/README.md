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
rôles de famille, codes de famille, livres de proches (`create_managed_book`), packs, configuration distante (`app_config`), avis,
fil d'activité (`my_activity`), suppression du compte, ménage nocturne (pg_cron) et
statistiques (schéma `stats`, à lire dans l'éditeur SQL de Supabase).

Authentification : connexion anonyme au premier lancement (un profil est créé automatiquement),
puis connexion Google facultative pour sauvegarder et retrouver son livre sur un autre téléphone.

Depuis la migration `20261207100000_retours_du_7_decembre.sql` : photo de profil (`profiles.avatar_path`),
« je ne suis pas concerné » (`skipped_questions` : la question compte comme faite pour le lecteur, mais
aucune page n'est créée, donc elle reste non répondue dans `stats` ; vue `stats.questions_pas_concerne`).
Quand le créateur quitte une famille (ou supprime son compte), elle passe à un administrateur, sinon au
membre avec compte le plus ancien ; s'il ne reste que des livres de proches, la famille est effacée avec eux.
Les packs et le profil de questions (`traits`) ne sont plus utilisés par l'app : tout le monde a toutes les questions.

Rien n'est lisible sans compte : pas de lien de lecture public ni d'assistant IA (retirés le 2026-12-06).

**Sauvegarde** : l'offre gratuite n'en fait aucune, d'où l'Action « Supabase - sauvegarde hebdomadaire »
(chaque dimanche, archive chiffrée `sauvegarde.tar.gz.age` gardée 90 jours dans l'onglet Actions, voir plus bas).

**Attention (offre gratuite)** : 1 Go de stockage pour les photos et les voix (quota par livre ci-dessous).

## Quota photos et voix

Chaque livre a droit à `media_quota_mb` Mo (table `app_config`, 10 depuis le 2026-12-08 ; à changer
par une migration). Avant d'envoyer, l'app appelle `request_media_space` : au-delà de la limite, le
compte est suspendu 24 heures et une alerte apparaît dans Réglages › Signalements. **Débloquer** ajoute
une tranche de `media_quota_mb` Mo à ce livre. Storage refuse de toute façon un envoi au-delà de la
limite, et tout fichier de plus de 10 Mo ou d'un autre type que JPEG / AAC. L'administrateur n'a pas
de limite. Plus d'e-mail ni de Resend.

## Secrets GitHub nécessaires

- `SUPABASE_ACCESS_TOKEN` : jeton personnel (supabase.com › Account › Access Tokens)
- `SUPABASE_DB_PASSWORD` : mot de passe de la base
- facultatifs : `GOOGLE_WEB_CLIENT_ID` et `GOOGLE_WEB_CLIENT_SECRET` (connexion Google)

## Sauvegardes

Chaque dimanche (et à la demande), l'Action « Supabase - sauvegarde hebdomadaire » produit un artefact
`sauvegarde-AAAA-MM-JJ` (onglet **Actions** › le run › **Artifacts**), gardé 90 jours. Dedans,
`sauvegarde.tar.gz.age`, chiffré avec [age](https://github.com/FiloSottile/age) pour une clé publique
(écrite dans le workflow). Le dépôt est public : seule la **clé privée** `cle-sauvegarde-age.txt`, gardée hors
de GitHub, peut l'ouvrir. Sans elle, les sauvegardes sont perdues.

Ouvrir une sauvegarde (Windows : `winget install FiloSottile.age`) :

```
age -d -i cle-sauvegarde-age.txt sauvegarde.tar.gz.age > sauvegarde.tar.gz
tar -xzf sauvegarde.tar.gz
```

Dedans :

- `base/1_roles.sql`, `base/2_schema.sql`, `base/3_donnees.sql` : la base complète (comptes compris) ;
- `fichiers/media/...` : photos et voix.

Restauration (dans un projet Supabase vide) :

```
psql "$URL_DE_LA_BASE" --single-transaction -v ON_ERROR_STOP=1 \
  -f base/1_roles.sql -f base/2_schema.sql -c 'SET session_replication_role = replica' -f base/3_donnees.sql
```

puis renvoyer les fichiers de `fichiers/` dans le bucket `media` avec les mêmes chemins.
