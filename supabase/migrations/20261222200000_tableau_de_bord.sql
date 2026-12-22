-- Tableau de bord de l'administrateur (https://dash.snibaw.pages.dev, code dans Snibaw/FishingGame, dossier dash/).
-- Il faut aussi les heures d'ouverture pour les graphiques : une ligne par lecteur et par heure, gardée 90 jours.

create table public.activity (
  slot timestamptz not null,
  user_id uuid not null references public.profiles (id) on delete cascade,
  primary key (slot, user_id)
);
alter table public.activity enable row level security;
revoke all on public.activity from anon, authenticated;

create or replace function public.touch_me()
returns void
language sql
security definer
set search_path = ''
as $$
  update public.profiles p set last_seen_at = now() where p.id = (select auth.uid());
  insert into public.activity (slot, user_id)
    select date_trunc('hour', now()), p.id from public.profiles p where p.id = (select auth.uid())
    on conflict do nothing;
$$;

-- Comptes et fréquentation. Les jours sont coupés à l'heure du téléphone (p_tz), numérotés depuis 1970.
create function public.admin_dashboard(p_tz text default 'Europe/Paris')
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then
    raise exception 'Réservé à l''administrateur' using errcode = '42501';
  end if;
  delete from public.activity where slot < now() - interval '90 days';
  return jsonb_build_object(
    'hours', coalesce((
      select jsonb_agg(jsonb_build_object('h', x.h, 'n', x.n)) from (
        select (extract(epoch from a.slot) / 3600)::bigint as h, count(*) as n
        from public.activity a where a.slot >= now() - interval '48 hours' group by a.slot) x), '[]'::jsonb),
    'days', coalesce((
      select jsonb_agg(jsonb_build_object('d', x.d, 'n', x.n)) from (
        select ((a.slot at time zone p_tz)::date - date '1970-01-01') as d, count(distinct a.user_id) as n
        from public.activity a where a.slot >= now() - interval '31 days' group by 1) x), '[]'::jsonb),
    'users', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.last_seen_at desc) from (
        select coalesce(nullif(btrim(concat_ws(' ', p.firstname, p.lastname)), ''), 'Lecteur ' || p.reader_code) as who,
               p.reader_code, u.created_at, p.last_seen_at, coalesce(u.is_anonymous, false) as anonymous,
               (select count(*) from public.answers a where a.user_id = p.id and a.deleted_at is null) as answers,
               (select count(*) from public.family_members m where m.user_id = p.id) as families
        from public.profiles p join auth.users u on u.id = p.id
        where p.managed_family_id is null
        order by p.last_seen_at desc limit 500) x), '[]'::jsonb));
end;
$$;
revoke all on function public.admin_dashboard(text) from public, anon;
grant execute on function public.admin_dashboard(text) to authenticated;
