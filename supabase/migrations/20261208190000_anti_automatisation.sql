-- Protection contre l'automatisation (robots, scripts qui appellent l'API directement).
-- La clé publique est dans l'APK : tout se joue ici, en base, pour l'app comme pour l'API.
--
-- Chaque action d'écriture est comptée par compte. Au-delà du seuil, le compte est suspendu
-- 24 heures (lecture seule), une alerte apparaît dans la page Signalements de l'administrateur
-- (avec un bouton Débloquer) et son téléphone reçoit une notification.
--
-- Le dépassement lui-même n'est pas refusé (sinon l'annulation effacerait aussi la suspension
-- et l'alerte) : c'est la requête suivante qui l'est.

create table public.rate_events (
  user_id uuid not null,
  action text not null,
  at timestamptz not null default now()
);
create index rate_events_lookup_idx on public.rate_events (user_id, action, at);
alter table public.rate_events enable row level security;
revoke all on public.rate_events from anon, authenticated;

create table public.account_blocks (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  until timestamptz not null,
  reason text not null,
  created_at timestamptz not null default now()
);
alter table public.account_blocks enable row level security;
revoke all on public.account_blocks from anon, authenticated;

create table public.security_alerts (
  id bigint generated always as identity primary key,
  user_id uuid references public.profiles (id) on delete set null,
  action text not null,
  hits integer not null,
  created_at timestamptz not null default now(),
  handled_at timestamptz
);
alter table public.security_alerts enable row level security;
revoke all on public.security_alerts from anon, authenticated;

-- Seuils : nombre d'actions autorisées dans la fenêtre.
create or replace function public.rate_limit_for(p_action text, out max_hits integer, out time_window interval)
language sql
immutable
set search_path = ''
as $$
  select coalesce(l.m, 100), coalesce(l.w, interval '10 minutes')
  from (select 1) as d
  left join (values
    ('answers', 100, interval '10 minutes'),
    ('comments', 100, interval '10 minutes'),
    ('reactions', 200, interval '10 minutes'),
    ('relations', 100, interval '10 minutes'),
    ('skipped_questions', 300, interval '10 minutes'),
    ('custom_questions', 30, interval '1 hour'),
    ('media', 50, interval '1 hour'),
    ('reports', 20, interval '1 hour'),
    ('feedback', 20, interval '1 hour'),
    ('crash_reports', 50, interval '1 hour'),
    ('invite', 30, interval '1 hour'),
    ('join', 10, interval '1 hour'),
    ('family_code', 30, interval '1 hour'),
    ('create_family', 10, interval '1 hour')
  ) as l(a, m, w) on l.a = p_action;
$$;

-- Compte suspendu ?
create or replace function public.is_blocked(p_user_id uuid default null)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.account_blocks b
    where b.user_id = coalesce(p_user_id, (select auth.uid())) and b.until > now()
  );
$$;

-- Compte une action du lecteur connecté ; refuse si le compte est suspendu.
create or replace function public.rate_hit(p_action text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  lim record;
  hits integer;
begin
  if me is null then return; end if;  -- serveur, scripts, cascades
  if public.is_blocked(me) then
    raise exception 'Ton compte est suspendu pour 24 heures : trop d''actions d''un coup. Contacte l''administrateur de l''app.'
      using errcode = '42501';
  end if;
  select * into lim from public.rate_limit_for(p_action);
  insert into public.rate_events (user_id, action) values (me, p_action);
  select count(*) into hits from public.rate_events e
  where e.user_id = me and e.action = p_action and e.at > now() - lim.time_window;
  if hits > lim.max_hits then
    insert into public.account_blocks (user_id, until, reason)
    values (me, now() + interval '24 hours', p_action)
    on conflict (user_id) do update set until = excluded.until, reason = excluded.reason, created_at = now();
    insert into public.security_alerts (user_id, action, hits) values (me, p_action, hits);
  end if;
  -- Ménage : on ne garde qu'un jour d'historique.
  if random() < 0.02 then
    delete from public.rate_events e where e.at < now() - interval '1 day';
  end if;
end;
$$;

revoke all on function public.rate_limit_for(text), public.rate_hit(text) from public, anon, authenticated;
revoke all on function public.is_blocked(uuid) from public, anon;
grant execute on function public.is_blocked(uuid) to authenticated;

-- Déclencheur commun aux tables écrites directement par l'app (ou l'API).
create or replace function public.count_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.rate_hit(tg_table_name);
  return new;
end;
$$;
revoke all on function public.count_write() from public, anon, authenticated;

do $$
declare
  t text;
begin
  foreach t in array array['answers', 'comments', 'reactions', 'relations', 'skipped_questions',
                           'custom_questions', 'media', 'reports', 'feedback', 'crash_reports']
  loop
    execute format('drop trigger if exists %I on public.%I', t || '_rate', t);
    execute format('create trigger %I before insert on public.%I for each row execute function public.count_write()',
                   t || '_rate', t);
  end loop;
end;
$$;

-- Un compte suspendu ne modifie plus ses pages ni sa photo de profil.
create or replace function public.refuse_if_blocked()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is not null and public.is_blocked() then
    raise exception 'Ton compte est suspendu pour 24 heures : trop d''actions d''un coup. Contacte l''administrateur de l''app.'
      using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function public.refuse_if_blocked() from public, anon, authenticated;

drop trigger if exists answers_blocked_update on public.answers;
create trigger answers_blocked_update before update on public.answers
  for each row execute function public.refuse_if_blocked();
drop trigger if exists profiles_blocked_update on public.profiles;
create trigger profiles_blocked_update before update on public.profiles
  for each row execute function public.refuse_if_blocked();

-- Fichiers : un compte suspendu n'envoie plus rien.
drop policy if exists "rmth envoyer des fichiers" on storage.objects;
create policy "rmth envoyer des fichiers" on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and public.can_upload_folder((storage.foldername(name))[1]) and not public.is_blocked());

-- ---------------------------------------------------------------------------
-- Fonctions de famille : comptées, et sans message qui renseigne un robot.
-- ---------------------------------------------------------------------------

-- Rejoindre avec un code : un code faux ne lève plus d'erreur (elle annulerait le comptage) ;
-- la fonction renvoie 0 et l'app affiche le message.
create or replace function public.join_family_with_code(p_code text)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  fid bigint;
begin
  if auth.uid() is null then raise exception 'Connexion requise' using errcode = '28000'; end if;
  perform public.rate_hit('join');
  select c.family_id into fid from public.family_codes c
  where c.code = upper(replace(btrim(p_code), ' ', '')) and c.expires_at > now();
  if fid is null then return 0; end if;
  if public.is_family_member(fid) then
    raise exception 'Tu fais déjà partie de cette famille' using errcode = '23505';
  end if;
  insert into public.family_members (family_id, user_id) values (fid, auth.uid());
  delete from public.invitations i where i.family_id = fid and i.invitee_id = auth.uid();
  return fid;
end;
$$;

-- Inviter par code lecteur : renvoie 'ok', 'inconnu' ou 'deja' (même raison que plus haut).
drop function if exists public.invite_to_family(bigint, text);
create function public.invite_to_family(p_family_id bigint, p_reader_code text)
returns text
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
  perform public.rate_hit('invite');
  select p.id into target from public.profiles p
  where p.reader_code = upper(replace(btrim(p_reader_code), ' ', ''));
  if target is null then return 'inconnu'; end if;
  if target = me or exists (
    select 1 from public.family_members m where m.family_id = p_family_id and m.user_id = target
  ) then
    return 'deja';
  end if;
  insert into public.invitations (family_id, inviter_id, invitee_id)
  values (p_family_id, me, target)
  on conflict (family_id, invitee_id) do nothing;
  return 'ok';
end;
$$;
revoke all on function public.invite_to_family(bigint, text) from public, anon;
grant execute on function public.invite_to_family(bigint, text) to authenticated;

create or replace function public.create_family(p_name text)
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
  perform public.rate_hit('create_family');
  insert into public.families (name, owner_id) values (btrim(p_name), me) returning id into new_id;
  insert into public.family_members (family_id, user_id) values (new_id, me);
  return new_id;
end;
$$;

create or replace function public.family_code(p_family_id bigint)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  result text;
begin
  if coalesce(public.my_role_in(p_family_id), 'reader') = 'reader' then
    raise exception 'Tu ne peux pas inviter dans cette famille' using errcode = '42501';
  end if;
  perform public.rate_hit('family_code');
  select c.code into result from public.family_codes c
  where c.family_id = p_family_id and c.expires_at > now() + interval '1 day'
  order by c.expires_at desc limit 1;
  if result is not null then return result; end if;
  loop
    result := public.random_code(8);
    exit when not exists (select 1 from public.family_codes c where c.code = result);
  end loop;
  insert into public.family_codes (code, family_id, created_by) values (result, p_family_id, auth.uid());
  return result;
end;
$$;

-- ---------------------------------------------------------------------------
-- Administrateur : alertes et déblocage
-- ---------------------------------------------------------------------------

create or replace function public.admin_alerts()
returns table (id bigint, user_id uuid, who text, action text, hits integer, created_at timestamptz,
               handled_at timestamptz, blocked_until timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then
    raise exception 'Réservé à l''administrateur' using errcode = '42501';
  end if;
  return query
  select a.id, a.user_id,
         coalesce(nullif(btrim(coalesce(p.firstname, '') || ' ' || coalesce(p.lastname, '')), ''), 'Sans nom')
           || ' (code ' || coalesce(p.reader_code, '?') || ')',
         a.action, a.hits, a.created_at, a.handled_at,
         (select b.until from public.account_blocks b where b.user_id = a.user_id and b.until > now())
  from public.security_alerts a
  left join public.profiles p on p.id = a.user_id
  order by a.created_at desc
  limit 100;
end;
$$;

create or replace function public.admin_unblock(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then
    raise exception 'Réservé à l''administrateur' using errcode = '42501';
  end if;
  delete from public.account_blocks b where b.user_id = p_user_id;
  delete from public.rate_events e where e.user_id = p_user_id;
  update public.security_alerts a set handled_at = now() where a.user_id = p_user_id and a.handled_at is null;
end;
$$;

-- Nombre d'alertes non traitées depuis une date (notification de l'administrateur).
create or replace function public.admin_new_alerts(p_since timestamptz)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select case when public.is_app_admin() then
    (select count(*)::integer from public.security_alerts a where a.handled_at is null and a.created_at > p_since)
  else 0 end;
$$;

revoke all on function public.admin_alerts(), public.admin_unblock(uuid), public.admin_new_alerts(timestamptz)
  from public, anon;
grant execute on function public.admin_alerts(), public.admin_unblock(uuid), public.admin_new_alerts(timestamptz)
  to authenticated;
