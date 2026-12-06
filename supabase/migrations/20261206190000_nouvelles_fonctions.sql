-- Nouvelles fonctionnalités (rapport « ce que la nouvelle API rend possible »).
-- Les numéros (A1, B2…) renvoient aux idées du rapport.
-- Même règle que le schéma initial : RLS partout, écritures sensibles par fonctions SECURITY DEFINER.

-- ---------------------------------------------------------------------------
-- Tâches planifiées (pg_cron), si l'extension est disponible
-- ---------------------------------------------------------------------------

do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron with schema pg_catalog;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- G2 / E1 : configuration à distance et version du catalogue
-- ---------------------------------------------------------------------------

create table public.app_config (
  key text primary key,
  value jsonb not null,
  updated_at timestamptz not null default now()
);

insert into public.app_config (key, value) values
  ('message', 'null'::jsonb),             -- bandeau affiché dans l'app : {"text": "...", "level": "info"}
  ('min_version', '"0.0.0"'::jsonb),      -- en dessous : l'app demande une mise à jour
  ('google_web_client_id', '""'::jsonb),  -- identifiant OAuth « Application Web » (public)
  ('features', '{"ai": false, "paid": false}'::jsonb),
  ('catalog_version', to_jsonb(now()::text));

create function public.bump_catalog_version()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.app_config set value = to_jsonb(now()::text), updated_at = now() where key = 'catalog_version';
  return null;
end;
$$;

create trigger categories_bump_version after insert or update or delete on public.categories
  for each statement execute function public.bump_catalog_version();
create trigger questions_bump_version after insert or update or delete on public.questions
  for each statement execute function public.bump_catalog_version();

-- ---------------------------------------------------------------------------
-- E2 : packs thématiques ; E4 : étiquettes de questions
-- ---------------------------------------------------------------------------

create table public.packs (
  id bigint primary key,
  title text not null,
  description text not null default '',
  position integer not null default 0,
  premium boolean not null default false
);

alter table public.categories add column pack_id bigint references public.packs (id) on delete cascade;
alter table public.questions add column tags text[] not null default '{}';

-- ---------------------------------------------------------------------------
-- Profils : couverture, anniversaire, gardien, dernière visite, profil, livres gérés
-- ---------------------------------------------------------------------------

alter table public.profiles
  add column cover_path text check (char_length(cover_path) <= 200),
  add column cover_title text check (char_length(cover_title) <= 80),
  add column birthday date,
  add column guardian_id uuid references public.profiles (id) on delete set null,
  add column last_seen_at timestamptz not null default now(),
  add column traits text[] not null default '{}',
  add column managed_family_id bigint references public.families (id) on delete set null;

grant update (cover_path, cover_title, birthday, traits) on public.profiles to authenticated;

-- ---------------------------------------------------------------------------
-- Familles : rôles (B5)
-- ---------------------------------------------------------------------------

alter table public.family_members
  add column role text not null default 'member' check (role in ('admin', 'member', 'reader'));

-- ---------------------------------------------------------------------------
-- B1 / E3 : questions posées par la famille (ou par soi-même)
-- ---------------------------------------------------------------------------

create table public.custom_questions (
  id bigint generated always as identity primary key,
  asker_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  target_id uuid not null references public.profiles (id) on delete cascade,
  text text not null check (char_length(btrim(text)) between 3 and 300),
  created_at timestamptz not null default now()
);
create index custom_questions_target_idx on public.custom_questions (target_id);
create index custom_questions_asker_idx on public.custom_questions (asker_id);

-- ---------------------------------------------------------------------------
-- Pages : corbeille, confidentialité, capsule, date et lieu, mentions, questions de la famille
-- ---------------------------------------------------------------------------

alter table public.answers
  alter column question_id drop not null,
  add column custom_question_id bigint references public.custom_questions (id) on delete cascade,
  add column deleted_at timestamptz,                                    -- A5
  add column visibility text not null default 'families'
    check (visibility in ('families', 'family', 'private')),            -- B6
  add column family_id bigint references public.families (id) on delete set null,
  add column sealed_until timestamptz,                                  -- F2
  add column recipient_id uuid references public.profiles (id) on delete set null,
  add column memory_year smallint check (memory_year between 1850 and 2100),   -- C6
  add column memory_place text check (char_length(memory_place) <= 120),
  add column mentions uuid[] not null default '{}',                      -- C7
  add constraint answers_one_question check (num_nonnulls(question_id, custom_question_id) = 1),
  add constraint answers_user_custom_unique unique (user_id, custom_question_id);
create index answers_custom_question_idx on public.answers (custom_question_id);

-- ---------------------------------------------------------------------------
-- Aides aux règles d'accès
-- ---------------------------------------------------------------------------

-- Livre géré (B8) : un membre (non lecteur seul) de la famille qui gère ce profil peut y écrire.
create function public.can_write_for(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_user_id = (select auth.uid()) or exists (
    select 1
    from public.profiles p
    join public.family_members m on m.family_id = p.managed_family_id
    where p.id = p_user_id and m.user_id = (select auth.uid()) and m.role <> 'reader'
  );
$$;

-- Le lecteur courant est le gardien de p_user_id (A7).
create function public.is_guardian_of(p_user_id uuid, p_inactive_only boolean default false)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = p_user_id and p.guardian_id = (select auth.uid())
      and (not p_inactive_only or p.last_seen_at < now() - interval '1 year')
  );
$$;

-- Qui peut lire une page : son auteur (ou ceux qui gèrent ce livre), sa famille selon la
-- confidentialité choisie, le destinataire d'une capsule une fois la date passée, et le gardien.
create function public.can_read_answer(
  p_user_id uuid, p_visibility text, p_family_id bigint, p_deleted_at timestamptz,
  p_sealed_until timestamptz, p_recipient_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    public.can_write_for(p_user_id)
    or (
      p_deleted_at is null
      and (p_sealed_until is null or p_sealed_until <= now())
      and (
        (p_recipient_id is not null and p_recipient_id = (select auth.uid()))
        or (p_recipient_id is null and (
          (p_visibility = 'families' and public.shares_family_with(p_user_id))
          or (p_visibility = 'family' and public.is_family_member(p_family_id) and exists (
                select 1 from public.family_members m where m.family_id = p_family_id and m.user_id = p_user_id))
          or (p_visibility <> 'private' and public.is_guardian_of(p_user_id))
          or public.is_guardian_of(p_user_id, true)
        ))
      )
    );
$$;

create function public.can_read_answer_id(p_answer_id bigint)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select public.can_read_answer(a.user_id, a.visibility, a.family_id, a.deleted_at, a.sealed_until, a.recipient_id)
    from public.answers a where a.id = p_answer_id
  ), false);
$$;

create function public.owns_answer(p_answer_id bigint)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.answers a where a.id = p_answer_id and public.can_write_for(a.user_id));
$$;

-- Pour les capsules : savoir qu'une page scellée existe, sans voir son texte.
create function public.sealed_capsules()
returns table (answer_id bigint, author_id uuid, sealed_until timestamptz, question_id bigint, custom_question_id bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select a.id, a.user_id, a.sealed_until, a.question_id, a.custom_question_id
  from public.answers a
  where a.sealed_until > now() and a.deleted_at is null and a.user_id <> (select auth.uid())
    and (a.recipient_id = (select auth.uid())
         or (a.recipient_id is null and a.visibility = 'families' and public.shares_family_with(a.user_id)));
$$;

-- ---------------------------------------------------------------------------
-- Règles des pages et des profils, revues
-- ---------------------------------------------------------------------------

drop policy "pages visibles" on public.answers;
drop policy "écrire ses pages" on public.answers;
drop policy "modifier ses pages" on public.answers;
drop policy "effacer ses pages" on public.answers;

create policy "pages visibles" on public.answers for select to authenticated
  using (public.can_read_answer(user_id, visibility, family_id, deleted_at, sealed_until, recipient_id));
create policy "écrire ses pages" on public.answers for insert to authenticated
  with check (
    public.can_write_for(user_id)
    and (custom_question_id is null or exists (
      select 1 from public.custom_questions c where c.id = custom_question_id and c.target_id = user_id))
  );
create policy "modifier ses pages" on public.answers for update to authenticated
  using (public.can_write_for(user_id))
  with check (public.can_write_for(user_id));
create policy "effacer ses pages" on public.answers for delete to authenticated
  using (public.can_write_for(user_id));

drop policy "profils visibles" on public.profiles;
create policy "profils visibles" on public.profiles for select to authenticated
  using (
    id = (select auth.uid())
    or public.shares_family_with(id)
    or public.has_invited_me(id)
    or guardian_id = (select auth.uid())
    or id = (select p.guardian_id from public.profiles p where p.id = (select auth.uid()))
  );

-- Livres gérés : leurs éditeurs modifient aussi leur nom et leur couverture.
drop policy "modifier son profil" on public.profiles;
create policy "modifier son profil" on public.profiles for update to authenticated
  using (public.can_write_for(id))
  with check (public.can_write_for(id));

alter table public.custom_questions enable row level security;
revoke all on public.custom_questions from anon, authenticated;
grant select, insert, delete on public.custom_questions to authenticated;
create policy "questions visibles" on public.custom_questions for select to authenticated
  using (asker_id = (select auth.uid()) or public.can_write_for(target_id) or public.shares_family_with(target_id));
create policy "poser une question" on public.custom_questions for insert to authenticated
  with check (asker_id = (select auth.uid()) and (public.can_write_for(target_id) or public.shares_family_with(target_id)));
create policy "retirer une question" on public.custom_questions for delete to authenticated
  using (asker_id = (select auth.uid()) or public.can_write_for(target_id));

-- ---------------------------------------------------------------------------
-- A3 : brouillons sur le serveur
-- ---------------------------------------------------------------------------

create table public.drafts (
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  question_key bigint not null, -- id de la question, ou moins l'id d'une question de la famille
  text text not null check (char_length(text) <= 50000),
  updated_at timestamptz not null default now(),
  primary key (user_id, question_key)
);
alter table public.drafts enable row level security;
revoke all on public.drafts from anon, authenticated;
grant select, insert, update, delete on public.drafts to authenticated;
create policy "mes brouillons" on public.drafts for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- A4 : historique des versions d'une page (10 dernières)
-- ---------------------------------------------------------------------------

create table public.answer_versions (
  id bigint generated always as identity primary key,
  answer_id bigint not null references public.answers (id) on delete cascade,
  text text not null,
  created_at timestamptz not null default now()
);
create index answer_versions_answer_idx on public.answer_versions (answer_id);
alter table public.answer_versions enable row level security;
revoke all on public.answer_versions from anon, authenticated;
grant select on public.answer_versions to authenticated;
create policy "versions de mes pages" on public.answer_versions for select to authenticated
  using (public.owns_answer(answer_id));

create function public.keep_answer_version()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.text is distinct from new.text then
    insert into public.answer_versions (answer_id, text, created_at) values (old.id, old.text, old.updated_at);
    delete from public.answer_versions v
    where v.answer_id = old.id
      and v.id not in (select v2.id from public.answer_versions v2 where v2.answer_id = old.id order by v2.id desc limit 10);
  end if;
  return new;
end;
$$;

create trigger answers_keep_version before update on public.answers
  for each row execute function public.keep_answer_version();

-- ---------------------------------------------------------------------------
-- B2 : réactions ; B3 / B7 : petits mots et « ma version » ; G4 : signalements
-- ---------------------------------------------------------------------------

create table public.reactions (
  answer_id bigint not null references public.answers (id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('coeur', 'rire', 'larme', 'merci', 'bravo')),
  created_at timestamptz not null default now(),
  primary key (answer_id, user_id)
);
alter table public.reactions enable row level security;
revoke all on public.reactions from anon, authenticated;
grant select, insert, update, delete on public.reactions to authenticated;
create policy "réactions visibles" on public.reactions for select to authenticated
  using (public.can_read_answer_id(answer_id));
create policy "réagir" on public.reactions for insert to authenticated
  with check (user_id = (select auth.uid()) and public.can_read_answer_id(answer_id));
create policy "changer sa réaction" on public.reactions for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "retirer sa réaction" on public.reactions for delete to authenticated
  using (user_id = (select auth.uid()));

create table public.comments (
  id bigint generated always as identity primary key,
  answer_id bigint not null references public.answers (id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  text text not null check (char_length(btrim(text)) between 1 and 20000),
  is_version boolean not null default false,
  created_at timestamptz not null default now()
);
create index comments_answer_idx on public.comments (answer_id);
alter table public.comments enable row level security;
revoke all on public.comments from anon, authenticated;
grant select, insert, delete on public.comments to authenticated;
create policy "mots visibles" on public.comments for select to authenticated
  using (public.can_read_answer_id(answer_id));
create policy "écrire un mot" on public.comments for insert to authenticated
  with check (user_id = (select auth.uid()) and public.can_read_answer_id(answer_id));
create policy "retirer un mot" on public.comments for delete to authenticated
  using (user_id = (select auth.uid()) or public.owns_answer(answer_id));

create table public.reports (
  id bigint generated always as identity primary key,
  reporter_id uuid default auth.uid() references public.profiles (id) on delete set null,
  comment_id bigint references public.comments (id) on delete set null,
  answer_id bigint references public.answers (id) on delete set null,
  reported_text text,
  reason text check (char_length(reason) <= 1000),
  created_at timestamptz not null default now()
);
alter table public.reports enable row level security;
revoke all on public.reports from anon, authenticated;
grant insert on public.reports to authenticated;
create policy "signaler" on public.reports for insert to authenticated
  with check (reporter_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- C1 / C2 : photos et enregistrements ; stockage des fichiers
-- ---------------------------------------------------------------------------

create table public.media (
  id uuid primary key default gen_random_uuid(),
  answer_id bigint not null references public.answers (id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('photo', 'audio')),
  path text not null check (char_length(path) <= 300),
  duration_ms integer,
  position integer not null default 0,
  created_at timestamptz not null default now()
);
create index media_answer_idx on public.media (answer_id);
alter table public.media enable row level security;
revoke all on public.media from anon, authenticated;
grant select, insert, delete on public.media to authenticated;
create policy "fichiers visibles" on public.media for select to authenticated
  using (public.can_read_answer_id(answer_id));
create policy "ajouter un fichier" on public.media for insert to authenticated
  with check (public.owns_answer(answer_id));
create policy "retirer un fichier" on public.media for delete to authenticated
  using (public.owns_answer(answer_id));

insert into storage.buckets (id, name, public) values ('media', 'media', false)
on conflict (id) do nothing;

-- Chemins : <id du livre>/<fichier>. On écrit dans les livres qu'on peut écrire ;
-- on lit ceux de sa famille, des livres qu'on garde, et les siens.
create function public.can_read_folder(p_folder text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  owner_id uuid;
begin
  begin
    owner_id := p_folder::uuid;
  exception when others then
    return false;
  end;
  return public.can_write_for(owner_id) or public.shares_family_with(owner_id) or public.is_guardian_of(owner_id);
end;
$$;

create function public.can_write_folder(p_folder text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  return public.can_write_for(p_folder::uuid);
exception when others then
  return false;
end;
$$;

create policy "rmth lire les fichiers" on storage.objects for select to authenticated
  using (bucket_id = 'media' and public.can_read_folder((storage.foldername(name))[1]));
create policy "rmth envoyer des fichiers" on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and public.can_write_folder((storage.foldername(name))[1]));
create policy "rmth remplacer des fichiers" on storage.objects for update to authenticated
  using (bucket_id = 'media' and public.can_write_folder((storage.foldername(name))[1]));
create policy "rmth effacer des fichiers" on storage.objects for delete to authenticated
  using (bucket_id = 'media' and public.can_write_folder((storage.foldername(name))[1]));

-- ---------------------------------------------------------------------------
-- G3 : avis et bugs
-- ---------------------------------------------------------------------------

create table public.feedback (
  id bigint generated always as identity primary key,
  user_id uuid default auth.uid() references public.profiles (id) on delete set null,
  message text not null check (char_length(btrim(message)) between 1 and 5000),
  app_version text,
  device text,
  created_at timestamptz not null default now()
);
alter table public.feedback enable row level security;
revoke all on public.feedback from anon, authenticated;
grant insert on public.feedback to authenticated;
create policy "donner son avis" on public.feedback for insert to authenticated
  with check (user_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- B4 : rejoindre une famille avec un code
-- ---------------------------------------------------------------------------

create table public.family_codes (
  code text primary key,
  family_id bigint not null references public.families (id) on delete cascade,
  created_by uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '30 days'
);
alter table public.family_codes enable row level security;
revoke all on public.family_codes from anon, authenticated;
grant select on public.family_codes to authenticated;
create policy "codes de mes familles" on public.family_codes for select to authenticated
  using (public.is_family_member(family_id));

-- ---------------------------------------------------------------------------
-- F1 : liens de lecture sans l'app
-- ---------------------------------------------------------------------------

create table public.share_links (
  token text primary key default replace(gen_random_uuid()::text, '-', ''),
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  answer_id bigint references public.answers (id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz
);
alter table public.share_links enable row level security;
revoke all on public.share_links from anon, authenticated;
grant select, insert, delete on public.share_links to authenticated;
create policy "mes liens" on public.share_links for all to authenticated
  using (public.can_write_for(user_id)) with check (public.can_write_for(user_id));

-- ---------------------------------------------------------------------------
-- E2 / F5 : packs choisis et droits achetés
-- ---------------------------------------------------------------------------

create table public.user_packs (
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  pack_id bigint not null references public.packs (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, pack_id)
);
alter table public.user_packs enable row level security;
revoke all on public.user_packs from anon, authenticated;
grant select, insert, delete on public.user_packs to authenticated;
create policy "mes packs" on public.user_packs for all to authenticated
  using (public.can_write_for(user_id)) with check (public.can_write_for(user_id));

create table public.entitlements (
  user_id uuid not null references public.profiles (id) on delete cascade,
  product text not null,
  created_at timestamptz not null default now(),
  primary key (user_id, product)
);
alter table public.entitlements enable row level security;
revoke all on public.entitlements from anon, authenticated;
grant select on public.entitlements to authenticated;
create policy "mes droits" on public.entitlements for select to authenticated
  using (user_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- B9 : liens de parenté
-- ---------------------------------------------------------------------------

create table public.relations (
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  related_id uuid not null references public.profiles (id) on delete cascade,
  relation text not null check (char_length(btrim(relation)) between 1 and 40),
  primary key (user_id, related_id)
);
alter table public.relations enable row level security;
revoke all on public.relations from anon, authenticated;
grant select, insert, update, delete on public.relations to authenticated;
create policy "parentés visibles" on public.relations for select to authenticated
  using (user_id = (select auth.uid()) or related_id = (select auth.uid()) or public.shares_family_with(user_id));
create policy "mes parentés" on public.relations for insert to authenticated
  with check (user_id = (select auth.uid()) and public.shares_family_with(related_id));
create policy "changer mes parentés" on public.relations for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "retirer mes parentés" on public.relations for delete to authenticated
  using (user_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- Catalogue : packs lisibles par tous
-- ---------------------------------------------------------------------------

alter table public.app_config enable row level security;
alter table public.packs enable row level security;
revoke all on public.app_config, public.packs from anon, authenticated;
grant select on public.app_config, public.packs to anon, authenticated;
create policy "configuration lisible" on public.app_config for select to anon, authenticated using (true);
create policy "packs lisibles" on public.packs for select to anon, authenticated using (true);

-- ---------------------------------------------------------------------------
-- Fonctions (RPC)
-- ---------------------------------------------------------------------------

-- Rôle dans une famille ('owner' pour le créateur), null si l'on n'en fait pas partie.
create function public.my_role_in(p_family_id bigint)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when f.owner_id = (select auth.uid()) then 'owner' else m.role end
  from public.family_members m
  join public.families f on f.id = m.family_id
  where m.family_id = p_family_id and m.user_id = (select auth.uid());
$$;

-- Inviter : tous les membres sauf les lecteurs seuls (remplace la version initiale).
create or replace function public.invite_to_family(p_family_id bigint, p_reader_code text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  target uuid;
begin
  if coalesce(public.my_role_in(p_family_id), 'reader') = 'reader' then
    raise exception 'Tu ne peux pas inviter dans cette famille' using errcode = '42501';
  end if;
  select p.id into target from public.profiles p
  where p.reader_code = upper(replace(btrim(p_reader_code), ' ', ''));
  if target is null then
    raise exception 'Aucun lecteur avec ce code' using errcode = 'P0002';
  end if;
  if target = me or exists (
    select 1 from public.family_members m where m.family_id = p_family_id and m.user_id = target
  ) then
    raise exception 'Ce lecteur fait déjà partie de la famille' using errcode = '23505';
  end if;
  insert into public.invitations (family_id, inviter_id, invitee_id)
  values (p_family_id, me, target)
  on conflict (family_id, invitee_id) do nothing;
end;
$$;

-- Retirer un membre : le créateur ou un administrateur ; jamais le créateur.
create or replace function public.remove_member(p_family_id bigint, p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if coalesce(public.my_role_in(p_family_id), '') not in ('owner', 'admin') then
    raise exception 'Seuls le créateur et les administrateurs peuvent retirer un membre' using errcode = '42501';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'Pour partir, quittez la famille' using errcode = '22023';
  end if;
  if exists (select 1 from public.families f where f.id = p_family_id and f.owner_id = p_user_id) then
    raise exception 'On ne peut pas retirer le créateur de la famille' using errcode = '42501';
  end if;
  delete from public.family_members m where m.family_id = p_family_id and m.user_id = p_user_id;
  if not found then raise exception 'Ce lecteur ne fait pas partie de la famille' using errcode = 'P0002'; end if;
end;
$$;

create function public.set_member_role(p_family_id bigint, p_user_id uuid, p_role text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if coalesce(public.my_role_in(p_family_id), '') not in ('owner', 'admin') then
    raise exception 'Seuls le créateur et les administrateurs changent les rôles' using errcode = '42501';
  end if;
  if p_role not in ('admin', 'member', 'reader') then
    raise exception 'Rôle inconnu' using errcode = '22023';
  end if;
  update public.family_members m set role = p_role where m.family_id = p_family_id and m.user_id = p_user_id;
  if not found then raise exception 'Ce lecteur ne fait pas partie de la famille' using errcode = 'P0002'; end if;
end;
$$;

-- Code de famille (B4) : le même tant qu'il est valable.
create function public.family_code(p_family_id bigint)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  result text;
begin
  if coalesce(public.my_role_in(p_family_id), 'reader') = 'reader' then
    raise exception 'Tu ne peux pas inviter dans cette famille' using errcode = '42501';
  end if;
  select c.code into result from public.family_codes c
  where c.family_id = p_family_id and c.expires_at > now() + interval '1 day'
  order by c.expires_at desc limit 1;
  if result is not null then return result; end if;
  loop
    result := '';
    for i in 1..8 loop
      result := result || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from public.family_codes c where c.code = result);
  end loop;
  insert into public.family_codes (code, family_id, created_by) values (result, p_family_id, auth.uid());
  return result;
end;
$$;

create function public.join_family_with_code(p_code text)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  fid bigint;
begin
  if auth.uid() is null then raise exception 'Connexion requise' using errcode = '28000'; end if;
  select c.family_id into fid from public.family_codes c
  where c.code = upper(replace(btrim(p_code), ' ', '')) and c.expires_at > now();
  if fid is null then raise exception 'Ce code de famille n''existe pas ou n''est plus valable' using errcode = 'P0002'; end if;
  if public.is_family_member(fid) then
    raise exception 'Tu fais déjà partie de cette famille' using errcode = '23505';
  end if;
  insert into public.family_members (family_id, user_id) values (fid, auth.uid());
  delete from public.invitations i where i.family_id = fid and i.invitee_id = auth.uid();
  return fid;
end;
$$;

-- A7 : désigner son gardien (quelqu'un de ses familles), ou personne.
create function public.set_guardian(p_guardian_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_guardian_id is not null and (p_guardian_id = auth.uid() or not public.shares_family_with(p_guardian_id)) then
    raise exception 'Le gardien doit faire partie d''une de tes familles' using errcode = '22023';
  end if;
  update public.profiles p set guardian_id = p_guardian_id where p.id = auth.uid();
end;
$$;

-- Dernière visite (pour le gardien et le ménage des livres vides).
create function public.touch_me()
returns void
language sql
security definer
set search_path = ''
as $$
  update public.profiles p set last_seen_at = now() where p.id = (select auth.uid());
$$;

-- B8 : livre d'un proche (sans compte), rempli par la famille.
create function public.create_managed_book(p_family_id bigint, p_firstname text, p_lastname text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  new_id uuid := gen_random_uuid();
begin
  if coalesce(public.my_role_in(p_family_id), 'reader') = 'reader' then
    raise exception 'Tu ne peux pas ajouter de livre dans cette famille' using errcode = '42501';
  end if;
  if char_length(btrim(coalesce(p_firstname, ''))) = 0 then
    raise exception 'Il faut au moins un prénom' using errcode = '22023';
  end if;
  insert into auth.users (id, instance_id, aud, role, is_anonymous, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  values (new_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', true,
          '{"provider": "managed", "providers": []}'::jsonb, '{}'::jsonb, now(), now());
  update public.profiles p
  set firstname = left(btrim(p_firstname), 80), lastname = left(btrim(coalesce(p_lastname, '')), 80),
      managed_family_id = p_family_id
  where p.id = new_id;
  insert into public.family_members (family_id, user_id) values (p_family_id, new_id);
  return new_id;
end;
$$;

create function public.delete_managed_book(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  fid bigint;
begin
  select p.managed_family_id into fid from public.profiles p where p.id = p_user_id;
  if fid is null or coalesce(public.my_role_in(fid), '') not in ('owner', 'admin') then
    raise exception 'Seuls le créateur et les administrateurs de la famille peuvent supprimer ce livre' using errcode = '42501';
  end if;
  delete from auth.users u where u.id = p_user_id;
end;
$$;

-- A6 : supprimer son compte. Les familles qu'on a créées passent au membre suivant.
-- Les fichiers sont effacés par l'app avant l'appel (l'API de stockage l'exige).
create function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  fam record;
begin
  if me is null then raise exception 'Connexion requise' using errcode = '28000'; end if;
  for fam in select m.family_id from public.family_members m where m.user_id = me loop
    perform public.leave_family(fam.family_id);
  end loop;
  delete from auth.users u where u.id = me;
end;
$$;

-- B10 / D1 / D4 : ce qui s'est passé pour moi (fil d'activité et notifications).
create function public.my_activity(p_since timestamptz default now() - interval '30 days', p_limit integer default 100)
returns table (
  kind text, actor_id uuid, answer_id bigint, question_id bigint, custom_question_id bigint,
  family_id bigint, detail text, created_at timestamptz
)
language sql
stable
security invoker
set search_path = ''
as $$
  with me as (select auth.uid() as id)
  select * from (
    -- pages des proches
    select 'page'::text, a.user_id, a.id, a.question_id, a.custom_question_id, null::bigint, null::text, a.updated_at
    from public.answers a, me
    where a.user_id <> me.id and a.deleted_at is null and a.updated_at > p_since
    union all
    -- réactions sur mes pages
    select 'reaction', r.user_id, a.id, a.question_id, a.custom_question_id, null, r.kind, r.created_at
    from public.reactions r join public.answers a on a.id = r.answer_id, me
    where a.user_id = me.id and r.user_id <> me.id and r.created_at > p_since
    union all
    -- petits mots sur mes pages, ou sur celles où j'ai écrit un mot
    select case when c.is_version then 'version' else 'comment' end, c.user_id, a.id, a.question_id,
           a.custom_question_id, null, left(c.text, 140), c.created_at
    from public.comments c join public.answers a on a.id = c.answer_id, me
    where c.user_id <> me.id and c.created_at > p_since
      and (a.user_id = me.id or exists (
        select 1 from public.comments mine where mine.answer_id = a.id and mine.user_id = me.id))
    union all
    -- questions qu'on m'a posées
    select 'question', q.asker_id, null, null, q.id, null, q.text, q.created_at
    from public.custom_questions q, me
    where q.target_id = me.id and q.asker_id <> me.id and q.created_at > p_since
    union all
    -- réponses à mes questions
    select 'answered', a.user_id, a.id, null, a.custom_question_id, null, q.text, a.created_at
    from public.answers a join public.custom_questions q on q.id = a.custom_question_id, me
    where q.asker_id = me.id and a.user_id <> me.id and a.created_at > p_since and a.deleted_at is null
    union all
    -- pages où l'on parle de moi
    select 'mention', a.user_id, a.id, a.question_id, a.custom_question_id, null, null, a.updated_at
    from public.answers a, me
    where me.id = any (a.mentions) and a.user_id <> me.id and a.updated_at > p_since and a.deleted_at is null
    union all
    -- capsules qui viennent de s'ouvrir
    select 'capsule', a.user_id, a.id, a.question_id, a.custom_question_id, null, null, a.sealed_until
    from public.answers a, me
    where a.sealed_until is not null and a.sealed_until > p_since and a.sealed_until <= now() and a.user_id <> me.id
    union all
    -- invitations reçues
    select 'invitation', i.inviter_id, null, null, null, i.family_id, null, i.created_at
    from public.invitations i, me
    where i.invitee_id = me.id and i.created_at > p_since
  ) events (kind, actor_id, answer_id, question_id, custom_question_id, family_id, detail, created_at)
  order by created_at desc
  limit p_limit;
$$;

-- F1 : lecture publique d'un livre ou d'une page à partir d'un lien (sans compte).
create function public.public_book(p_token text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  link record;
  author record;
  pages jsonb;
begin
  select * into link from public.share_links s
  where s.token = p_token and (s.expires_at is null or s.expires_at > now());
  if link is null then return null; end if;
  select p.firstname, p.lastname, p.cover_title into author from public.profiles p where p.id = link.user_id;
  select coalesce(jsonb_agg(jsonb_build_object(
           'chapter', coalesce(c.title, 'Mes proches me demandent'),
           'question', coalesce(q.full_title, cq.text),
           'text', a.text,
           'year', a.memory_year,
           'place', a.memory_place,
           'updated_at', a.updated_at
         ) order by coalesce(c.position, 100000), c.id, coalesce(q.position, 0), q.id, a.id), '[]'::jsonb)
  into pages
  from public.answers a
  left join public.questions q on q.id = a.question_id
  left join public.categories c on c.id = q.category_id
  left join public.custom_questions cq on cq.id = a.custom_question_id
  where a.user_id = link.user_id
    and a.deleted_at is null and a.visibility <> 'private' and a.recipient_id is null
    and (a.sealed_until is null or a.sealed_until <= now())
    and (link.answer_id is null or a.id = link.answer_id);
  return jsonb_build_object(
    'author', btrim(coalesce(author.firstname, '') || ' ' || coalesce(author.lastname, '')),
    'title', author.cover_title,
    'pages', pages
  );
end;
$$;

-- Droits d'exécution : tout pour les lecteurs connectés, seulement la lecture publique pour anon.
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function
  public.create_family(text),
  public.invite_to_family(bigint, text),
  public.accept_invitation(bigint),
  public.decline_invitation(bigint),
  public.leave_family(bigint),
  public.remove_member(bigint, uuid),
  public.is_family_member(bigint),
  public.shares_family_with(uuid),
  public.is_invited_to(bigint),
  public.has_invited_me(uuid),
  public.can_write_for(uuid),
  public.is_guardian_of(uuid, boolean),
  public.can_read_answer(uuid, text, bigint, timestamptz, timestamptz, uuid),
  public.can_read_answer_id(bigint),
  public.owns_answer(bigint),
  public.can_read_folder(text),
  public.can_write_folder(text),
  public.sealed_capsules(),
  public.my_role_in(bigint),
  public.set_member_role(bigint, uuid, text),
  public.family_code(bigint),
  public.join_family_with_code(text),
  public.set_guardian(uuid),
  public.touch_me(),
  public.create_managed_book(bigint, text, text),
  public.delete_managed_book(uuid),
  public.delete_my_account(),
  public.my_activity(timestamptz, integer),
  public.public_book(text)
to authenticated;
grant execute on function public.public_book(text) to anon;

-- ---------------------------------------------------------------------------
-- E4 : étiquettes posées automatiquement d'après le texte des questions
-- ---------------------------------------------------------------------------

update public.questions set tags = array_remove(array[
  case when full_title ~* '(tes|vos|ton|votre|ses) (enfants?|fils|fille|petits?-enfants?)|naissance de (ton|ta|tes)|devenu(e)? (parent|père|mère|grand)|grossesse|accouch' then 'enfants' end,
  case when full_title ~* 'conjoint|époux|épouse|mari\M|ta femme|ton homme|mariage|fiançailles|demande en mariage|rencontr(é|e) (ton|ta)|vie de couple|amoureux|amoureuse' then 'couple' end,
  case when full_title ~* 'travail|métier|boulot|carrière|collègue|patron|retraite|emploi|profession|entreprise|bureau|usine' then 'travail' end,
  case when full_title ~* 'service militaire|armée|régiment|caserne' then 'armee' end
], null);

-- ---------------------------------------------------------------------------
-- E2 : premiers packs thématiques (chapitres 1001 et suivants, questions 100001 et suivantes)
-- ---------------------------------------------------------------------------

insert into public.packs (id, title, description, position) values
  (1, 'Ma vie professionnelle', 'Les métiers, les collègues, les fiertés et les galères du travail.', 1),
  (2, 'Recettes de famille', 'Les plats qui ont un goût d''enfance, et les histoires autour de la table.', 2),
  (3, 'Mes voyages', 'Les départs, les découvertes et les souvenirs de route.', 3),
  (4, 'Noëls et fêtes d''autrefois', 'Les traditions, les cadeaux et les tablées qui ont marqué.', 4),
  (5, 'Pour mes petits-enfants', 'Ce que l''on veut transmettre à ceux qui viennent après.', 5);

insert into public.categories (id, title, icon_background_color, page_background_color, position, pack_id) values
  (1001, 'Ma vie professionnelle', '#7A8B6F', '#F3F1E6', 1001, 1),
  (1002, 'Recettes de famille', '#C17A4A', '#F7EEE4', 1002, 2),
  (1003, 'Mes voyages', '#4F7C93', '#EAF1F3', 1003, 3),
  (1004, 'Noëls et fêtes d''autrefois', '#9E3B3B', '#F6EAEA', 1004, 4),
  (1005, 'Pour mes petits-enfants', '#8C6A9E', '#F2ECF5', 1005, 5);

insert into public.questions (id, category_id, short_title, full_title, position) values
  (100001, 1001, 'Premier emploi', 'Quel a été ton tout premier emploi, et comment l''as-tu obtenu ?', 1),
  (100002, 1001, 'Première paie', 'Te souviens-tu de ta première paie ? Qu''en as-tu fait ?', 2),
  (100003, 1001, 'Un collègue', 'Quel collègue t''a le plus marqué, et pourquoi ?', 3),
  (100004, 1001, 'Une fierté', 'De quoi es-tu le plus fier dans ta vie professionnelle ?', 4),
  (100005, 1001, 'Un jour difficile', 'Raconte une journée de travail particulièrement difficile.', 5),
  (100006, 1001, 'Les outils', 'Quels outils, machines ou objets utilisais-tu tous les jours ?', 6),
  (100007, 1001, 'Un patron', 'Comment était ton meilleur (ou ton pire) patron ?', 7),
  (100008, 1001, 'Changer de voie', 'As-tu changé de métier ? Qu''est-ce qui t''y a poussé ?', 8),
  (100009, 1001, 'La retraite', 'Comment as-tu vécu ton dernier jour de travail ?', 9),
  (100010, 1001, 'Un conseil', 'Quel conseil donnerais-tu à quelqu''un qui commence dans ton métier ?', 10),
  (100011, 1002, 'Le plat de l''enfance', 'Quel plat te ramène immédiatement en enfance ?', 1),
  (100012, 1002, 'La recette secrète', 'Y a-t-il une recette de famille que tu es seul à connaître ? Écris-la ici.', 2),
  (100013, 1002, 'Qui cuisinait', 'Qui faisait la cuisine à la maison, et comment s''y prenait-il ?', 3),
  (100014, 1002, 'Le dimanche', 'Comment se passait le repas du dimanche ?', 4),
  (100015, 1002, 'Un raté', 'Raconte un plat raté dont on parle encore.', 5),
  (100016, 1002, 'Le potager', 'D''où venaient les légumes, les fruits, la viande ?', 6),
  (100017, 1002, 'Le goûter', 'Que mangeais-tu au goûter quand tu étais petit ?', 7),
  (100018, 1002, 'Les grandes tablées', 'Raconte le repas le plus mémorable auquel tu as participé.', 8),
  (100019, 1002, 'Une odeur', 'Quelle odeur de cuisine te rappelle quelqu''un ?', 9),
  (100020, 1002, 'À transmettre', 'Quelle recette aimerais-tu que la famille continue de faire ?', 10),
  (100021, 1003, 'Le premier voyage', 'Quel a été ton tout premier voyage loin de chez toi ?', 1),
  (100022, 1003, 'La mer', 'Te souviens-tu de la première fois que tu as vu la mer ?', 2),
  (100023, 1003, 'Les vacances d''enfance', 'Où partais-tu en vacances quand tu étais enfant ?', 3),
  (100024, 1003, 'Un imprévu', 'Raconte un voyage où rien ne s''est passé comme prévu.', 4),
  (100025, 1003, 'Le plus beau lieu', 'Quel est le plus bel endroit que tu aies vu ?', 5),
  (100026, 1003, 'Une rencontre', 'Quelle rencontre en voyage t''a marqué ?', 6),
  (100027, 1003, 'Les moyens', 'En train, en voiture, en bateau : comment voyageait-on ?', 7),
  (100028, 1003, 'Un souvenir rapporté', 'Quel objet as-tu rapporté d''un voyage, et que raconte-t-il ?', 8),
  (100029, 1003, 'Le rêve', 'Quel voyage aurais-tu aimé faire ?', 9),
  (100030, 1003, 'Revenir', 'Y a-t-il un endroit où tu aimerais retourner ?', 10),
  (100031, 1004, 'Le sapin', 'Comment décorait-on la maison pour Noël ?', 1),
  (100032, 1004, 'Le réveillon', 'Que mangeait-on au réveillon ?', 2),
  (100033, 1004, 'Un cadeau', 'Quel cadeau de Noël t''a le plus marqué ?', 3),
  (100034, 1004, 'Le père Noël', 'Jusqu''à quel âge as-tu cru au père Noël ? Comment l''as-tu découvert ?', 4),
  (100035, 1004, 'La messe', 'Allait-on à la messe de minuit ? Comment était-ce ?', 5),
  (100036, 1004, 'Le Nouvel An', 'Comment fêtait-on le passage à la nouvelle année ?', 6),
  (100037, 1004, 'Les autres fêtes', 'Pâques, la Chandeleur, le 14 Juillet : quelle fête attendais-tu le plus ?', 7),
  (100038, 1004, 'Un Noël différent', 'Raconte un Noël qui ne ressemblait à aucun autre.', 8),
  (100039, 1004, 'Les chants', 'Quels chants ou quelles chansons entendait-on pendant les fêtes ?', 9),
  (100040, 1004, 'Une tradition', 'Quelle tradition de fête aimerais-tu qu''on garde ?', 10),
  (100041, 1005, 'Ce que j''ai appris', 'Quelle est la leçon la plus importante que la vie t''a apprise ?', 1),
  (100042, 1005, 'Un conseil d''amour', 'Quel conseil donnerais-tu sur l''amour et l''amitié ?', 2),
  (100043, 1005, 'L''argent', 'Que penses-tu de l''argent, après toutes ces années ?', 3),
  (100044, 1005, 'Les erreurs', 'Quelle erreur aimerais-tu qu''ils évitent ?', 4),
  (100045, 1005, 'Le courage', 'Raconte un moment où tu as dû être courageux.', 5),
  (100046, 1005, 'Le monde d''avant', 'Qu''est-ce qui a le plus changé depuis ton enfance ?', 6),
  (100047, 1005, 'Ce qui ne change pas', 'Qu''est-ce qui, selon toi, ne changera jamais ?', 7),
  (100048, 1005, 'Le bonheur', 'Qu''est-ce qui te rend vraiment heureux ?', 8),
  (100049, 1005, 'Un souhait', 'Que leur souhaites-tu pour leur vie ?', 9),
  (100050, 1005, 'Une lettre', 'Écris-leur une petite lettre, comme si tu la glissais dans ce livre.', 10);

-- ---------------------------------------------------------------------------
-- G5 : tableau de bord d'usage (schéma non exposé par l'API, lisible dans Supabase)
-- ---------------------------------------------------------------------------

create schema if not exists stats;
revoke all on schema stats from public, anon, authenticated;

create view stats.apercu as
select
  (select count(*) from public.profiles where managed_family_id is null) as lecteurs,
  (select count(*) from public.profiles where last_seen_at > now() - interval '30 days') as actifs_30_jours,
  (select count(distinct user_id) from public.answers where deleted_at is null) as auteurs,
  (select count(*) from public.answers where deleted_at is null) as pages,
  (select count(*) from public.families) as familles,
  (select count(*) from public.media) as fichiers,
  (select count(*) from public.custom_questions) as questions_de_la_famille,
  (select count(*) from public.reactions) as reactions,
  (select count(*) from public.comments) as petits_mots;

create view stats.questions_populaires as
select q.id, c.title as chapitre, q.full_title as question, count(a.id) as pages
from public.questions q
join public.categories c on c.id = q.category_id
left join public.answers a on a.question_id = q.id and a.deleted_at is null
group by q.id, c.title, q.full_title
order by pages desc;

create view stats.brouillons_abandonnes as
select d.question_key as question_id, q.full_title as question, count(*) as brouillons
from public.drafts d
left join public.questions q on q.id = d.question_key
where d.updated_at < now() - interval '7 days'
group by d.question_key, q.full_title
order by brouillons desc;

create view stats.familles as
select f.id, f.name, count(m.user_id) as membres, f.created_at
from public.families f left join public.family_members m on m.family_id = f.id
group by f.id order by membres desc;

create view stats.activite_par_jour as
select date_trunc('day', updated_at)::date as jour, count(*) as pages_modifiees, count(distinct user_id) as auteurs
from public.answers group by 1 order by 1 desc;

create view stats.avis as
select f.created_at, f.message, f.app_version, f.device, p.reader_code
from public.feedback f left join public.profiles p on p.id = f.user_id
order by f.created_at desc;

create view stats.signalements as
select r.created_at, r.reason, r.reported_text, p.reader_code as signale_par
from public.reports r left join public.profiles p on p.id = r.reporter_id
order by r.created_at desc;

-- ---------------------------------------------------------------------------
-- Ménage planifié : corbeille (30 jours) et livres anonymes vides abandonnés (90 jours)
-- ---------------------------------------------------------------------------

create function public.housekeeping()
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.answers where deleted_at < now() - interval '30 days';
  delete from auth.users u
  where u.is_anonymous
    and exists (select 1 from public.profiles p
                where p.id = u.id and p.managed_family_id is null and p.last_seen_at < now() - interval '90 days')
    and not exists (select 1 from public.answers a where a.user_id = u.id)
    and not exists (select 1 from public.family_members m where m.user_id = u.id);
$$;

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('rmth-menage', '17 3 * * *', 'select public.housekeeping()');
  end if;
end;
$$;
