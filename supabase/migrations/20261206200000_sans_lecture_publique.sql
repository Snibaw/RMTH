-- Décision 2026-12-06 : pas de lecture sans l'app. On retire les liens de lecture publics
-- (rien n'est plus lisible sans compte).
drop function if exists public.public_book(text);
drop table if exists public.share_links;
