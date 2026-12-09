-- Snibaw (8 décembre) : on n'entre dans une famille que sur invitation d'un membre.
-- Plus de code de famille, de QR de famille ni de lien d'invitation : rien ne peut circuler.
drop function if exists public.join_family_with_code(text);
drop function if exists public.family_code(bigint);
drop function if exists public.family_preview(text);
drop table if exists public.family_codes;
