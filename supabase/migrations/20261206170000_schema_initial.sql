-- Schéma initial de Raconte-moi ton histoire.
-- Règle : RLS activée sur chaque table ; le client (rôle authenticated, y compris les
-- connexions anonymes) ne lit que ce qui le concerne et n'écrit directement que ses
-- propres réponses et son nom. Tout ce qui touche aux familles passe par des fonctions
-- SECURITY DEFINER qui vérifient les droits.

-- ---------------------------------------------------------------------------
-- Catalogue (lecture seule pour l'app)
-- ---------------------------------------------------------------------------

create table public.categories (
  id bigint primary key,
  title text not null,
  icon_background_color text,
  page_background_color text,
  icon text, -- image en base64, reprise telle quelle de l'ancienne API
  position integer not null default 0
);

create table public.questions (
  id bigint primary key,
  category_id bigint not null references public.categories (id) on delete cascade,
  short_title text not null,
  full_title text not null,
  position integer not null default 0
);
create index questions_category_id_idx on public.questions (category_id);

-- ---------------------------------------------------------------------------
-- Lecteurs
-- ---------------------------------------------------------------------------

-- Code lecteur : 6 caractères sans les signes ambigus (0/O, 1/I/L), à donner aux proches
-- pour être invité dans une famille. Aléatoire pour qu'on ne puisse pas deviner les autres.
create function public.new_reader_code()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  code text;
begin
  loop
    code := '';
    for i in 1..6 loop
      code := code || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from public.profiles p where p.reader_code = code);
  end loop;
  return code;
end;
$$;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  reader_code text not null unique,
  firstname text not null default '' check (char_length(firstname) <= 80),
  lastname text not null default '' check (char_length(lastname) <= 80),
  created_at timestamptz not null default now()
);

-- Chaque compte Supabase (anonyme ou non) reçoit son profil à la création.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, reader_code) values (new.id, public.new_reader_code());
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Réponses (« pages » du livre) : une par question et par lecteur
-- ---------------------------------------------------------------------------

create table public.answers (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  question_id bigint not null references public.questions (id) on delete cascade,
  text text not null check (char_length(text) between 1 and 50000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, question_id)
);
create index answers_question_id_idx on public.answers (question_id);

create function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger answers_touch_updated_at
  before update on public.answers
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------------
-- Familles et invitations
-- ---------------------------------------------------------------------------

create table public.families (
  id bigint generated always as identity primary key,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.family_members (
  family_id bigint not null references public.families (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (family_id, user_id)
);
create index family_members_user_id_idx on public.family_members (user_id);

-- Une invitation n'existe que tant qu'elle est en attente : acceptée ou refusée, on l'efface.
create table public.invitations (
  id bigint generated always as identity primary key,
  family_id bigint not null references public.families (id) on delete cascade,
  inviter_id uuid not null references public.profiles (id) on delete cascade,
  invitee_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (family_id, invitee_id)
);
create index invitations_invitee_id_idx on public.invitations (invitee_id);

-- ---------------------------------------------------------------------------
-- Fonctions d'aide aux politiques (SECURITY DEFINER pour éviter la récursion RLS)
-- ---------------------------------------------------------------------------

create function public.is_family_member(p_family_id bigint)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.family_members m
    where m.family_id = p_family_id and m.user_id = (select auth.uid())
  );
$$;

-- Vrai si le lecteur courant et p_user_id ont au moins une famille en commun.
create function public.shares_family_with(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.family_members mine
    join public.family_members theirs on theirs.family_id = mine.family_id
    where mine.user_id = (select auth.uid()) and theirs.user_id = p_user_id
  );
$$;

create function public.is_invited_to(p_family_id bigint)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.invitations i
    where i.family_id = p_family_id and i.invitee_id = (select auth.uid())
  );
$$;

create function public.has_invited_me(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.invitations i
    where i.inviter_id = p_user_id and i.invitee_id = (select auth.uid())
  );
$$;

-- ---------------------------------------------------------------------------
-- RLS et droits
-- ---------------------------------------------------------------------------

alter table public.categories enable row level security;
alter table public.questions enable row level security;
alter table public.profiles enable row level security;
alter table public.answers enable row level security;
alter table public.families enable row level security;
alter table public.family_members enable row level security;
alter table public.invitations enable row level security;

-- Le projet accorde les droits par défaut aux rôles de l'API : on repart de zéro.
revoke all on public.categories, public.questions, public.profiles, public.answers,
  public.families, public.family_members, public.invitations from anon, authenticated;

grant select on public.categories, public.questions to anon, authenticated;
grant select on public.profiles, public.families, public.family_members, public.invitations to authenticated;
grant update (firstname, lastname) on public.profiles to authenticated;
grant select, insert, update, delete on public.answers to authenticated;

-- Catalogue : lisible par tous.
create policy "catalogue lisible" on public.categories for select to anon, authenticated using (true);
create policy "catalogue lisible" on public.questions for select to anon, authenticated using (true);

-- Profils : le sien, ceux de ses familles et ceux des personnes qui m'invitent.
create policy "profils visibles" on public.profiles for select to authenticated
  using (
    id = (select auth.uid())
    or public.shares_family_with(id)
    or public.has_invited_me(id)
  );
create policy "modifier son profil" on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- Réponses : les siennes et celles de ses familles ; on n'écrit que les siennes.
create policy "pages visibles" on public.answers for select to authenticated
  using (user_id = (select auth.uid()) or public.shares_family_with(user_id));
create policy "écrire ses pages" on public.answers for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "modifier ses pages" on public.answers for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "effacer ses pages" on public.answers for delete to authenticated
  using (user_id = (select auth.uid()));

-- Familles : celles dont je suis membre, ou où l'on m'invite (pour afficher leur nom).
create policy "familles visibles" on public.families for select to authenticated
  using (public.is_family_member(id) or public.is_invited_to(id));
create policy "membres visibles" on public.family_members for select to authenticated
  using (public.is_family_member(family_id));
create policy "invitations visibles" on public.invitations for select to authenticated
  using (invitee_id = (select auth.uid()) or inviter_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- Actions sur les familles (RPC)
-- ---------------------------------------------------------------------------

create function public.create_family(p_name text)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  new_id bigint;
begin
  if me is null then raise exception 'Connexion requise' using errcode = '28000'; end if;
  insert into public.families (name, owner_id) values (btrim(p_name), me) returning id into new_id;
  insert into public.family_members (family_id, user_id) values (new_id, me);
  return new_id;
end;
$$;

create function public.invite_to_family(p_family_id bigint, p_reader_code text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  target uuid;
begin
  if not public.is_family_member(p_family_id) then
    raise exception 'Vous ne faites pas partie de cette famille' using errcode = '42501';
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

create function public.accept_invitation(p_invitation_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  fid bigint;
begin
  delete from public.invitations i
  where i.id = p_invitation_id and i.invitee_id = auth.uid()
  returning i.family_id into fid;
  if fid is null then raise exception 'Invitation introuvable' using errcode = 'P0002'; end if;
  insert into public.family_members (family_id, user_id) values (fid, auth.uid())
  on conflict do nothing;
end;
$$;

create function public.decline_invitation(p_invitation_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.invitations i where i.id = p_invitation_id and i.invitee_id = auth.uid();
  if not found then raise exception 'Invitation introuvable' using errcode = 'P0002'; end if;
end;
$$;

-- Quitter : si le propriétaire part, la famille passe au membre le plus ancien ;
-- si plus personne n'y est, elle disparaît.
create function public.leave_family(p_family_id bigint)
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
    select m.user_id into heir from public.family_members m
    where m.family_id = p_family_id order by m.joined_at limit 1;
    if heir is null then
      delete from public.families f where f.id = p_family_id;
    else
      update public.families f set owner_id = heir where f.id = p_family_id;
    end if;
  end if;
end;
$$;

create function public.remove_member(p_family_id bigint, p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.families f where f.id = p_family_id and f.owner_id = auth.uid()) then
    raise exception 'Seul le créateur de la famille peut retirer un membre' using errcode = '42501';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'Pour partir, quittez la famille' using errcode = '22023';
  end if;
  delete from public.family_members m where m.family_id = p_family_id and m.user_id = p_user_id;
  if not found then raise exception 'Ce lecteur ne fait pas partie de la famille' using errcode = 'P0002'; end if;
end;
$$;

-- Les fonctions ne sont appelables que par un lecteur connecté.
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
  public.has_invited_me(uuid)
to authenticated;
