-- « Ce qui manque » (2026-12-07) : pages racontées à voix haute, photos légendées,
-- suivi des signalements par l'administrateur, rapports de plantage et place utilisée.

-- ---------------------------------------------------------------------------
-- Page racontée à voix haute : une page est soit écrite, soit enregistrée (un seul audio).
-- Une page enregistrée n'a pas de texte et compte comme répondue.
-- ---------------------------------------------------------------------------

alter table public.answers add column if not exists told_aloud boolean not null default false;
alter table public.answers drop constraint if exists answers_text_check;
alter table public.answers add constraint answers_text_check
  check (char_length(text) <= 50000 and (told_aloud or char_length(btrim(text)) >= 1));

-- ---------------------------------------------------------------------------
-- Photos : légende et année ; enregistrements : forme de l'onde (pour le lecteur).
-- ---------------------------------------------------------------------------

alter table public.media
  add column if not exists caption text check (char_length(caption) <= 300),
  add column if not exists taken_year integer check (taken_year between 1850 and 2200),
  add column if not exists waveform smallint[] check (cardinality(waveform) <= 200);

grant update (caption, taken_year, position) on public.media to authenticated;
drop policy if exists "légender un fichier" on public.media;
create policy "légender un fichier" on public.media for update to authenticated
  using (public.owns_answer(answer_id)) with check (public.owns_answer(answer_id));

-- ---------------------------------------------------------------------------
-- Administrateurs de l'app (Snibaw) : table fermée, remplie par le déploiement
-- (secret ADMIN_EMAIL, script supabase/scripts/set_admin.py).
-- ---------------------------------------------------------------------------

create table if not exists public.app_admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.app_admins enable row level security;
revoke all on public.app_admins from anon, authenticated;

create or replace function public.is_app_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.app_admins a where a.user_id = (select auth.uid()));
$$;
grant execute on function public.is_app_admin() to authenticated;

-- ---------------------------------------------------------------------------
-- Signalements : suivis par l'administrateur ; un mot signalé disparaît aussitôt
-- pour la personne qui l'a signalé.
-- ---------------------------------------------------------------------------

alter table public.reports
  add column if not exists status text not null default 'open' check (status in ('open', 'removed', 'ignored')),
  add column if not exists handled_at timestamptz;

create or replace function public.i_reported_comment(p_comment_id bigint)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.reports r where r.comment_id = p_comment_id and r.reporter_id = (select auth.uid())
  );
$$;

drop policy if exists "mots visibles" on public.comments;
create policy "mots visibles" on public.comments for select to authenticated
  using (public.can_read_answer_id(answer_id) and not public.i_reported_comment(id));

-- Liste des signalements, pour l'administrateur seulement.
create or replace function public.admin_reports()
returns table (
  id bigint, created_at timestamptz, status text, reason text, reported_text text,
  comment_id bigint, comment_text text, comment_author text, reporter text
)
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
    select r.id, r.created_at, r.status, coalesce(r.reason, ''), coalesce(r.reported_text, ''),
           r.comment_id, c.text,
           btrim(coalesce(pa.firstname, '') || ' ' || coalesce(pa.lastname, '')),
           btrim(coalesce(pr.firstname, '') || ' ' || coalesce(pr.lastname, ''))
    from public.reports r
    left join public.comments c on c.id = r.comment_id
    left join public.profiles pa on pa.id = c.user_id
    left join public.profiles pr on pr.id = r.reporter_id
    order by (r.status = 'open') desc, r.created_at desc
    limit 200;
end;
$$;

-- « Retirer le mot » (le mot est effacé) ou « Ignorer » (le mot reste, sauf pour qui l'a signalé).
create or replace function public.admin_handle_report(p_report_id bigint, p_remove boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  cid bigint;
begin
  if not public.is_app_admin() then
    raise exception 'Réservé à l''administrateur' using errcode = '42501';
  end if;
  select r.comment_id into cid from public.reports r where r.id = p_report_id;
  if p_remove and cid is not null then
    delete from public.comments c where c.id = cid;
  end if;
  update public.reports r
  set status = case when p_remove then 'removed' else 'ignored' end, handled_at = now()
  where r.id = p_report_id or (p_remove and cid is not null and r.comment_id = cid);
end;
$$;

-- ---------------------------------------------------------------------------
-- Rapports de plantage envoyés par l'app (sans contenu des pages).
-- ---------------------------------------------------------------------------

create table if not exists public.crash_reports (
  id bigint generated always as identity primary key,
  user_id uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  app_version text check (char_length(app_version) <= 40),
  device text check (char_length(device) <= 200),
  error text not null check (char_length(error) <= 2000),
  stack text check (char_length(stack) <= 8000)
);
alter table public.crash_reports enable row level security;
revoke all on public.crash_reports from anon, authenticated;
grant insert on public.crash_reports to authenticated;
drop policy if exists "envoyer un plantage" on public.crash_reports;
create policy "envoyer un plantage" on public.crash_reports for insert to authenticated
  with check (user_id = (select auth.uid()));

create or replace function public.admin_crashes()
returns table (id bigint, created_at timestamptz, app_version text, device text, error text, stack text)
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
    select c.id, c.created_at, c.app_version, c.device, c.error, c.stack
    from public.crash_reports c order by c.created_at desc limit 100;
end;
$$;

-- Ménage : les plantages de plus de 90 jours ne servent plus.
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
  delete from public.crash_reports;
end;
$$;

-- ---------------------------------------------------------------------------
-- Place utilisée par toutes les photos et voix (offre gratuite : 1 Go).
-- ---------------------------------------------------------------------------

create or replace function public.admin_storage()
returns table (used_bytes bigint, files bigint, open_reports bigint, crashes_7d bigint)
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
    select
      coalesce((select sum(coalesce((o.metadata ->> 'size')::bigint, 0)) from storage.objects o), 0)::bigint,
      (select count(*) from storage.objects o)::bigint,
      (select count(*) from public.reports r where r.status = 'open')::bigint,
      (select count(*) from public.crash_reports c where c.created_at > now() - interval '7 days')::bigint;
end;
$$;

revoke all on function public.admin_reports(), public.admin_handle_report(bigint, boolean),
  public.admin_crashes(), public.admin_clear_crashes(), public.admin_storage(),
  public.i_reported_comment(bigint) from public, anon;
grant execute on function public.admin_reports(), public.admin_handle_report(bigint, boolean),
  public.admin_crashes(), public.admin_clear_crashes(), public.admin_storage(),
  public.i_reported_comment(bigint) to authenticated;
