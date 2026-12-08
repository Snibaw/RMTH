-- Correctif de can_read_object : un chemin n'est accepté que s'il est rangé dans le dossier
-- de son propriétaire. Sans ça, on pouvait recopier le chemin d'un fichier d'un autre livre
-- dans sa photo de profil (ou dans une ligne media de sa propre page) et le lire ensuite.

create or replace function public.can_read_object(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    split_part(p_name, '/', 1) = (select auth.uid())::text
    or exists (
      select 1
      from public.media m
      join public.answers a on a.id = m.answer_id
      where m.path = p_name
        and split_part(p_name, '/', 1) = a.user_id::text
        and public.can_read_answer(a.user_id, a.visibility, a.family_id, a.deleted_at, a.sealed_until, a.recipient_id)
    )
    or exists (
      select 1 from public.profiles p
      where (p.avatar_path = p_name or p.cover_path = p_name)
        and split_part(p_name, '/', 1) = p.id::text
        and (public.shares_family_with(p.id) or public.has_invited_me(p.id))
    );
$$;

-- Les chemins enregistrés doivent eux aussi être dans le bon dossier.
alter table public.profiles drop constraint if exists profiles_avatar_in_own_folder;
alter table public.profiles add constraint profiles_avatar_in_own_folder
  check (avatar_path is null or split_part(avatar_path, '/', 1) = id::text) not valid;
alter table public.profiles drop constraint if exists profiles_cover_in_own_folder;
alter table public.profiles add constraint profiles_cover_in_own_folder
  check (cover_path is null or split_part(cover_path, '/', 1) = id::text) not valid;

drop policy if exists "ajouter un fichier" on public.media;
create policy "ajouter un fichier" on public.media for insert to authenticated
  with check (
    public.owns_answer(answer_id)
    and user_id = (select auth.uid())
    and split_part(path, '/', 1) = (select auth.uid())::text
  );
