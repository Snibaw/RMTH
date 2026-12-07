-- Retours du 2026-12-07 : photo de profil, « je ne suis pas concerné », et départ du créateur d'une famille.

-- ---------------------------------------------------------------------------
-- Photo de profil (chemin dans le bucket media, dossier du livre)
-- ---------------------------------------------------------------------------

alter table public.profiles
  add column if not exists avatar_path text check (char_length(avatar_path) <= 200);

grant update (avatar_path) on public.profiles to authenticated;

-- ---------------------------------------------------------------------------
-- « Je ne suis pas concerné par cette question » : la question compte comme faite pour le
-- lecteur (progression, question du jour), mais reste non répondue dans les statistiques
-- (aucune page n'est créée).
-- ---------------------------------------------------------------------------

create table public.skipped_questions (
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  question_id bigint not null references public.questions (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, question_id)
);
alter table public.skipped_questions enable row level security;
revoke all on public.skipped_questions from anon, authenticated;
grant select, insert, update, delete on public.skipped_questions to authenticated;
create policy "mes questions pas concernées" on public.skipped_questions for all to authenticated
  using (public.can_write_for(user_id)) with check (public.can_write_for(user_id));

create view stats.questions_pas_concerne as
select q.id, c.title as chapitre, q.full_title as question, count(s.user_id) as lecteurs_pas_concernes
from public.questions q
join public.categories c on c.id = q.category_id
join public.skipped_questions s on s.question_id = q.id
group by q.id, c.title, q.full_title
order by lecteurs_pas_concernes desc;

-- ---------------------------------------------------------------------------
-- Quitter une famille (et donc supprimer son compte) quand on en est le créateur.
-- Avant : la famille passait au membre le plus ancien, même si c'était un « livre d'un proche »
-- (sans compte), et personne ne pouvait plus la gérer.
-- Maintenant : elle passe d'abord à un administrateur, sinon au membre (avec compte) le plus ancien.
-- S'il ne reste que des livres de proches, ou personne, la famille est effacée avec ces livres.
-- ---------------------------------------------------------------------------

create or replace function public.leave_family(p_family_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  heir uuid;
begin
  delete from public.family_members m where m.family_id = p_family_id and m.user_id = me;
  if not found then raise exception 'Vous ne faites pas partie de cette famille' using errcode = '42501'; end if;
  if exists (select 1 from public.families f where f.id = p_family_id and f.owner_id = me) then
    select m.user_id into heir
    from public.family_members m
    join public.profiles p on p.id = m.user_id
    where m.family_id = p_family_id and p.managed_family_id is null
    order by (m.role = 'admin') desc, (m.role = 'reader') asc, m.joined_at
    limit 1;
    if heir is null then
      delete from auth.users u
      where u.id in (select p.id from public.profiles p where p.managed_family_id = p_family_id);
      delete from public.families f where f.id = p_family_id;
    else
      update public.families f set owner_id = heir where f.id = p_family_id;
      -- Le nouveau créateur n'est plus « lecteur seul ».
      update public.family_members m set role = 'member'
      where m.family_id = p_family_id and m.user_id = heir and m.role = 'reader';
    end if;
  end if;
end;
$$;

-- Familles déjà orphelines (créateur parti alors qu'il ne restait que des livres de proches).
do $$
declare
  fam record;
  heir uuid;
begin
  for fam in
    select f.id from public.families f
    join public.profiles o on o.id = f.owner_id
    where o.managed_family_id is not null
  loop
    select m.user_id into heir
    from public.family_members m
    join public.profiles p on p.id = m.user_id
    where m.family_id = fam.id and p.managed_family_id is null
    order by (m.role = 'admin') desc, m.joined_at
    limit 1;
    if heir is null then
      delete from auth.users u
      where u.id in (select p.id from public.profiles p where p.managed_family_id = fam.id);
      delete from public.families f where f.id = fam.id;
    else
      update public.families f set owner_id = heir where f.id = fam.id;
    end if;
  end loop;
end;
$$;
