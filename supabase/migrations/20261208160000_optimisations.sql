-- Optimisations (document du 8 décembre) : sécurité du stockage (S4), nettoyage (Q1),
-- règles plus légères (P7) et droits des fonctions (S7).

-- ---------------------------------------------------------------------------
-- Q1 : plus de « livre d'un proche » ni de gardien.
-- On n'écrit plus que dans son propre livre. Les livres de proches déjà créés restent
-- lisibles par leur famille (membres comme les autres), mais ne sont plus modifiables.
-- ---------------------------------------------------------------------------

create or replace function public.can_write_for(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_user_id = (select auth.uid());
$$;

create or replace function public.can_read_answer(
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
    p_user_id = (select auth.uid())
    or (
      p_deleted_at is null
      and (p_sealed_until is null or p_sealed_until <= now())
      and (
        (p_recipient_id is not null and p_recipient_id = (select auth.uid()))
        or (p_recipient_id is null and (
          (p_visibility = 'families' and public.shares_family_with(p_user_id))
          or (p_visibility = 'family' and public.is_family_member(p_family_id) and exists (
                select 1 from public.family_members m where m.family_id = p_family_id and m.user_id = p_user_id))
        ))
      )
    );
$$;

drop policy if exists "profils visibles" on public.profiles;
create policy "profils visibles" on public.profiles for select to authenticated
  using (
    id = (select auth.uid())
    or public.shares_family_with(id)
    or public.has_invited_me(id)
  );

drop function if exists public.set_guardian(uuid);
drop function if exists public.my_guardian_id();
drop function if exists public.create_managed_book(bigint, text, text);
drop function if exists public.delete_managed_book(uuid);

-- ---------------------------------------------------------------------------
-- S4 : un fichier n'est lisible que si on peut lire la page qui le porte.
-- Avant, tout le dossier d'un livre était lisible par la famille, y compris les photos
-- et voix des pages privées ou des capsules pas encore ouvertes.
-- ---------------------------------------------------------------------------

create index if not exists media_path_idx on public.media (path);
create index if not exists profiles_avatar_path_idx on public.profiles (avatar_path) where avatar_path is not null;

create or replace function public.can_read_object(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    -- Son propre dossier (fichier qui vient d'être envoyé, pas encore relié à sa page).
    split_part(p_name, '/', 1) = (select auth.uid())::text
    -- Photo ou voix d'une page que l'on peut lire.
    or exists (
      select 1 from public.media m
      where m.path = p_name and public.can_read_answer_id(m.answer_id)
    )
    -- Photo de profil d'un proche.
    or exists (
      select 1 from public.profiles p
      where (p.avatar_path = p_name or p.cover_path = p_name)
        and (public.shares_family_with(p.id) or public.has_invited_me(p.id))
    );
$$;

drop policy if exists "rmth lire les fichiers" on storage.objects;
create policy "rmth lire les fichiers" on storage.objects for select to authenticated
  using (bucket_id = 'media' and public.can_read_object(name));

-- L'ancienne règle n'est plus utilisée (elle faisait appel au gardien).
drop function if exists public.can_read_folder(text);
drop function if exists public.is_guardian_of(uuid, boolean);
alter table public.profiles drop column if exists guardian_id;

-- ---------------------------------------------------------------------------
-- Q1 : tables et déclencheurs sans usage
-- ---------------------------------------------------------------------------

-- L'historique des versions n'est plus affiché : on arrête de le remplir.
drop trigger if exists answers_keep_version on public.answers;
drop function if exists public.keep_answer_version();
drop table if exists public.answer_versions;

-- Packs de questions et droits achetés : abandonnés (toutes les questions pour tout le monde).
drop table if exists public.user_packs;
drop table if exists public.entitlements;

-- Bucket des versions de l'app : la mise à jour dans l'app a été retirée.
do $$
begin
  delete from storage.buckets b
  where b.id = 'releases' and not exists (select 1 from storage.objects o where o.bucket_id = 'releases');
exception when others then
  raise notice 'Bucket releases laissé en place : %', sqlerrm;
end;
$$;

-- ---------------------------------------------------------------------------
-- S7 : aucune fonction appelable sans être connecté, sauf celles prévues pour ça.
-- ---------------------------------------------------------------------------

revoke all on function public.can_read_object(text) from public, anon;
grant execute on function public.can_read_object(text) to authenticated;

do $$
declare
  f record;
begin
  for f in
    select p.oid::regprocedure as sig
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prokind = 'f'
      and (p.proname like 'admin\_%' or p.proname in ('delete_my_account', 'set_member_role', 'remove_member'))
  loop
    execute format('revoke execute on function %s from public, anon', f.sig);
    execute format('grant execute on function %s to authenticated', f.sig);
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- P7 : index utiles aux règles d'accès et à la synchro
-- ---------------------------------------------------------------------------

create index if not exists answers_user_id_idx on public.answers (user_id);
create index if not exists answers_family_id_idx on public.answers (family_id) where family_id is not null;
create index if not exists answers_recipient_idx on public.answers (recipient_id) where recipient_id is not null;
create index if not exists reactions_user_idx on public.reactions (user_id);
create index if not exists comments_user_idx on public.comments (user_id);
create index if not exists media_user_idx on public.media (user_id);
create index if not exists relations_related_idx on public.relations (related_id);
