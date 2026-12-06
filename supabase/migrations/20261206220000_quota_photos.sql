-- Quota photos et voix par livre (dossier <id du livre>/ du bucket media).
-- Au-delà de media_quota_mb, l'envoi est refusé ; l'app demande alors plus de place
-- (Edge Function media-quota) et Romain reçoit un e-mail pour accepter ou refuser.
-- Chaque accord ajoute une nouvelle tranche de media_quota_mb.

insert into public.app_config (key, value) values ('media_quota_mb', '100'::jsonb)
on conflict (key) do nothing;

create table public.media_quotas (
  owner_id uuid primary key references public.profiles (id) on delete cascade,
  extra_mb integer not null default 0 check (extra_mb >= 0),
  status text not null default 'none' check (status in ('none', 'pending', 'approved', 'refused')),
  token uuid,                       -- secret des liens Accepter / Refuser de l'e-mail
  used_bytes_at_request bigint,
  requested_at timestamptz,
  decided_at timestamptz
);
alter table public.media_quotas enable row level security;
revoke all on public.media_quotas from anon, authenticated;

-- Octets occupés par un livre.
create function public.media_usage_bytes(p_owner uuid)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(sum((o.metadata ->> 'size')::bigint), 0)::bigint
  from storage.objects o
  where o.bucket_id = 'media' and o.name like p_owner::text || '/%';
$$;

-- Octets autorisés pour un livre.
create function public.media_limit_bytes(p_owner uuid)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select ((coalesce((select (value #>> '{}')::integer from public.app_config where key = 'media_quota_mb'), 100)
          + coalesce((select extra_mb from public.media_quotas where owner_id = p_owner), 0))::bigint) * 1048576;
$$;

-- On peut encore envoyer tant que le livre n'a pas atteint sa limite.
create function public.can_upload_folder(p_folder text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  owner_id uuid;
begin
  begin
    owner_id := p_folder::uuid;
  exception when others then
    return false;
  end;
  return public.can_write_for(owner_id)
    and public.media_usage_bytes(owner_id) < public.media_limit_bytes(owner_id);
end;
$$;

drop policy "rmth envoyer des fichiers" on storage.objects;
create policy "rmth envoyer des fichiers" on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and public.can_upload_folder((storage.foldername(name))[1]));

-- État de l'espace d'un livre (que l'on peut écrire) : octets utilisés, limite, demande en cours.
create function public.media_space(p_owner uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  target uuid := coalesce(p_owner, (select auth.uid()));
begin
  if target is null or not public.can_write_for(target) then
    raise exception 'Tu n''as pas le droit de faire ça.' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'used', public.media_usage_bytes(target),
    'limit', public.media_limit_bytes(target),
    'status', coalesce((select status from public.media_quotas where owner_id = target), 'none')
  );
end;
$$;

revoke all on function public.media_usage_bytes(uuid), public.media_limit_bytes(uuid),
  public.can_upload_folder(text), public.media_space(uuid) from public, anon;
grant execute on function public.can_upload_folder(text), public.media_space(uuid) to authenticated;
