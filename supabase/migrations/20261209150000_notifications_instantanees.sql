-- Notifications instantanées (Firebase Cloud Messaging).
--
-- Principe : quand il se passe quelque chose (page, réaction, petit mot, question, invitation,
-- arrivée dans une famille, alerte ou idée pour l'administrateur), le serveur « réveille » les
-- téléphones concernés par un message VIDE envoyé par l'Edge Function push. Le téléphone fait
-- alors lui-même la vérification habituelle (my_activity…) et affiche les notifications selon
-- ses réglages. Aucun texte du livre ne passe par Google.

create extension if not exists pg_net with schema extensions;

-- ---------------------------------------------------------------------------
-- Téléphones des lecteurs
-- ---------------------------------------------------------------------------

create table if not exists public.push_tokens (
  token text primary key check (char_length(token) between 20 and 4096),
  user_id uuid not null references public.profiles (id) on delete cascade,
  updated_at timestamptz not null default now(),
  last_push_at timestamptz
);
create index if not exists push_tokens_user_idx on public.push_tokens (user_id);
alter table public.push_tokens enable row level security;
revoke all on public.push_tokens from anon, authenticated;

-- Un téléphone appartient au dernier compte qui s'y est connecté.
create or replace function public.register_push_token(p_token text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
begin
  if me is null then raise exception 'Connexion requise' using errcode = '28000'; end if;
  insert into public.push_tokens (token, user_id) values (p_token, me)
  on conflict (token) do update set user_id = excluded.user_id, updated_at = now();
  -- Au plus 10 téléphones par compte : les plus anciens sont oubliés.
  delete from public.push_tokens t
  where t.user_id = me and t.token in (
    select x.token from public.push_tokens x where x.user_id = me order by x.updated_at desc offset 10);
end;
$$;

create or replace function public.unregister_push_token(p_token text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.push_tokens where token = p_token and user_id = (select auth.uid());
$$;

revoke all on function public.register_push_token(text) from public, anon;
revoke all on function public.unregister_push_token(text) from public, anon;
grant execute on function public.register_push_token(text) to authenticated;
grant execute on function public.unregister_push_token(text) to authenticated;

-- ---------------------------------------------------------------------------
-- Réglage privé : secret partagé avec l'Edge Function (écrit par le workflow de déploiement)
-- ---------------------------------------------------------------------------

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
create table if not exists private.settings (
  key text primary key,
  value text not null
);
revoke all on private.settings from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Réveil des téléphones
-- ---------------------------------------------------------------------------

-- Réveille les téléphones de ces comptes. Au plus un réveil toutes les 10 secondes par
-- téléphone (une rafale de réactions ne fait qu'une notification). Ne bloque jamais l'écriture.
create or replace function public.push_wake(p_users uuid[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  secret text;
  tokens text[];
begin
  if p_users is null or cardinality(p_users) = 0 then return; end if;
  select value into secret from private.settings where key = 'push_hook_secret';
  if secret is null then return; end if; -- Firebase pas encore configuré
  with picked as (
    update public.push_tokens t set last_push_at = now()
    where t.user_id = any (p_users)
      and t.user_id is distinct from (select auth.uid())
      and (t.last_push_at is null or t.last_push_at < now() - interval '10 seconds')
    returning t.token
  )
  select array_agg(token) into tokens from picked;
  if tokens is null then return; end if;
  perform net.http_post(
    url := 'https://paqejdxlfjlnfszfxbem.supabase.co/functions/v1/push',
    body := jsonb_build_object('tokens', to_jsonb(tokens)),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret),
    timeout_milliseconds := 10000
  );
exception when others then
  raise warning 'push_wake : %', sqlerrm;
end;
$$;

-- Les autres membres des familles d'un lecteur.
create or replace function public.push_family_of(p_user uuid)
returns uuid[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(distinct o.user_id), '{}')
  from public.family_members m
  join public.family_members o on o.family_id = m.family_id and o.user_id <> p_user
  where m.user_id = p_user;
$$;

create or replace function public.push_admins()
returns uuid[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(a.user_id), '{}') from public.app_admins a;
$$;

-- Un seul déclencheur pour toutes les tables : choisit qui réveiller.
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
    when 'security_alerts', 'feedback' then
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

drop trigger if exists answers_push on public.answers;
create trigger answers_push after insert or update of text on public.answers
  for each row execute function public.push_on_event();
drop trigger if exists reactions_push on public.reactions;
create trigger reactions_push after insert on public.reactions
  for each row execute function public.push_on_event();
drop trigger if exists comments_push on public.comments;
create trigger comments_push after insert on public.comments
  for each row execute function public.push_on_event();
drop trigger if exists custom_questions_push on public.custom_questions;
create trigger custom_questions_push after insert on public.custom_questions
  for each row execute function public.push_on_event();
drop trigger if exists invitations_push on public.invitations;
create trigger invitations_push after insert on public.invitations
  for each row execute function public.push_on_event();
drop trigger if exists family_members_push on public.family_members;
create trigger family_members_push after insert on public.family_members
  for each row execute function public.push_on_event();
drop trigger if exists security_alerts_push on public.security_alerts;
create trigger security_alerts_push after insert on public.security_alerts
  for each row execute function public.push_on_event();
drop trigger if exists feedback_push on public.feedback;
create trigger feedback_push after insert on public.feedback
  for each row execute function public.push_on_event();

-- Fonctions internes : fermées aux comptes.
revoke all on function public.push_wake(uuid[]) from public, anon, authenticated;
revoke all on function public.push_family_of(uuid) from public, anon, authenticated;
revoke all on function public.push_admins() from public, anon, authenticated;
revoke all on function public.push_on_event() from public, anon, authenticated;
