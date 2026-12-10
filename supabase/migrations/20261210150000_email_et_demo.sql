-- Connexion par e-mail + mot de passe et mode démo (comptes anonymes de Supabase).
--
-- Mode démo : on écrit son livre, mais aucun échange avec les autres (pas de famille, d'invitation,
-- de post-it, de réaction, de signalement, de proposition de question) et texte seul (pas de photo
-- ni de voix). Le verrou est ici, dans la base : un déclencheur refuse toute écriture « sociale »
-- d'un compte démo, même passée par une fonction SECURITY DEFINER.
--
-- Les livres gérés (proches sans téléphone) sont aussi des comptes anonymes, mais ils ne se
-- connectent jamais : ils sont reconnus à raw_app_meta_data.provider = 'managed'.

-- ---------------------------------------------------------------------------
-- 1. Le compte qui fait la requête est-il un compte démo ?
-- ---------------------------------------------------------------------------

create or replace function public.is_demo()
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false);
$$;
revoke all on function public.is_demo() from public;
grant execute on function public.is_demo() to anon, authenticated;

-- Déclencheur commun : refuse l'écriture à un compte démo.
create or replace function public.refuse_demo()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.is_demo() then
    raise exception 'COMPTE_DEMO' using errcode = '42501',
      hint = 'Crée un compte (Google ou e-mail) pour partager avec ta famille.';
  end if;
  return coalesce(new, old);
end;
$$;
revoke all on function public.refuse_demo() from public, anon, authenticated;

do $$
declare
  t text;
begin
  foreach t in array array[
    'families', 'family_members', 'invitations', 'comments', 'reactions', 'reports', 'relations',
    'share_links', 'media', 'question_suggestions', 'family_bans', 'family_exclusions', 'media_quotas'
  ] loop
    if to_regclass('public.' || t) is not null then
      execute format('drop trigger if exists pas_de_demo on public.%I', t);
      execute format(
        'create trigger pas_de_demo before insert or update or delete on public.%I '
        'for each row execute function public.refuse_demo()', t);
    end if;
  end loop;
end;
$$;

-- On n'invite pas un compte démo (il ne pourrait pas accepter) : message clair à l'invitant.
create or replace function public.refuse_demo_invitee()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (select 1 from auth.users u
             where u.id = new.invitee_id and u.is_anonymous
               and coalesce(u.raw_app_meta_data ->> 'provider', '') <> 'managed') then
    raise exception 'Ce lecteur essaie l''app sans compte : il doit d''abord créer son compte.'
      using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function public.refuse_demo_invitee() from public, anon, authenticated;
drop trigger if exists pas_d_invite_demo on public.invitations;
create trigger pas_d_invite_demo before insert on public.invitations
  for each row execute function public.refuse_demo_invitee();

-- Texte seul : aucun fichier (photo, voix, photo de profil) pour un compte démo.
do $$
begin
  drop policy if exists "pas de demo" on storage.objects;
  create policy "pas de demo" on storage.objects as restrictive for insert to authenticated
    with check ((select not public.is_demo()));
  drop policy if exists "pas de demo maj" on storage.objects;
  create policy "pas de demo maj" on storage.objects as restrictive for update to authenticated
    using ((select not public.is_demo())) with check ((select not public.is_demo()));
exception when others then
  raise warning 'storage.objects : %', sqlerrm;
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. Adresses e-mail jetables (liste remise à jour chaque semaine par une Action)
-- ---------------------------------------------------------------------------

create table if not exists public.disposable_domains (
  domain text primary key check (domain = lower(domain))
);
alter table public.disposable_domains enable row level security;
revoke all on public.disposable_domains from anon, authenticated;

-- Vrai si l'adresse est acceptée : forme correcte et domaine (ou domaine parent) non jetable.
create or replace function public.email_allowed(p_email text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  mail text := lower(btrim(coalesce(p_email, '')));
  dom text;
begin
  if mail !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' then
    return false;
  end if;
  dom := split_part(mail, '@', 2);
  loop
    if exists (select 1 from public.disposable_domains d where d.domain = dom) then
      return false;
    end if;
    exit when position('.' in dom) = 0;
    dom := substr(dom, position('.' in dom) + 1);
  end loop;
  return true;
end;
$$;
revoke all on function public.email_allowed(text) from public;
grant execute on function public.email_allowed(text) to anon, authenticated;

-- Dernier verrou, au moment où Supabase enregistre l'adresse (inscription ou démo → compte).
create or replace function public.refuse_disposable_email()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.email is not null and new.email is distinct from (case when tg_op = 'UPDATE' then old.email end)
     and not public.email_allowed(new.email) then
    raise exception 'ADRESSE_JETABLE' using errcode = '22023';
  end if;
  if new.email_change is not null and new.email_change <> ''
     and new.email_change is distinct from (case when tg_op = 'UPDATE' then old.email_change end)
     and not public.email_allowed(new.email_change) then
    raise exception 'ADRESSE_JETABLE' using errcode = '22023';
  end if;
  return new;
end;
$$;
revoke all on function public.refuse_disposable_email() from public, anon, authenticated;
drop trigger if exists pas_d_adresse_jetable on auth.users;
create trigger pas_d_adresse_jetable before insert or update of email, email_change on auth.users
  for each row execute function public.refuse_disposable_email();

-- Quelques domaines de départ (la liste complète arrive avec l'Action hebdomadaire).
insert into public.disposable_domains (domain) values
  ('yopmail.com'), ('yopmail.fr'), ('yopmail.net'), ('jetable.org'), ('mailinator.com'),
  ('guerrillamail.com'), ('10minutemail.com'), ('tempmail.com'), ('temp-mail.org'),
  ('trashmail.com'), ('getnada.com'), ('sharklasers.com'), ('throwawaymail.com'),
  ('maildrop.cc'), ('dispostable.com'), ('mohmal.com'), ('emailondeck.com'), ('tempr.email')
on conflict do nothing;

-- ---------------------------------------------------------------------------
-- 3. Ménage : un livre démo sans visite depuis 30 jours est effacé
-- ---------------------------------------------------------------------------

create or replace function public.housekeeping()
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.answers where deleted_at < now() - interval '30 days';
  delete from auth.users u
  where u.is_anonymous
    and coalesce(u.raw_app_meta_data ->> 'provider', '') <> 'managed'
    and exists (select 1 from public.profiles p
                where p.id = u.id and p.managed_family_id is null and p.last_seen_at < now() - interval '30 days')
    and not exists (select 1 from public.family_members m where m.user_id = u.id);
$$;
revoke all on function public.housekeeping() from public, anon, authenticated;
