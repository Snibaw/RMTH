-- Correctif : la policy « profils visibles » relisait public.profiles dans sa propre condition
-- (gardien du lecteur courant), d'où « infinite recursion detected in policy » (42P17) à chaque
-- lecture de profil : l'app ne pouvait plus ouvrir aucun livre. On passe par une fonction
-- SECURITY DEFINER, qui lit le gardien sans repasser par la RLS.
create or replace function public.my_guardian_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select p.guardian_id from public.profiles p where p.id = (select auth.uid());
$$;

revoke all on function public.my_guardian_id() from public, anon;
grant execute on function public.my_guardian_id() to authenticated;

drop policy if exists "profils visibles" on public.profiles;
create policy "profils visibles" on public.profiles for select to authenticated
  using (
    id = (select auth.uid())
    or public.shares_family_with(id)
    or public.has_invited_me(id)
    or guardian_id = (select auth.uid())
    or id = (select public.my_guardian_id())
  );
