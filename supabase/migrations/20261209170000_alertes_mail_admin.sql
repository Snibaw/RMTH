-- Alertes de l'administrateur par e-mail, EN PLUS des notifications sur son téléphone.
-- Envoyées par l'Edge Function admin-mail (Gmail, depuis l'adresse de l'app) pour :
--   message « Une idée, un souci ? » (feedback), signalement (reports),
--   suspension / alerte de sécurité (security_alerts), limite de 10 Mo atteinte (quota_hits).
-- Jamais le contenu des pages : seulement le nom du compte, son message ou le motif du signalement.
-- Au plus 30 e-mails par heure (le reste est visible dans l'app). Ne bloque jamais l'écriture.

create schema if not exists private;
create table if not exists private.mail_log (
  id bigint generated always as identity primary key,
  subject text not null,
  at timestamptz not null default now()
);
create index if not exists mail_log_at_idx on private.mail_log (at);
revoke all on private.mail_log from public, anon, authenticated;

create or replace function public.mail_admin(p_subject text, p_text text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  secret text;
begin
  select value into secret from private.settings where key = 'mail_hook_secret';
  if secret is null then return; end if; -- Gmail pas encore configuré
  delete from private.mail_log where at < now() - interval '7 days';
  if (select count(*) from private.mail_log where at > now() - interval '1 hour') >= 30 then return; end if;
  insert into private.mail_log (subject) values (p_subject);
  perform net.http_post(
    url := 'https://paqejdxlfjlnfszfxbem.supabase.co/functions/v1/admin-mail',
    body := jsonb_build_object('subject', p_subject, 'text', p_text),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-mail-secret', secret),
    timeout_milliseconds := 15000
  );
exception when others then
  raise warning 'mail_admin : %', sqlerrm;
end;
$$;

create or replace function public.mail_who(p_user uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select nullif(btrim(coalesce(p.firstname, '') || ' ' || coalesce(p.lastname, '')), '')
     from public.profiles p where p.id = p_user),
    'Compte sans nom');
$$;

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
        'Une idée, un souci ? : message de ' || who,
        who || ' a écrit :' || chr(10) || chr(10) || new.message || chr(10) || chr(10)
          || 'Version de l''app : ' || coalesce(new.app_version, '?') || chr(10)
          || 'Appareil : ' || coalesce(new.device, '?'));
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

drop trigger if exists feedback_mail on public.feedback;
create trigger feedback_mail after insert on public.feedback
  for each row execute function public.mail_on_event();
drop trigger if exists reports_mail on public.reports;
create trigger reports_mail after insert on public.reports
  for each row execute function public.mail_on_event();
drop trigger if exists security_alerts_mail on public.security_alerts;
create trigger security_alerts_mail after insert on public.security_alerts
  for each row execute function public.mail_on_event();
drop trigger if exists quota_hits_mail on public.quota_hits;
create trigger quota_hits_mail after insert on public.quota_hits
  for each row execute function public.mail_on_event();

-- Fonctions internes : fermées aux comptes.
revoke all on function public.mail_admin(text, text) from public, anon, authenticated;
revoke all on function public.mail_who(uuid) from public, anon, authenticated;
revoke all on function public.mail_on_event() from public, anon, authenticated;
