-- 10 décembre (Snibaw), refonte :
-- 1. Une question de la semaine commune à tous, tirée d'une file d'attente ; dès le lendemain elle
--    rejoint le chapitre « Questions de la semaine ». File vide : une question existante au hasard,
--    la même pour tout le monde.
-- 2. Les lecteurs proposent des questions ; l'administrateur accepte (→ file) ou refuse.
-- 3. Bannir un compte de toute l'app (e-mail ou code lecteur) : plus aucun accès à la base ni aux
--    fichiers. Remplace le bannissement par famille du matin.

-- ---------------------------------------------------------------------------
-- 0. Retrait du bannissement par famille
-- ---------------------------------------------------------------------------

drop trigger if exists refuse_banned_member on public.family_members;
drop function if exists public.refuse_banned_member();
drop function if exists public.ban_member(bigint, uuid);
drop function if exists public.ban_from_family(bigint, text);
drop function if exists public.family_bans_list(bigint);
drop function if exists public.unban(bigint);

create or replace function public.invite_to_family(p_family_id bigint, p_reader_code text)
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

create or replace function public.accept_invitation(p_invitation_id bigint)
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
  delete from public.family_exclusions x where x.family_id = fid and x.user_id = auth.uid();
  insert into public.family_members (family_id, user_id) values (fid, auth.uid())
  on conflict do nothing;
end;
$$;

drop function if exists public.is_banned_from(bigint, uuid);
drop table if exists public.family_bans;

-- ---------------------------------------------------------------------------
-- 1. Question de la semaine
-- ---------------------------------------------------------------------------

-- Une question publiée lundi n'apparaît dans son chapitre qu'à partir de mardi.
alter table public.questions add column if not exists available_from timestamptz;

insert into public.categories (id, title, icon_background_color, page_background_color, position)
values (9000, 'Questions de la semaine', '#B8863B', '#FBF3E2', 9000)
on conflict (id) do nothing;

-- Propositions des lecteurs, qui forment aussi la file d'attente une fois acceptées.
create table if not exists public.question_suggestions (
  id bigint generated always as identity primary key,
  user_id uuid references auth.users (id) on delete set null,
  text text not null check (char_length(btrim(text)) between 5 and 300),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'refused', 'published')),
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  question_id bigint references public.questions (id) on delete set null
);
create index if not exists question_suggestions_queue on public.question_suggestions (status, decided_at, id);
alter table public.question_suggestions enable row level security;
revoke all on public.question_suggestions from anon, authenticated;

create table if not exists public.weekly_questions (
  week_start date primary key,
  question_id bigint references public.questions (id) on delete set null,
  from_queue boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.weekly_questions enable row level security;
revoke all on public.weekly_questions from anon, authenticated;

create or replace function public.current_week_start()
returns date
language sql
stable
set search_path = ''
as $$
  select date_trunc('week', now() at time zone 'Europe/Paris')::date;
$$;

-- Publie la question de la semaine si ce n'est pas encore fait (appelé chaque heure et à la demande).
create or replace function public.publish_weekly_question()
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  week date := public.current_week_start();
  qid bigint;
  s record;
begin
  select w.question_id into qid from public.weekly_questions w where w.week_start = week;
  if found and qid is not null then return qid; end if;
  perform pg_advisory_xact_lock(hashtext('rmth-question-semaine'));
  select w.question_id into qid from public.weekly_questions w where w.week_start = week;
  if found and qid is not null then return qid; end if;

  select * into s from public.question_suggestions q
  where q.status = 'accepted'
  order by q.decided_at, q.id
  limit 1;
  if s.id is not null then
    select coalesce(max(q.id), 0) + 1 into qid from public.questions q;
    insert into public.questions (id, category_id, short_title, full_title, position, available_from)
    values (
      qid, 9000,
      case when char_length(btrim(s.text)) > 60 then left(btrim(s.text), 58) || '…' else btrim(s.text) end,
      btrim(s.text),
      qid,
      ((week + 1)::timestamp at time zone 'Europe/Paris')
    );
    update public.question_suggestions set status = 'published', question_id = qid where id = s.id;
    insert into public.weekly_questions (week_start, question_id, from_queue) values (week, qid, true)
    on conflict (week_start) do update set question_id = excluded.question_id, from_queue = true;
  else
    -- File vide : une question déjà publiée au hasard, de préférence jamais tirée.
    select q.id into qid from public.questions q
    where q.available_from is null or q.available_from <= now()
    order by exists (select 1 from public.weekly_questions w where w.question_id = q.id), random()
    limit 1;
    if qid is null then return null; end if;
    insert into public.weekly_questions (week_start, question_id, from_queue) values (week, qid, false)
    on conflict (week_start) do update set question_id = excluded.question_id;
  end if;
  return qid;
end;
$$;
revoke all on function public.publish_weekly_question() from public, anon, authenticated;

-- La question de la semaine, la même pour tout le monde.
create or replace function public.weekly_question()
returns table (question_id bigint, week_start date, short_title text, full_title text, category_id bigint)
language plpgsql
security definer
set search_path = ''
as $$
declare
  qid bigint := public.publish_weekly_question();
begin
  return query
  select q.id, public.current_week_start(), q.short_title, q.full_title, q.category_id
  from public.questions q where q.id = qid;
end;
$$;
revoke all on function public.weekly_question() from public, anon;
grant execute on function public.weekly_question() to authenticated;

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('rmth-question-semaine', '5 * * * *', 'select public.publish_weekly_question()');
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. Proposer une question (5 par jour et par compte)
-- ---------------------------------------------------------------------------

create or replace function public.suggest_question(p_text text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  t text := btrim(regexp_replace(coalesce(p_text, ''), '\s+', ' ', 'g'));
begin
  if me is null then raise exception 'Connexion requise' using errcode = '28000'; end if;
  if char_length(t) < 5 then raise exception 'Ta question est trop courte' using errcode = '22023'; end if;
  if char_length(t) > 300 then raise exception 'Ta question est trop longue (300 caractères au plus)' using errcode = '22023'; end if;
  if (select count(*) from public.question_suggestions q
      where q.user_id = me and q.created_at > now() - interval '1 day') >= 5 then
    raise exception 'Tu as déjà proposé 5 questions aujourd''hui. Reviens demain !' using errcode = '42501';
  end if;
  insert into public.question_suggestions (user_id, text) values (me, t);
end;
$$;
revoke all on function public.suggest_question(text) from public, anon;
grant execute on function public.suggest_question(text) to authenticated;

create or replace function public.suggestion_mail()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.mail_admin(
    'Question proposée par ' || public.mail_who(new.user_id),
    public.mail_who(new.user_id) || ' propose :' || chr(10) || chr(10) || new.text || chr(10) || chr(10)
      || 'À accepter ou refuser dans l''app (Réglages › Signalements).');
  return null;
exception when others then
  raise warning 'suggestion_mail : %', sqlerrm;
  return null;
end;
$$;
drop trigger if exists question_suggestions_mail on public.question_suggestions;
create trigger question_suggestions_mail after insert on public.question_suggestions
  for each row execute function public.suggestion_mail();

-- Propositions en attente, puis la file (dans l'ordre), puis les dernières publiées.
create or replace function public.admin_question_suggestions()
returns table (id bigint, who text, text text, status text, created_at timestamptz, queue_rank integer)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then raise exception 'Réservé à l''administrateur' using errcode = '42501'; end if;
  return query
  select q.id,
         coalesce(nullif(btrim(concat_ws(' ', p.firstname, p.lastname)), ''), 'Lecteur ' || p.reader_code, 'Compte supprimé'),
         q.text, q.status, q.created_at,
         case when q.status = 'accepted'
              then (row_number() over (partition by q.status order by q.decided_at, q.id))::integer end
  from public.question_suggestions q
  left join public.profiles p on p.id = q.user_id
  where q.status in ('pending', 'accepted')
     or (q.status = 'published' and q.decided_at > now() - interval '60 days')
  order by case q.status when 'pending' then 0 when 'accepted' then 1 else 2 end, q.decided_at, q.id;
end;
$$;
revoke all on function public.admin_question_suggestions() from public, anon;
grant execute on function public.admin_question_suggestions() to authenticated;

-- Accepter (avec le texte éventuellement corrigé) ou refuser ; refuser retire aussi de la file.
create or replace function public.admin_decide_suggestion(p_id bigint, p_accept boolean, p_text text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t text := nullif(btrim(regexp_replace(coalesce(p_text, ''), '\s+', ' ', 'g')), '');
begin
  if not public.is_app_admin() then raise exception 'Réservé à l''administrateur' using errcode = '42501'; end if;
  update public.question_suggestions q
  set status = case when p_accept then 'accepted' else 'refused' end,
      text = coalesce(t, q.text),
      decided_at = now()
  where q.id = p_id and q.status in ('pending', 'accepted');
  if not found then raise exception 'Proposition introuvable ou déjà publiée' using errcode = 'P0002'; end if;
end;
$$;
revoke all on function public.admin_decide_suggestion(bigint, boolean, text) from public, anon;
grant execute on function public.admin_decide_suggestion(bigint, boolean, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 3. Bannir un compte de toute l'app
-- ---------------------------------------------------------------------------

create table if not exists public.banned_accounts (
  id bigint generated always as identity primary key,
  user_id uuid references auth.users (id) on delete cascade,
  email text,
  label text not null default '',
  banned_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  check (user_id is not null or email is not null)
);
create unique index if not exists banned_accounts_user on public.banned_accounts (user_id) where user_id is not null;
create unique index if not exists banned_accounts_email on public.banned_accounts (lower(email)) where email is not null;
alter table public.banned_accounts enable row level security;
revoke all on public.banned_accounts from anon, authenticated;

-- Le compte qui fait la requête est-il banni (par son compte ou par l'e-mail de son compte) ?
create or replace function public.am_i_banned()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select auth.uid()) is not null and exists (
    select 1 from public.banned_accounts b
    where b.user_id = (select auth.uid())
       or (b.email is not null and lower(b.email) = lower(coalesce((select auth.jwt()) ->> 'email', '')))
  ), false);
$$;
revoke all on function public.am_i_banned() from public;
grant execute on function public.am_i_banned() to anon, authenticated;

-- Vérifiée avant CHAQUE requête de l'API (tables et fonctions) : un banni ne reçoit plus rien.
create or replace function public.check_request()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if public.am_i_banned() then
    raise exception 'COMPTE_BANNI' using errcode = '42501', hint = 'Ce compte a été banni de l''application.';
  end if;
end;
$$;
revoke all on function public.check_request() from public;
grant execute on function public.check_request() to anon, authenticated;

do $$
begin
  alter role authenticator set pgrst.db_pre_request = 'public.check_request';
  notify pgrst, 'reload config';
exception when others then
  raise warning 'pgrst.db_pre_request non posé : %', sqlerrm;
end;
$$;

-- Deuxième verrou, au cas où : chaque table protégée refuse un banni.
do $$
declare
  t record;
begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and c.relkind = 'r' and c.relrowsecurity loop
    execute format('drop policy if exists "pas de banni" on public.%I', t.relname);
    execute format(
      'create policy "pas de banni" on public.%I as restrictive for all to authenticated '
      'using ((select not public.am_i_banned())) with check ((select not public.am_i_banned()))', t.relname);
  end loop;
  begin
    drop policy if exists "pas de banni" on storage.objects;
    create policy "pas de banni" on storage.objects as restrictive for all to authenticated
      using ((select not public.am_i_banned())) with check ((select not public.am_i_banned()));
  exception when others then
    raise warning 'storage.objects : %', sqlerrm;
  end;
end;
$$;

-- Bannir par e-mail ou code lecteur : 'ok', 'inconnu', 'admin' (un administrateur) ou 'deja'.
create or replace function public.admin_ban(p_target text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  t text := btrim(coalesce(p_target, ''));
  target uuid;
  mail text;
  name text;
begin
  if not public.is_app_admin() then raise exception 'Réservé à l''administrateur' using errcode = '42501'; end if;
  if t = '' then return 'inconnu'; end if;
  if position('@' in t) > 0 then
    mail := lower(t);
    if mail !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or length(mail) > 254 then return 'inconnu'; end if;
    select u.id into target from auth.users u where lower(u.email) = mail;
  else
    select p.id into target from public.profiles p where p.reader_code = upper(replace(t, ' ', ''));
    if target is null then return 'inconnu'; end if;
    select lower(u.email) into mail from auth.users u where u.id = target;
  end if;
  if target is not null and exists (select 1 from public.app_admins a where a.user_id = target) then
    return 'admin';
  end if;
  if exists (select 1 from public.banned_accounts b
             where (target is not null and b.user_id = target) or (mail is not null and lower(b.email) = mail)) then
    return 'deja';
  end if;
  if target is not null then
    select coalesce(nullif(btrim(concat_ws(' ', p.firstname, p.lastname)), ''), 'Lecteur ' || p.reader_code)
    into name from public.profiles p where p.id = target;
  end if;
  insert into public.banned_accounts (user_id, email, label, banned_by)
  values (target, mail, concat_ws(' · ', name, mail), auth.uid());
  -- Déconnexion : ses jetons de session ne se renouvellent plus.
  if target is not null then
    begin
      delete from auth.sessions s where s.user_id = target;
    exception when others then
      raise warning 'sessions : %', sqlerrm;
    end;
  end if;
  return 'ok';
end;
$$;
revoke all on function public.admin_ban(text) from public, anon;
grant execute on function public.admin_ban(text) to authenticated;

create or replace function public.admin_banned()
returns table (id bigint, label text, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then raise exception 'Réservé à l''administrateur' using errcode = '42501'; end if;
  return query select b.id, coalesce(nullif(b.label, ''), b.email, 'Compte'), b.created_at
  from public.banned_accounts b order by b.created_at desc;
end;
$$;
revoke all on function public.admin_banned() from public, anon;
grant execute on function public.admin_banned() to authenticated;

create or replace function public.admin_unban(p_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then raise exception 'Réservé à l''administrateur' using errcode = '42501'; end if;
  delete from public.banned_accounts b where b.id = p_id;
end;
$$;
revoke all on function public.admin_unban(bigint) from public, anon;
grant execute on function public.admin_unban(bigint) to authenticated;

-- Première question de la semaine tout de suite.
select public.publish_weekly_question();
