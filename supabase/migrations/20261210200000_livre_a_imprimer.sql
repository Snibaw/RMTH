-- Livre de famille à imprimer : la mise en page choisie par la famille (couverture, ordre des
-- chapitres et des questions, éléments masqués, espaces, taille des photos, post-it).
-- Une ligne par famille ; tous les membres la lisent et la modifient. Les souvenirs eux-mêmes
-- ne changent pas : masquer une page ici la retire seulement du livre imprimé.

create table if not exists public.family_books (
  family_id bigint primary key references public.families (id) on delete cascade,
  layout jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid default auth.uid() references auth.users (id) on delete set null,
  constraint family_books_taille check (octet_length(layout::text) < 200000)
);

alter table public.family_books enable row level security;

drop policy if exists "lire le livre de sa famille" on public.family_books;
drop policy if exists "créer le livre de sa famille" on public.family_books;
drop policy if exists "modifier le livre de sa famille" on public.family_books;

create policy "lire le livre de sa famille" on public.family_books for select to authenticated
  using (public.is_family_member(family_id));
create policy "créer le livre de sa famille" on public.family_books for insert to authenticated
  with check (public.is_family_member(family_id) and (select not public.is_demo()));
create policy "modifier le livre de sa famille" on public.family_books for update to authenticated
  using (public.is_family_member(family_id))
  with check (public.is_family_member(family_id) and (select not public.is_demo()));

grant select, insert, update on public.family_books to authenticated;
