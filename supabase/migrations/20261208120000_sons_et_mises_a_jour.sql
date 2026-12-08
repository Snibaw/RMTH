-- 8 décembre : banc d'essai des sons, mise à jour proposée dans l'app, dates approximatives.

-- ---------------------------------------------------------------------------
-- Sons : rangés dans le bucket public « sounds » (<emplacement>/<fichier>, ex. page/actuel.wav).
-- L'administrateur les écoute et choisit dans l'app ceux que toute la famille entend ;
-- le choix est gardé dans app_config.sounds :
--   {"page": ["page/a.wav", "page/b.wav"], "papy": ["papy/x.wav"], "papy_mode": "babble"}
-- Un emplacement absent garde le son livré avec l'app.
-- ---------------------------------------------------------------------------

insert into storage.buckets (id, name, public) values ('sounds', 'sounds', true)
on conflict (id) do update set public = true;

drop policy if exists "sons : liste" on storage.objects;
create policy "sons : liste" on storage.objects
  for select to authenticated using (bucket_id = 'sounds');

drop policy if exists "sons : l'administrateur dépose" on storage.objects;
create policy "sons : l'administrateur dépose" on storage.objects
  for insert to authenticated with check (bucket_id = 'sounds' and public.is_app_admin());

drop policy if exists "sons : l'administrateur remplace" on storage.objects;
create policy "sons : l'administrateur remplace" on storage.objects
  for update to authenticated using (bucket_id = 'sounds' and public.is_app_admin());

drop policy if exists "sons : l'administrateur retire" on storage.objects;
create policy "sons : l'administrateur retire" on storage.objects
  for delete to authenticated using (bucket_id = 'sounds' and public.is_app_admin());

-- Départ : le son de page actuel et quatre variantes un peu plus graves ou aiguës, tirés au
-- hasard pour que l'oreille ne repère plus la répétition (fichiers de supabase/sounds/).
insert into public.app_config (key, value) values ('sounds', '{
  "papy_mode": "babble",
  "page": ["page/actuel.wav", "page/actuel-variante-1.wav", "page/actuel-variante-2.wav",
           "page/actuel-variante-3.wav", "page/actuel-variante-4.wav"]
}'::jsonb)
on conflict (key) do nothing;

create or replace function public.admin_set_sounds(choice jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then
    raise exception 'réservé à l''administrateur' using errcode = '42501';
  end if;
  if jsonb_typeof(choice) <> 'object' then
    raise exception 'choix de sons invalide';
  end if;
  insert into public.app_config (key, value, updated_at) values ('sounds', choice, now())
  on conflict (key) do update set value = excluded.value, updated_at = now();
end;
$$;
revoke all on function public.admin_set_sounds(jsonb) from public, anon;
grant execute on function public.admin_set_sounds(jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- Mise à jour proposée dans l'app : la GitHub Action dépose l'APK dans le bucket public
-- « releases » et note ici sa version : {"build": 19, "version": "0.4.0", "url": "https://…"}.
-- ---------------------------------------------------------------------------

insert into storage.buckets (id, name, public) values ('releases', 'releases', true)
on conflict (id) do update set public = true;

insert into public.app_config (key, value) values ('latest_app', 'null'::jsonb)
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- Dates approximatives : « vers 1965 », « les années 60 », « été 1972 ».
-- memory_year reste l'année qui sert à ranger la frise (1960 pour les années 60).
-- ---------------------------------------------------------------------------

alter table public.answers
  add column if not exists memory_precision text not null default 'year',
  add column if not exists memory_season text;

alter table public.answers drop constraint if exists answers_memory_precision_check;
alter table public.answers add constraint answers_memory_precision_check
  check (memory_precision in ('year', 'about', 'decade'));

alter table public.answers drop constraint if exists answers_memory_season_check;
alter table public.answers add constraint answers_memory_season_check
  check (memory_season is null or memory_season in ('printemps', 'ete', 'automne', 'hiver'));

-- Synchronisation par différences : l'app ne redemande que les pages modifiées depuis sa
-- dernière synchronisation (updated_at), et la liste des ids encore lisibles pour retirer
-- celles qui ont disparu (effacées pour de bon ou plus partagées).
create index if not exists answers_updated_at_idx on public.answers (updated_at);
