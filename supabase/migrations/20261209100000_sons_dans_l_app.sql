-- 9 décembre : banc d'essai des sons retiré. Tous les sons sont livrés avec l'app ;
-- plus de choix de sons dans app_config ni de bucket « sounds » (vidé et supprimé par
-- supabase/scripts/remove_bucket.py, l'API de stockage refusant la suppression en SQL).

delete from public.app_config where key = 'sounds';

drop function if exists public.admin_set_sounds(jsonb);

drop policy if exists "sons : liste" on storage.objects;
drop policy if exists "sons : l'administrateur dépose" on storage.objects;
drop policy if exists "sons : l'administrateur remplace" on storage.objects;
drop policy if exists "sons : l'administrateur retire" on storage.objects;
