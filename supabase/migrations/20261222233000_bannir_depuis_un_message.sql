-- Tableau de bord : « Bannir » sur un message « Une idée, un souci ? ». Même bannissement que par le code lecteur.
create or replace function public.admin_ban_feedback(p_id bigint)
returns text
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then raise exception 'Réservé à l''administrateur' using errcode = '42501'; end if;
  return public.admin_ban((select p.reader_code from public.feedback f
    join public.profiles p on p.id = f.user_id where f.id = p_id));
end;
$$;
revoke all on function public.admin_ban_feedback(bigint) from public, anon;
grant execute on function public.admin_ban_feedback(bigint) to authenticated;
