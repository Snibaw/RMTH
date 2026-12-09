-- Choix de Snibaw sur l'audit du 8 décembre.
-- 1. Un membre retiré ne revient plus avec le code de famille : il faut l'inviter.
-- 2. Photos et voix : 10 Mo par livre ; au-delà, le compte est suspendu et une alerte
--    arrive dans Signalements (plus d'e-mail). « Débloquer » accorde 10 Mo de plus.
-- 3. Un compte suspendu peut encore écrire à l'administrateur (« Une idée, un souci ? »).
-- 4. Les idées et soucis envoyés depuis l'app sont lisibles dans Signalements.

-- ---------------------------------------------------------------------------
-- 1. Membres retirés
-- ---------------------------------------------------------------------------

create table if not exists public.family_exclusions (
  family_id bigint not null references public.families (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (family_id, user_id)
);
alter table public.family_exclusions enable row level security;
revoke all on public.family_exclusions from anon, authenticated;

create or replace function public.remove_member(p_family_id bigint, p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if coalesce(public.my_role_in(p_family_id), '') not in ('owner', 'admin') then
    raise exception 'Seuls le créateur et les administrateurs peuvent retirer un membre' using errcode = '42501';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'Pour partir, quittez la famille' using errcode = '22023';
  end if;
  if exists (select 1 from public.families f where f.id = p_family_id and f.owner_id = p_user_id) then
    raise exception 'On ne peut pas retirer le créateur de la famille' using errcode = '42501';
  end if;
  delete from public.family_members m where m.family_id = p_family_id and m.user_id = p_user_id;
  if not found then raise exception 'Ce lecteur ne fait pas partie de la famille' using errcode = 'P0002'; end if;
  -- Il ne pourra revenir que sur invitation.
  insert into public.family_exclusions (family_id, user_id) values (p_family_id, p_user_id)
  on conflict do nothing;
end;
$$;

-- Code de famille : 0 = code faux, -1 = personne retirée de cette famille.
create or replace function public.join_family_with_code(p_code text)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  fid bigint;
begin
  if auth.uid() is null then raise exception 'Connexion requise' using errcode = '28000'; end if;
  perform public.rate_hit('join');
  select c.family_id into fid from public.family_codes c
  where c.code = upper(replace(btrim(p_code), ' ', '')) and c.expires_at > now();
  if fid is null then return 0; end if;
  if public.is_family_member(fid) then
    raise exception 'Tu fais déjà partie de cette famille' using errcode = '23505';
  end if;
  if exists (select 1 from public.family_exclusions x where x.family_id = fid and x.user_id = auth.uid()) then
    return -1;
  end if;
  insert into public.family_members (family_id, user_id) values (fid, auth.uid());
  delete from public.invitations i where i.family_id = fid and i.invitee_id = auth.uid();
  return fid;
end;
$$;

-- Une invitation acceptée lève l'exclusion.
create or replace function public.accept_invitation(p_invitation_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  fid bigint;
begin
  delete from public.invitations i
  where i.id = p_invitation_id and i.invitee_id = auth.uid()
  returning i.family_id into fid;
  if fid is null then raise exception 'Invitation introuvable' using errcode = 'P0002'; end if;
  delete from public.family_exclusions x where x.family_id = fid and x.user_id = auth.uid();
  insert into public.family_members (family_id, user_id) values (fid, auth.uid())
  on conflict do nothing;
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. Photos et voix : 10 Mo par livre, puis suspension et alerte
-- ---------------------------------------------------------------------------

update public.app_config set value = '10'::jsonb, updated_at = now() where key = 'media_quota_mb';

-- L'administrateur de l'app n'a pas de limite.
create or replace function public.media_limit_bytes(p_owner uuid)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when exists (select 1 from public.app_admins a where a.user_id = p_owner) then 1099511627776::bigint
    else ((coalesce((select (value #>> '{}')::integer from public.app_config where key = 'media_quota_mb'), 10)
          + coalesce((select extra_mb from public.media_quotas where owner_id = p_owner), 0))::bigint) * 1048576
  end;
$$;

-- Appelée par l'app avant d'envoyer des photos ou des voix (remplace l'Edge Function media-quota).
-- Renvoie {status: 'ok' | 'blocked', used, limit}. Au-delà de la limite : compte suspendu
-- 24 heures et alerte pour l'administrateur (sans lever d'erreur, pour que ce soit enregistré).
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
  if used + greatest(coalesce(p_incoming, 0), 0) <= lim then
    return jsonb_build_object('status', 'ok', 'used', used, 'limit', lim);
  end if;
  insert into public.account_blocks (user_id, until, reason)
  values (me, now() + interval '24 hours', 'media_quota')
  on conflict (user_id) do update set until = excluded.until, reason = excluded.reason, created_at = now();
  insert into public.security_alerts (user_id, action, hits)
  values (me, 'media_quota', ceil((used + greatest(coalesce(p_incoming, 0), 0)) / 1048576.0)::integer);
  return jsonb_build_object('status', 'blocked', 'used', used, 'limit', lim);
end;
$$;
revoke all on function public.request_media_space(bigint) from public, anon;
grant execute on function public.request_media_space(bigint) to authenticated;

-- Débloquer un compte arrêté par la limite lui donne 10 Mo (une tranche) de plus.
create or replace function public.admin_unblock(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  tranche integer := coalesce((select (value #>> '{}')::integer from public.app_config where key = 'media_quota_mb'), 10);
begin
  if not public.is_app_admin() then
    raise exception 'Réservé à l''administrateur' using errcode = '42501';
  end if;
  if exists (select 1 from public.security_alerts a
             where a.user_id = p_user_id and a.action = 'media_quota' and a.handled_at is null) then
    insert into public.media_quotas (owner_id, extra_mb, status, decided_at)
    values (p_user_id, tranche, 'approved', now())
    on conflict (owner_id) do update
      set extra_mb = public.media_quotas.extra_mb + tranche, status = 'approved', token = null, decided_at = now();
  end if;
  delete from public.account_blocks b where b.user_id = p_user_id;
  delete from public.rate_events e where e.user_id = p_user_id;
  update public.security_alerts a set handled_at = now() where a.user_id = p_user_id and a.handled_at is null;
end;
$$;

-- Remplacer un fichier compte aussi dans la limite, et n'est plus possible une fois suspendu.
drop policy if exists "rmth remplacer des fichiers" on storage.objects;
create policy "rmth remplacer des fichiers" on storage.objects for update to authenticated
  using (bucket_id = 'media' and public.can_write_folder((storage.foldername(name))[1]))
  with check (bucket_id = 'media' and public.can_upload_folder((storage.foldername(name))[1]) and not public.is_blocked());

-- Taille et types de fichiers acceptés (photos JPEG de l'app, voix AAC/M4A).
update storage.buckets
set file_size_limit = 10485760,
    allowed_mime_types = array['image/jpeg', 'audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac']
where id = 'media';

-- ---------------------------------------------------------------------------
-- 3. Un compte suspendu peut encore écrire à l'administrateur
-- ---------------------------------------------------------------------------

create or replace function public.rate_hit(p_action text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  lim record;
  hits integer;
  blocked boolean;
begin
  if me is null then return; end if;  -- serveur, scripts, cascades
  blocked := public.is_blocked(me);
  if blocked and p_action <> 'feedback' then
    raise exception 'Ton compte est suspendu pour 24 heures. Pour prévenir l''administrateur, passe par Réglages › « Une idée, un souci ? ».'
      using errcode = '42501';
  end if;
  select * into lim from public.rate_limit_for(p_action);
  select count(*) into hits from public.rate_events e
  where e.user_id = me and e.action = p_action and e.at > now() - lim.time_window;
  -- Compte déjà suspendu : ses messages passent, mais pas au-delà du seuil.
  if blocked and hits >= lim.max_hits then
    raise exception 'Trop de messages envoyés : réessaie plus tard.' using errcode = '42501';
  end if;
  insert into public.rate_events (user_id, action) values (me, p_action);
  hits := hits + 1;
  if hits > lim.max_hits and not blocked then
    insert into public.account_blocks (user_id, until, reason)
    values (me, now() + interval '24 hours', p_action)
    on conflict (user_id) do update set until = excluded.until, reason = excluded.reason, created_at = now();
    insert into public.security_alerts (user_id, action, hits) values (me, p_action, hits);
  end if;
  if random() < 0.02 then
    delete from public.rate_events e where e.at < now() - interval '1 day';
  end if;
end;
$$;
revoke all on function public.rate_hit(text) from public, anon, authenticated;

create or replace function public.refuse_if_blocked()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is not null and public.is_blocked() then
    raise exception 'Ton compte est suspendu pour 24 heures. Pour prévenir l''administrateur, passe par Réglages › « Une idée, un souci ? ».'
      using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function public.refuse_if_blocked() from public, anon, authenticated;

-- Tailles maximales des champs techniques des avis.
alter table public.feedback drop constraint if exists feedback_app_version_len;
alter table public.feedback add constraint feedback_app_version_len check (char_length(app_version) <= 40) not valid;
alter table public.feedback drop constraint if exists feedback_device_len;
alter table public.feedback add constraint feedback_device_len check (char_length(device) <= 200) not valid;

-- ---------------------------------------------------------------------------
-- 4. Idées et soucis, pour l'administrateur
-- ---------------------------------------------------------------------------

create or replace function public.admin_feedback()
returns table (id bigint, created_at timestamptz, message text, app_version text, device text, who text)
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
    select f.id, f.created_at, f.message, coalesce(f.app_version, ''), coalesce(f.device, ''),
           coalesce(nullif(btrim(coalesce(p.firstname, '') || ' ' || coalesce(p.lastname, '')), ''), 'Sans nom')
    from public.feedback f
    left join public.profiles p on p.id = f.user_id
    order by f.created_at desc
    limit 100;
end;
$$;

create or replace function public.admin_delete_feedback(p_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then
    raise exception 'Réservé à l''administrateur' using errcode = '42501';
  end if;
  delete from public.feedback f where f.id = p_id;
end;
$$;

-- Nombre de messages reçus depuis une date (notification de l'administrateur).
create or replace function public.admin_new_feedback(p_since timestamptz)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select case when public.is_app_admin() then
    (select count(*)::integer from public.feedback f where f.created_at > p_since)
  else 0 end;
$$;

revoke all on function public.admin_feedback(), public.admin_delete_feedback(bigint), public.admin_new_feedback(timestamptz)
  from public, anon;
grant execute on function public.admin_feedback(), public.admin_delete_feedback(bigint), public.admin_new_feedback(timestamptz)
  to authenticated;
