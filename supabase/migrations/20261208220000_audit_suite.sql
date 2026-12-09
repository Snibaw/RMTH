-- Suite de l'audit du 8 décembre (réponses de Snibaw).
-- Photos et voix : 10 Mo par compte au total, au-delà un simple message (plus de suspension).
-- La suspension 24 h est réservée aux activités suspectes : plus de 10 Mo envoyés en une journée,
-- plus de 50 fichiers en 10 minutes, rafales d'actions (robot, aspiration de données).

-- ---------------------------------------------------------------------------
-- Limite de place : message, sans suspension ; suspension si 10 Mo en 24 h
-- ---------------------------------------------------------------------------

create or replace function public.media_bytes_last_day(p_owner uuid)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(sum((o.metadata ->> 'size')::bigint), 0)::bigint
  from storage.objects o
  where o.bucket_id = 'media' and o.name like p_owner::text || '/%' and o.created_at > now() - interval '24 hours';
$$;
revoke all on function public.media_bytes_last_day(uuid) from public, anon, authenticated;

-- Renvoie {status: 'ok' | 'full' | 'blocked', used, limit}.
create or replace function public.request_media_space(p_incoming bigint default 0)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  incoming bigint := greatest(coalesce(p_incoming, 0), 0);
  used bigint;
  lim bigint;
  today bigint;
begin
  if me is null then raise exception 'Connexion requise' using errcode = '28000'; end if;
  used := public.media_usage_bytes(me);
  lim := public.media_limit_bytes(me);
  if public.is_blocked(me) then
    return jsonb_build_object('status', 'blocked', 'used', used, 'limit', lim);
  end if;
  if used + incoming > lim then
    return jsonb_build_object('status', 'full', 'used', used, 'limit', lim);
  end if;
  -- Activité suspecte : plus de 10 Mo envoyés en une journée (hors administrateur).
  today := public.media_bytes_last_day(me);
  if today + incoming > 10485760 and not exists (select 1 from public.app_admins a where a.user_id = me) then
    insert into public.account_blocks (user_id, until, reason)
    values (me, now() + interval '24 hours', 'media_day')
    on conflict (user_id) do update set until = excluded.until, reason = excluded.reason, created_at = now();
    insert into public.security_alerts (user_id, action, hits)
    values (me, 'media_day', ceil((today + incoming) / 1048576.0)::integer);
    return jsonb_build_object('status', 'blocked', 'used', used, 'limit', lim);
  end if;
  return jsonb_build_object('status', 'ok', 'used', used, 'limit', lim);
end;
$$;
revoke all on function public.request_media_space(bigint) from public, anon;
grant execute on function public.request_media_space(bigint) to authenticated;

-- Débloquer ne donne plus de place : seulement lever la suspension.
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

-- ---------------------------------------------------------------------------
-- Seuils : 50 fichiers en 10 minutes ; brouillons comptés ; codes de famille refusés sans suspension
-- ---------------------------------------------------------------------------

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
    ('drafts', 100, interval '10 minutes'),
    ('custom_questions', 30, interval '1 hour'),
    ('media', 50, interval '10 minutes'),
    ('reports', 20, interval '1 hour'),
    ('feedback', 20, interval '1 hour'),
    ('crash_reports', 50, interval '1 hour'),
    ('invite', 30, interval '1 hour'),
    ('join', 10, interval '1 hour'),
    ('family_preview', 20, interval '1 hour'),
    ('family_code', 30, interval '1 hour'),
    ('create_family', 10, interval '1 hour')
  ) as l(a, m, w) on l.a = p_action;
$$;
revoke all on function public.rate_limit_for(text) from public, anon, authenticated;

-- Actions où trop d'essais sont refusés sans suspendre le compte (un proche qui se trompe de code).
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
  blocked boolean;
begin
  if me is null then return; end if;  -- serveur, scripts, cascades
  blocked := public.is_blocked(me);
  if blocked and p_action <> 'feedback' then
    raise exception 'Ton compte est suspendu pour 24 heures. Pour prévenir l''administrateur, passe par Réglages › « Une idée, un souci ? ».'
      using errcode = '42501';
  end if;
  select * into lim from public.rate_limit_for(p_action);
  select count(*) into hits from public.rate_events e
  where e.user_id = me and e.action = p_action and e.at > now() - lim.time_window;
  if (blocked or p_action in ('join', 'family_preview')) and hits >= lim.max_hits then
    raise exception 'Trop d''essais d''un coup : réessaie dans une heure.' using errcode = '42501';
  end if;
  insert into public.rate_events (user_id, action) values (me, p_action);
  hits := hits + 1;
  if hits > lim.max_hits and not blocked then
    insert into public.account_blocks (user_id, until, reason)
    values (me, now() + interval '24 hours', p_action)
    on conflict (user_id) do update set until = excluded.until, reason = excluded.reason, created_at = now();
    insert into public.security_alerts (user_id, action, hits) values (me, p_action, hits);
  end if;
  if random() < 0.02 then
    delete from public.rate_events e where e.at < now() - interval '1 day';
  end if;
end;
$$;
revoke all on function public.rate_hit(text) from public, anon, authenticated;

-- Brouillons : l'app les enregistre en continu (upsert) ; seuls les NOUVEAUX brouillons sont
-- comptés, et pas plus de 2 000 par compte (il y a moins de 600 questions).
create or replace function public.limit_drafts()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (select 1 from public.drafts d where d.user_id = new.user_id and d.question_key = new.question_key) then
    if public.is_blocked() then
      raise exception 'Ton compte est suspendu pour 24 heures.' using errcode = '42501';
    end if;
    return new;
  end if;
  perform public.rate_hit('drafts');
  if (select count(*) from public.drafts d where d.user_id = new.user_id) >= 2000 then
    raise exception 'Trop de brouillons' using errcode = '54000';
  end if;
  return new;
end;
$$;
revoke all on function public.limit_drafts() from public, anon, authenticated;
drop trigger if exists drafts_limit on public.drafts;
create trigger drafts_limit before insert on public.drafts
  for each row execute function public.limit_drafts();

-- Un compte suspendu ne modifie plus non plus ses brouillons, réactions ni parentés.
do $$
declare
  t text;
begin
  foreach t in array array['drafts', 'reactions', 'relations', 'media']
  loop
    execute format('drop trigger if exists %I on public.%I', t || '_blocked_update', t);
    execute format('create trigger %I before update on public.%I for each row execute function public.refuse_if_blocked()',
                   t || '_blocked_update', t);
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- Tailles maximales des champs encore libres
-- ---------------------------------------------------------------------------

alter table public.profiles drop constraint if exists profiles_traits_len;
alter table public.profiles add constraint profiles_traits_len
  check (cardinality(traits) <= 20 and char_length(array_to_string(traits, '|')) <= 1000) not valid;
alter table public.reports drop constraint if exists reports_text_len;
alter table public.reports add constraint reports_text_len check (char_length(reported_text) <= 20000) not valid;
alter table public.drafts drop constraint if exists drafts_key_range;
alter table public.drafts add constraint drafts_key_range check (abs(question_key) < 10000000000) not valid;

-- ---------------------------------------------------------------------------
-- Réactions et parentés : on ne les déplace pas vers une page ou une personne hors de ses familles
-- ---------------------------------------------------------------------------

drop policy if exists "changer sa réaction" on public.reactions;
create policy "changer sa réaction" on public.reactions for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()) and public.can_read_answer_id(answer_id));

drop policy if exists "changer mes parentés" on public.relations;
create policy "changer mes parentés" on public.relations for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()) and public.shares_family_with(related_id));

-- ---------------------------------------------------------------------------
-- Rejoindre une famille : aperçu avant d'entrer, et annonce aux membres
-- ---------------------------------------------------------------------------

-- Nom de la famille et prénoms des membres pour un code valable (null sinon).
create or replace function public.family_preview(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  fid bigint;
begin
  if auth.uid() is null then raise exception 'Connexion requise' using errcode = '28000'; end if;
  perform public.rate_hit('family_preview');
  select c.family_id into fid from public.family_codes c
  where c.code = upper(replace(btrim(p_code), ' ', '')) and c.expires_at > now();
  if fid is null then return null; end if;
  return jsonb_build_object(
    'name', (select f.name from public.families f where f.id = fid),
    'members', coalesce((
      select jsonb_agg(nullif(btrim(p.firstname), '') order by m.joined_at)
      from public.family_members m join public.profiles p on p.id = m.user_id
      where m.family_id = fid and btrim(p.firstname) <> ''
    ), '[]'::jsonb),
    'already', public.is_family_member(fid),
    -- Pages « toutes mes familles » qui deviendront lisibles par cette famille.
    'shared_pages', (select count(*) from public.answers a
                     where a.user_id = auth.uid() and a.deleted_at is null and a.visibility = 'families'
                       and a.recipient_id is null)
  );
end;
$$;
revoke all on function public.family_preview(text) from public, anon;
grant execute on function public.family_preview(text) to authenticated;

-- Fil d'activité : « X a rejoint la famille » en plus.
create or replace function public.my_activity(p_since timestamptz default now() - interval '30 days', p_limit integer default 100)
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
    select 'page'::text, a.user_id, a.id, a.question_id, a.custom_question_id, null::bigint, null::text, a.updated_at
    from public.answers a, me
    where a.user_id <> me.id and a.deleted_at is null and a.updated_at > p_since
    union all
    select 'reaction', r.user_id, a.id, a.question_id, a.custom_question_id, null, r.kind, r.created_at
    from public.reactions r join public.answers a on a.id = r.answer_id, me
    where a.user_id = me.id and r.user_id <> me.id and r.created_at > p_since
    union all
    select case when c.is_version then 'version' else 'comment' end, c.user_id, a.id, a.question_id,
           a.custom_question_id, null, left(c.text, 140), c.created_at
    from public.comments c join public.answers a on a.id = c.answer_id, me
    where c.user_id <> me.id and c.created_at > p_since
      and (a.user_id = me.id or exists (
        select 1 from public.comments mine where mine.answer_id = a.id and mine.user_id = me.id))
    union all
    select 'question', q.asker_id, null, null, q.id, null, q.text, q.created_at
    from public.custom_questions q, me
    where q.target_id = me.id and q.asker_id <> me.id and q.created_at > p_since
    union all
    select 'answered', a.user_id, a.id, null, a.custom_question_id, null, q.text, a.created_at
    from public.answers a join public.custom_questions q on q.id = a.custom_question_id, me
    where q.asker_id = me.id and a.user_id <> me.id and a.created_at > p_since and a.deleted_at is null
    union all
    select 'mention', a.user_id, a.id, a.question_id, a.custom_question_id, null, null, a.updated_at
    from public.answers a, me
    where me.id = any (a.mentions) and a.user_id <> me.id and a.updated_at > p_since and a.deleted_at is null
    union all
    select 'capsule', a.user_id, a.id, a.question_id, a.custom_question_id, null, null, a.sealed_until
    from public.answers a, me
    where a.sealed_until is not null and a.sealed_until > p_since and a.sealed_until <= now() and a.user_id <> me.id
    union all
    select 'invitation', i.inviter_id, null, null, null, i.family_id, null, i.created_at
    from public.invitations i, me
    where i.invitee_id = me.id and i.created_at > p_since
    union all
    -- arrivées dans mes familles
    select 'join', m.user_id, null, null, null, m.family_id, f.name, m.joined_at
    from public.family_members m join public.families f on f.id = m.family_id, me
    where m.user_id <> me.id and m.joined_at > p_since
  ) events (kind, actor_id, answer_id, question_id, custom_question_id, family_id, detail, created_at)
  order by created_at desc
  limit p_limit;
$$;

-- ---------------------------------------------------------------------------
-- Administration : taille de la base (offre gratuite : 500 Mo)
-- ---------------------------------------------------------------------------

drop function if exists public.admin_storage();
create function public.admin_storage()
returns table (used_bytes bigint, files bigint, open_reports bigint, crashes_7d bigint, db_bytes bigint)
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
    select
      coalesce((select sum(coalesce((o.metadata ->> 'size')::bigint, 0)) from storage.objects o), 0)::bigint,
      (select count(*) from storage.objects o)::bigint,
      (select count(*) from public.reports r where r.status = 'open')::bigint,
      (select count(*) from public.crash_reports c where c.created_at > now() - interval '7 days')::bigint,
      pg_catalog.pg_database_size(pg_catalog.current_database())::bigint;
end;
$$;

-- ---------------------------------------------------------------------------
-- Droits des fonctions : rien pour anon ; les aides internes fermées aux comptes
-- ---------------------------------------------------------------------------

do $$
declare
  f record;
begin
  for f in
    select p.oid::regprocedure as sig, p.proname
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prokind = 'f'
  loop
    execute format('revoke execute on function %s from public, anon', f.sig);
    if f.proname in ('housekeeping', 'media_usage_bytes', 'media_limit_bytes', 'media_bytes_last_day',
                     'rate_hit', 'rate_limit_for', 'random_code', 'new_reader_code', 'handle_new_user',
                     'count_write', 'refuse_if_blocked', 'check_answer_targets', 'limit_drafts',
                     'bump_catalog_version', 'touch_updated_at') then
      execute format('revoke execute on function %s from authenticated', f.sig);
    else
      execute format('grant execute on function %s to authenticated', f.sig);
    end if;
  end loop;
end;
$$;

-- is_blocked : chacun ne peut connaître que son propre état.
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
      and ((select auth.uid()) is null or b.user_id = (select auth.uid()) or public.is_app_admin())
  );
$$;
