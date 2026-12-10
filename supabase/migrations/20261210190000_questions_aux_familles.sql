-- Questions posées aux familles (10 décembre, demande de Romain).
--
-- On ne pose plus une question à un membre : on la pose à une, plusieurs ou toutes ses familles.
-- Elle arrive dans le chapitre « La famille demande » de chaque membre de ces familles.
-- Les questions qu'on se pose à soi-même (« Me poser ma propre question ») restent.
-- Les anciennes questions posées à un membre sont supprimées (avec leurs pages : phase de tests).
--
-- Aussi : le mail « Une idée, un souci ? » donne le code lecteur et l'e-mail du compte.

-- ---------------------------------------------------------------------------
-- 1. Une question vise soit une personne (soi-même), soit des familles
-- ---------------------------------------------------------------------------

alter table public.custom_questions alter column target_id drop not null;
alter table public.custom_questions add column if not exists family_ids bigint[];

delete from public.custom_questions where target_id is distinct from asker_id;

alter table public.custom_questions drop constraint if exists custom_questions_cible;
alter table public.custom_questions add constraint custom_questions_cible check (
  (target_id is not null and family_ids is null)
  or (target_id is null and family_ids is not null and cardinality(family_ids) between 1 and 50)
);
create index if not exists custom_questions_families_idx on public.custom_questions using gin (family_ids);

-- Le lecteur courant est-il membre d'au moins une de ces familles ?
create or replace function public.in_any_family(p_family_ids bigint[])
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_family_ids is not null and exists (
    select 1 from public.family_members m
    where m.user_id = (select auth.uid()) and m.family_id = any (p_family_ids)
  );
$$;
revoke all on function public.in_any_family(bigint[]) from public, anon;
grant execute on function public.in_any_family(bigint[]) to authenticated;

-- Le lecteur courant est-il membre de TOUTES ces familles ? (pour poser la question)
create or replace function public.in_all_families(p_family_ids bigint[])
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_family_ids is not null and cardinality(p_family_ids) > 0 and not exists (
    select 1 from unnest(p_family_ids) f
    where not exists (
      select 1 from public.family_members m where m.user_id = (select auth.uid()) and m.family_id = f
    )
  );
$$;
revoke all on function public.in_all_families(bigint[]) from public, anon;
grant execute on function public.in_all_families(bigint[]) to authenticated;

-- [p_user] peut-il écrire une page pour cette question ? (elle lui est posée, ou à une de ses familles)
create or replace function public.custom_question_open_to(p_question bigint, p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.custom_questions c
    where c.id = p_question
      and (c.target_id = p_user
           or (c.family_ids is not null and exists (
             select 1 from public.family_members m
             where m.user_id = p_user and m.family_id = any (c.family_ids))))
  );
$$;
revoke all on function public.custom_question_open_to(bigint, uuid) from public, anon;
grant execute on function public.custom_question_open_to(bigint, uuid) to authenticated;

drop policy if exists "questions visibles" on public.custom_questions;
drop policy if exists "poser une question" on public.custom_questions;
drop policy if exists "retirer une question" on public.custom_questions;
create policy "questions visibles" on public.custom_questions for select to authenticated
  using (asker_id = (select auth.uid()) or public.can_write_for(target_id) or public.in_any_family(family_ids));
create policy "poser une question" on public.custom_questions for insert to authenticated
  with check (
    asker_id = (select auth.uid())
    and ((target_id is not null and family_ids is null and public.can_write_for(target_id))
         or (target_id is null and public.in_all_families(family_ids)))
  );
create policy "retirer une question" on public.custom_questions for delete to authenticated
  using (asker_id = (select auth.uid()) or public.can_write_for(target_id));

-- ---------------------------------------------------------------------------
-- 2. Pages : on répond à une question posée à soi ou à une de ses familles
-- ---------------------------------------------------------------------------

drop policy if exists "écrire ses pages" on public.answers;
create policy "écrire ses pages" on public.answers for insert to authenticated
  with check (
    public.can_write_for(user_id)
    and (custom_question_id is null or public.custom_question_open_to(custom_question_id, user_id))
  );

create or replace function public.check_answer_targets()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Une page ne change pas d'auteur.
  if tg_op = 'UPDATE' and new.user_id is distinct from old.user_id then
    raise exception 'Une page ne change pas d''auteur' using errcode = '42501';
  end if;
  -- Écritures du serveur lui-même (scripts, effacements en cascade) : pas de contrôle.
  if (select auth.uid()) is null then
    return new;
  end if;
  -- Capsule : destinataire = soi ou quelqu'un d'une de ses familles.
  if new.recipient_id is not null and new.recipient_id <> new.user_id
     and (tg_op = 'INSERT' or new.recipient_id is distinct from old.recipient_id)
     and not public.shares_family_with(new.recipient_id) then
    raise exception 'Cette capsule ne peut être adressée qu''à quelqu''un de tes familles' using errcode = '42501';
  end if;
  -- Mentions : on garde seulement les proches (les autres sont retirées sans bruit).
  if new.mentions is not null and cardinality(new.mentions) > 0
     and (tg_op = 'INSERT' or new.mentions is distinct from old.mentions) then
    new.mentions := coalesce(array(
      select distinct m from unnest(new.mentions) m
      where m <> new.user_id and public.shares_family_with(m)
      limit 50
    ), '{}');
  end if;
  -- Question sur mesure : posée à l'auteur de la page, ou à une de ses familles.
  if new.custom_question_id is not null and (tg_op = 'INSERT' or new.custom_question_id is distinct from old.custom_question_id)
     and not public.custom_question_open_to(new.custom_question_id, new.user_id) then
    raise exception 'Cette question n''a pas été posée à l''auteur de la page' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.check_answer_targets() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Fil d'activité : une question posée à ma famille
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
  limit p_limit;
$$;

-- ---------------------------------------------------------------------------
-- 4. Notification : les membres des familles visées (sauf celui qui pose la question)
-- ---------------------------------------------------------------------------

create or replace function public.push_custom_question()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  users uuid[];
begin
  if new.family_ids is not null then
    select array_agg(distinct m.user_id) into users from public.family_members m
    where m.family_id = any (new.family_ids) and m.user_id <> new.asker_id;
  elsif new.target_id is distinct from new.asker_id then
    users := array[new.target_id];
  end if;
  if users is not null then
    perform public.push_wake(users);
  end if;
  return null;
exception when others then
  raise warning 'push_custom_question : %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.push_custom_question() from public, anon, authenticated;

drop trigger if exists custom_questions_push on public.custom_questions;
create trigger custom_questions_push after insert on public.custom_questions
  for each row execute function public.push_custom_question();

-- ---------------------------------------------------------------------------
-- 5. Mail « Une idée, un souci ? » : code lecteur et e-mail du compte
-- ---------------------------------------------------------------------------

create or replace function public.mail_on_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  who text;
  blocked_until timestamptz;
begin
  case tg_table_name
    when 'feedback' then
      who := public.mail_who(new.user_id);
      perform public.mail_admin(
        coalesce(nullif(btrim(new.title), ''), 'Une idée, un souci ?') || ' (' || who || ')',
        who || ' a écrit :' || chr(10) || chr(10)
          || case when nullif(btrim(new.title), '') is not null then 'Titre : ' || new.title || chr(10) || chr(10) else '' end
          || new.message || chr(10) || chr(10)
          || 'Version de l''app : ' || coalesce(new.app_version, '?') || chr(10)
          || 'Appareil : ' || coalesce(new.device, '?') || chr(10)
          || 'Code lecteur : ' || coalesce((select p.reader_code from public.profiles p where p.id = new.user_id), '?') || chr(10)
          || 'E-mail du compte : ' || coalesce(nullif((select u.email from auth.users u where u.id = new.user_id), ''),
                                                case when (select u.is_anonymous from auth.users u where u.id = new.user_id)
                                                     then '(compte démo, sans e-mail)' else '?' end));
    when 'reports' then
      who := public.mail_who(new.reporter_id);
      perform public.mail_admin(
        'Signalement de ' || who,
        who || ' a signalé ' || case when new.comment_id is not null then 'un petit mot' else 'une page' end || '.'
          || chr(10) || 'Motif : ' || coalesce(nullif(btrim(new.reason), ''), '(aucun)')
          || chr(10) || chr(10) || 'Le texte signalé est à lire dans l''app (Réglages › Signalements).');
    when 'security_alerts' then
      who := public.mail_who(new.user_id);
      select b.until into blocked_until from public.account_blocks b
      where b.user_id = new.user_id and b.until > now();
      perform public.mail_admin(
        case when blocked_until is not null then 'Compte suspendu : ' || who
             else 'Alerte de sécurité : ' || who end,
        'Activité suspecte de ' || who || ' : ' || new.hits || ' actions « ' || new.action || ' » en peu de temps.'
          || case when blocked_until is not null
               then chr(10) || 'Compte suspendu jusqu''au '
                    || to_char(blocked_until at time zone 'Europe/Paris', 'DD/MM/YYYY à HH24:MI') || ' (heure de Paris).'
               else '' end);
    when 'quota_hits' then
      who := public.mail_who(new.user_id);
      perform public.mail_admin(
        'Limite de photos et voix atteinte : ' || who,
        who || ' a atteint sa limite de photos et voix (10 Mo). Il voit « Limite dépassée », sans suspension.'
          || chr(10) || 'Place par compte : Réglages › Signalements dans l''app.');
    else
      null;
  end case;
  return null;
exception when others then
  raise warning 'mail_on_event : %', sqlerrm;
  return null;
end;
$$;

revoke all on function public.mail_on_event() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 6. Administrateur : aussi reconnu à son adresse e-mail (quel que soit le compte ouvert avec)
-- ---------------------------------------------------------------------------
-- Avant, seul l'identifiant du compte désigné au déploiement (ADMIN_EMAIL) était administrateur :
-- en ouvrant l'app avec un autre compte (une autre adresse, ou un compte e-mail créé ensuite),
-- l'onglet Administration disparaissait. Les adresses sont posées par set_admin.py.

create table if not exists public.app_admin_emails (
  email text primary key check (email = lower(btrim(email)))
);
alter table public.app_admin_emails enable row level security;
revoke all on public.app_admin_emails from anon, authenticated;

create or replace function public.is_app_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.app_admins a where a.user_id = (select auth.uid()))
      or (not coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false)
          and exists (select 1 from public.app_admin_emails e
                      where e.email = lower(coalesce((select auth.jwt()) ->> 'email', ''))));
$$;
grant execute on function public.is_app_admin() to authenticated;
