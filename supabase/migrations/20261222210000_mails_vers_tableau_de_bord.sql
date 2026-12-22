-- L'administration a quitté l'app : les e-mails d'alerte renvoient vers le tableau de bord.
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
          || chr(10) || chr(10) || 'Le texte signalé est à lire sur le tableau de bord : https://dash.snibaw.pages.dev');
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
          || chr(10) || 'Place par compte : https://dash.snibaw.pages.dev');
    else
      null;
  end case;
  return null;
exception when others then
  raise warning 'mail_on_event : %', sqlerrm;
  return null;
end;
$$;
