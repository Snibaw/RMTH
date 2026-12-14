-- Suites des audits du 14 décembre 2026 (ChatGPT + Claude).

-- ---------------------------------------------------------------------------
-- 1. Admin reconnu par e-mail : seulement si l'adresse est CONFIRMÉE
--    (depuis l'arrivée de la connexion e-mail / mot de passe).
-- ---------------------------------------------------------------------------

create or replace function public.is_app_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.app_admins a where a.user_id = (select auth.uid()))
      or exists (select 1 from auth.users u
                 join public.app_admin_emails e on e.email = lower(u.email)
                 where u.id = (select auth.uid())
                   and u.email_confirmed_at is not null
                   and not coalesce(u.is_anonymous, false));
$$;
grant execute on function public.is_app_admin() to authenticated;

-- ---------------------------------------------------------------------------
-- 2. custom_question_open_to : ne renseigne plus sur n'importe quel compte, seulement
--    sur soi ou un compte pour qui l'on écrit (même règle que l'écriture des pages).
-- ---------------------------------------------------------------------------

create or replace function public.custom_question_open_to(p_question bigint, p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select ((select auth.uid()) is null or p_user = (select auth.uid()) or public.can_write_for(p_user))
    and exists (
      select 1 from public.custom_questions c
      where c.id = p_question
        and (c.target_id = p_user
             or (c.family_ids is not null and exists (
               select 1 from public.family_members m
               where m.user_id = p_user and m.family_id = any (c.family_ids))))
    );
$$;

-- ---------------------------------------------------------------------------
-- 3. Limite anti-rafale : les MODIFICATIONS comptent aussi (texte des pages, profil).
--    last_seen_at et les autres colonnes techniques ne comptent pas.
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
    ('answer_edits', 100, interval '10 minutes'),
    ('profile_edits', 60, interval '10 minutes'),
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

create or replace function public.count_edit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.rate_hit(case tg_table_name when 'answers' then 'answer_edits' else 'profile_edits' end);
  return new;
end;
$$;
revoke all on function public.count_edit() from public, anon, authenticated;

drop trigger if exists answers_edit_rate on public.answers;
create trigger answers_edit_rate before update of text on public.answers
  for each row when (new.text is distinct from old.text) execute function public.count_edit();
drop trigger if exists profiles_edit_rate on public.profiles;
create trigger profiles_edit_rate before update of firstname, lastname, avatar_path, cover_path, birthday, traits
  on public.profiles for each row execute function public.count_edit();

-- ---------------------------------------------------------------------------
-- 4. Fil d'activité : au plus 200 lignes, quelle que soit la demande.
-- ---------------------------------------------------------------------------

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
    where (q.target_id = me.id or q.family_ids is not null) and q.asker_id <> me.id and q.created_at > p_since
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
  limit least(greatest(coalesce(p_limit, 100), 1), 200);
$$;

-- ---------------------------------------------------------------------------
-- 5. Ménage nocturne : purge de rate_events (plus seulement au hasard).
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
  delete from public.rate_events where at < now() - interval '1 day';
$$;
revoke all on function public.housekeeping() from public, anon, authenticated;
