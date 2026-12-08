-- Romain (8 décembre) : la détection des robots se fait sur le nombre d'actions (invitations,
-- essais de code, fichiers, pages…), pas sur le volume. La règle « 10 Mo en 24 h » est retirée :
-- la limite de 10 Mo par compte suffit pour la place. Et l'administrateur voit la place par compte.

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
    return jsonb_build_object('status', 'full', 'used', used, 'limit', lim);
  end if;
  return jsonb_build_object('status', 'ok', 'used', used, 'limit', lim);
end;
$$;
revoke all on function public.request_media_space(bigint) from public, anon;
grant execute on function public.request_media_space(bigint) to authenticated;

drop function if exists public.media_bytes_last_day(uuid);

-- Place utilisée par compte (photos et voix), du plus gros au plus petit.
create or replace function public.admin_usage()
returns table (user_id uuid, who text, used_bytes bigint, files bigint, limit_bytes bigint)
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
    select p.id,
           coalesce(nullif(btrim(coalesce(p.firstname, '') || ' ' || coalesce(p.lastname, '')), ''), 'Sans nom')
             || ' (code ' || p.reader_code || ')',
           u.bytes, u.n, public.media_limit_bytes(p.id)
    from (
      select split_part(o.name, '/', 1) as owner,
             sum(coalesce((o.metadata ->> 'size')::bigint, 0))::bigint as bytes,
             count(*)::bigint as n
      from storage.objects o
      where o.bucket_id = 'media'
      group by 1
    ) u
    join public.profiles p on p.id::text = u.owner
    order by u.bytes desc
    limit 200;
end;
$$;
revoke all on function public.admin_usage() from public, anon;
grant execute on function public.admin_usage() to authenticated;
