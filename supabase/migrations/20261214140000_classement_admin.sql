-- Classement des écrivains, réservé à l'administrateur : top 10 de tous les temps
-- et top 10 de la semaine (lundi 0 h à dimanche 23 h 59, heure de Paris).
-- Une réponse compte une fois (date de création, une modification ne la recompte pas).
-- Comptes démo (anonymes) et comptes bannis exclus. À égalité, le premier à avoir
-- atteint ce nombre passe devant.

create or replace function public.admin_leaderboard(p_week boolean)
returns table (user_id uuid, who text, answers bigint, last_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  since timestamptz := case when p_week
    then date_trunc('week', now() at time zone 'Europe/Paris') at time zone 'Europe/Paris'
    else '-infinity'::timestamptz end;
begin
  if not public.is_app_admin() then
    raise exception 'Réservé à l''administrateur' using errcode = '42501';
  end if;
  return query
    select p.id,
           coalesce(nullif(btrim(concat_ws(' ', p.firstname, p.lastname)), ''), 'Lecteur ' || p.reader_code),
           count(*)::bigint,
           max(a.created_at)
    from public.answers a
    join public.profiles p on p.id = a.user_id
    join auth.users u on u.id = a.user_id
    where a.created_at >= since
      and not coalesce(u.is_anonymous, false)
      and not exists (
        select 1 from public.banned_accounts b
        where b.user_id = a.user_id
           or (b.email is not null and u.email is not null and lower(b.email) = lower(u.email)))
    group by p.id
    order by count(*) desc, max(a.created_at) asc
    limit 10;
end;
$$;
revoke all on function public.admin_leaderboard(boolean) from public, anon;
grant execute on function public.admin_leaderboard(boolean) to authenticated;
