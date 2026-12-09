-- « Une idée, un souci ? » prend la forme d'un e-mail : un titre (objet de l'alerte) et un message long.
-- Et « Vider la liste » des plantages : Supabase refuse un DELETE sans WHERE (code 21000).

alter table public.feedback add column if not exists title text
  check (title is null or char_length(title) <= 150);
alter table public.feedback drop constraint if exists feedback_message_check;
alter table public.feedback add constraint feedback_message_check
  check (char_length(btrim(message)) between 1 and 20000);

drop function if exists public.admin_feedback();
create function public.admin_feedback()
returns table (id bigint, created_at timestamptz, title text, message text, app_version text, device text, who text)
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
    select f.id, f.created_at, coalesce(f.title, ''), f.message, coalesce(f.app_version, ''), coalesce(f.device, ''),
           coalesce(nullif(btrim(coalesce(p.firstname, '') || ' ' || coalesce(p.lastname, '')), ''), 'Sans nom')
    from public.feedback f
    left join public.profiles p on p.id = f.user_id
    order by f.created_at desc
    limit 100;
end;
$$;
revoke all on function public.admin_feedback() from public, anon;
grant execute on function public.admin_feedback() to authenticated;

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
revoke all on function public.mail_on_event() from public, anon, authenticated;

create or replace function public.admin_clear_crashes()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then
    raise exception 'Réservé à l''administrateur' using errcode = '42501';
  end if;
  delete from public.crash_reports where true;
end;
$$;
