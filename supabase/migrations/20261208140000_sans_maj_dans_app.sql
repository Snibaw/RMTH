-- La mise à jour proposée dans l'app est abandonnée (Snibaw envoie l'APK au groupe famille).
-- Le bucket « releases », vide, reste en place : le supprimer en SQL n'est pas permis par Supabase.
delete from public.app_config where key = 'latest_app';
