-- Réactions sur les post-it et leurs réponses, avec les mêmes emojis que sous une page.

create table public.comment_reactions (
  comment_id bigint not null references public.comments (id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('coeur', 'rire', 'larme', 'merci', 'bravo')),
  created_at timestamptz not null default now(),
  primary key (comment_id, user_id)
);
create index comment_reactions_user_idx on public.comment_reactions (user_id);
alter table public.comment_reactions enable row level security;
revoke all on public.comment_reactions from anon, authenticated;
grant select, insert, update, delete on public.comment_reactions to authenticated;

-- On voit les réactions des post-it qu'on peut lire : la sous-requête passe par les règles
-- de lecture de « comments » (page lisible, post-it non signalé par soi).
create policy "réactions de post-it visibles" on public.comment_reactions for select to authenticated
  using (exists (select 1 from public.comments c where c.id = comment_id));
create policy "réagir à un post-it" on public.comment_reactions for insert to authenticated
  with check (user_id = (select auth.uid())
    and exists (select 1 from public.comments c where c.id = comment_id and c.user_id <> (select auth.uid())));
create policy "changer sa réaction à un post-it" on public.comment_reactions for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid())
    and exists (select 1 from public.comments c where c.id = comment_id and c.user_id <> (select auth.uid())));
create policy "retirer sa réaction à un post-it" on public.comment_reactions for delete to authenticated
  using (user_id = (select auth.uid()));
create policy "pas de banni" on public.comment_reactions as restrictive for all to authenticated
  using ((select not public.am_i_banned())) with check ((select not public.am_i_banned()));

-- Mêmes garde-fous que les réactions de page : pas de compte démo, limite anti-rafale, compte suspendu.
create trigger pas_de_demo before insert or update or delete on public.comment_reactions
  for each row execute function public.refuse_demo();
create trigger comment_reactions_rate before insert on public.comment_reactions
  for each row execute function public.count_write();
create trigger comment_reactions_blocked_update before update on public.comment_reactions
  for each row execute function public.refuse_if_blocked();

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
    ('comment_reactions', 200, interval '10 minutes'),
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

-- Fil d'activité : l'auteur du post-it voit qui a réagi.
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
    select 'comment_reaction', r.user_id, a.id, a.question_id, a.custom_question_id, null, r.kind, r.created_at
    from public.comment_reactions r
    join public.comments c on c.id = r.comment_id
    join public.answers a on a.id = c.answer_id, me
    where c.user_id = me.id and r.user_id <> me.id and r.created_at > p_since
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

-- Réveil du téléphone de l'auteur du post-it.
create or replace function public.push_on_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  users uuid[];
begin
  case tg_table_name
    when 'answers' then
      if new.deleted_at is null then users := public.push_family_of(new.user_id); end if;
    when 'reactions' then
      select array[a.user_id] into users from public.answers a where a.id = new.answer_id;
    when 'comment_reactions' then
      select array[c.user_id] into users from public.comments c
      where c.id = new.comment_id and c.user_id <> new.user_id;
    when 'comments' then
      select array_agg(distinct x.user_id) into users from (
        select a.user_id from public.answers a where a.id = new.answer_id
        union select c.user_id from public.comments c where c.answer_id = new.answer_id
      ) x where x.user_id <> new.user_id;
    when 'custom_questions' then
      users := array[new.target_id];
    when 'invitations' then
      users := array[new.invitee_id];
    when 'family_members' then
      select array_agg(m.user_id) into users from public.family_members m
      where m.family_id = new.family_id and m.user_id <> new.user_id;
    when 'security_alerts', 'feedback', 'quota_hits' then
      users := public.push_admins();
    else
      users := null;
  end case;
  perform public.push_wake(users);
  return null;
exception when others then
  raise warning 'push_on_event : %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.push_on_event() from public, anon, authenticated;
create trigger comment_reactions_push after insert on public.comment_reactions
  for each row execute function public.push_on_event();
