-- E-mails d'alerte : regroupés (au plus un toutes les 5 minutes), avec un lien direct vers l'alerte sur le tableau de
-- bord, et les plantages en plus. Un compte ne peut donc pas remplir la boîte de l'administrateur.

create table if not exists private.mail_queue (
  id bigint generated always as identity primary key,
  subject text not null,
  body text not null,
  at timestamptz not null default now()
);
revoke all on private.mail_queue from public, anon, authenticated;

-- Envoie en un seul e-mail tout ce qui attend, si rien n'est parti depuis 5 minutes.
create or replace function public.flush_mails()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  secret text;
  total int;
  first_subject text;
  content text;
  title text;
begin
  select value into secret from private.settings where key = 'mail_hook_secret';
  if secret is null or not exists (select 1 from private.mail_queue) then return; end if;
  if exists (select 1 from private.mail_log where at > now() - interval '5 minutes') then return; end if;
  with taken as (delete from private.mail_queue returning id, subject, body),
  numbered as (select t.*, row_number() over (order by t.id) as n from taken t)
  select count(*),
         min(subject) filter (where n = 1),
         string_agg(subject || chr(10) || chr(10) || body, chr(10) || chr(10) || '———' || chr(10) || chr(10) order by n)
           filter (where n <= 15)
    into total, first_subject, content
    from numbered;
  if total = 0 then return; end if;
  title := case when total = 1 then first_subject else total || ' alertes' end;
  if total > 15 then content := content || chr(10) || chr(10) || '… et ' || (total - 15) || ' autres sur le tableau de bord.'; end if;
  delete from private.mail_log where at < now() - interval '7 days';
  insert into private.mail_log (subject) values (title);
  perform net.http_post(
    url := 'https://paqejdxlfjlnfszfxbem.supabase.co/functions/v1/admin-mail',
    body := jsonb_build_object('subject', title, 'text', content),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-mail-secret', secret),
    timeout_milliseconds := 15000
  );
exception when others then
  raise warning 'flush_mails : %', sqlerrm;
end;
$$;

-- Mettre en attente. Le premier part dans la minute.
create or replace function public.mail_admin(p_subject text, p_text text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from private.settings where key = 'mail_hook_secret') then return; end if; -- Gmail pas configuré
  if (select count(*) from private.mail_queue) >= 200 then return; end if; -- le reste se lit sur le tableau de bord
  insert into private.mail_queue (subject, body) values (left(p_subject, 200), left(p_text, 1200));
  if not exists (select 1 from pg_catalog.pg_extension where extname = 'pg_cron') then
    perform public.flush_mails();
  end if;
exception when others then
  raise warning 'mail_admin : %', sqlerrm;
end;
$$;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('rmth-mails', '* * * * *', 'select public.flush_mails()');
  end if;
end $$;

create or replace function public.mail_on_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  who text;
  blocked_until timestamptz;
  dash constant text := 'https://dash.snibaw.pages.dev/?voir=rmth';
begin
  case tg_table_name
    when 'feedback' then
      who := public.mail_who(new.user_id);
      perform public.mail_admin(
        coalesce(nullif(btrim(new.title), ''), 'Une idée, un souci ?') || ' (' || who || ')',
        dash || ':fb-' || new.id || chr(10) || chr(10)
          || who || ' a écrit :' || chr(10) || chr(10)
          || left(new.message, 700) || chr(10) || chr(10)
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
          || chr(10) || chr(10) || dash || ':rep-' || new.id);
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
               else '' end
          || chr(10) || chr(10) || dash || ':sec-' || new.id);
    when 'quota_hits' then
      who := public.mail_who(new.user_id);
      perform public.mail_admin(
        'Limite de photos et voix atteinte : ' || who,
        who || ' a atteint sa limite de photos et voix (10 Mo). Il voit « Limite dépassée », sans suspension.'
          || chr(10) || chr(10) || dash);
    when 'crash_reports' then
      -- La même erreur ne revient pas avant un jour.
      if not exists (select 1 from public.crash_reports c
                     where c.error = new.error and c.id < new.id and c.created_at > now() - interval '1 day') then
        who := public.mail_who(new.user_id);
        perform public.mail_admin(
          'Plantage chez ' || who,
          left(new.error, 600) || chr(10) || chr(10)
            || 'Version de l''app : ' || coalesce(new.app_version, '?') || chr(10)
            || 'Appareil : ' || coalesce(new.device, '?') || chr(10) || chr(10) || dash || ':crashes');
      end if;
    else
      null;
  end case;
  return null;
exception when others then
  raise warning 'mail_on_event : %', sqlerrm;
  return null;
end;
$$;

drop trigger if exists crash_reports_mail on public.crash_reports;
create trigger crash_reports_mail after insert on public.crash_reports
  for each row execute function public.mail_on_event();

create or replace function public.suggestion_mail()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.mail_admin(
    'Question proposée par ' || public.mail_who(new.user_id),
    public.mail_who(new.user_id) || ' propose :' || chr(10) || chr(10) || left(new.text, 700) || chr(10) || chr(10)
      || 'https://dash.snibaw.pages.dev/?voir=rmth:sug-' || new.id);
  return null;
exception when others then
  raise warning 'suggestion_mail : %', sqlerrm;
  return null;
end;
$$;

revoke all on function public.flush_mails() from public, anon, authenticated;
revoke all on function public.mail_admin(text, text) from public, anon, authenticated;
revoke all on function public.mail_on_event() from public, anon, authenticated;
