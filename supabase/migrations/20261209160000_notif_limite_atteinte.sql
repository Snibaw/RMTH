-- L'administrateur est prévenu quand un compte atteint sa limite de photos et voix (10 Mo).
-- Rien ne change pour la personne : elle voit toujours « Limite dépassée », sans suspension.
-- Une seule alerte par compte et par jour.

create table if not exists public.quota_hits (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now()
);
create index if not exists quota_hits_user_idx on public.quota_hits (user_id, created_at);
alter table public.quota_hits enable row level security;
revoke all on public.quota_hits from anon, authenticated;

create or replace function public.request_media_space(p_incoming bigint default 0)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  used bigint;
  lim bigint;
begin
  if me is null then raise exception 'Connexion requise' using errcode = '28000'; end if;
  used := public.media_usage_bytes(me);
  lim := public.media_limit_bytes(me);
  if public.is_blocked(me) then
    return jsonb_build_object('status', 'blocked', 'used', used, 'limit', lim);
  end if;
  if used + greatest(coalesce(p_incoming, 0), 0) > lim then
    if not exists (select 1 from public.quota_hits h
                   where h.user_id = me and h.created_at > now() - interval '24 hours') then
      insert into public.quota_hits (user_id) values (me);
    end if;
    return jsonb_build_object('status', 'full', 'used', used, 'limit', lim);
  end if;
  return jsonb_build_object('status', 'ok', 'used', used, 'limit', lim);
end;
$$;
revoke all on function public.request_media_space(bigint) from public, anon;
grant execute on function public.request_media_space(bigint) to authenticated;

-- Comptes arrivés à leur limite depuis une date (vide si on n'est pas administrateur).
create or replace function public.admin_new_quota_hits(p_since timestamptz)
returns table (who text)
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(nullif(btrim(coalesce(p.firstname, '') || ' ' || coalesce(p.lastname, '')), ''), 'Sans nom')
  from public.quota_hits h join public.profiles p on p.id = h.user_id
  where public.is_app_admin() and h.created_at > p_since
  order by h.created_at;
$$;
revoke all on function public.admin_new_quota_hits(timestamptz) from public, anon;
grant execute on function public.admin_new_quota_hits(timestamptz) to authenticated;

-- Réveil immédiat du téléphone de l'administrateur.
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

drop trigger if exists quota_hits_push on public.quota_hits;
create trigger quota_hits_push after insert on public.quota_hits
  for each row execute function public.push_on_event();
