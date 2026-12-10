-- 10 décembre (Snibaw) : bannir quelqu'un d'une famille, par son e-mail ou son code lecteur.
-- Un banni est retiré de la famille, ses invitations en attente sont annulées, et personne ne
-- peut plus l'inviter (ni lui accepter une invitation) tant que le bannissement n'est pas levé.
-- Par e-mail, on peut bannir quelqu'un qui n'a pas encore de compte : il est bloqué dès qu'il en crée un.

create table if not exists public.family_bans (
  id bigint generated always as identity primary key,
  family_id bigint not null references public.families (id) on delete cascade,
  user_id uuid references auth.users (id) on delete cascade,
  email text,
  banned_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  check (user_id is not null or email is not null)
);
create unique index if not exists family_bans_user on public.family_bans (family_id, user_id) where user_id is not null;
create unique index if not exists family_bans_email on public.family_bans (family_id, lower(email)) where email is not null;
alter table public.family_bans enable row level security;
revoke all on public.family_bans from anon, authenticated;

-- [p_user_id] est-il banni de [p_family_id] (par son compte ou par l'e-mail de son compte) ?
create or replace function public.is_banned_from(p_family_id bigint, p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.family_bans b
    where b.family_id = p_family_id
      and (b.user_id = p_user_id
           or (b.email is not null and lower(b.email) = (select lower(u.email) from auth.users u where u.id = p_user_id)))
  );
$$;
revoke all on function public.is_banned_from(bigint, uuid) from public, anon, authenticated;

-- Bannir par e-mail ou code lecteur. Renvoie 'ok', 'inconnu' (code lecteur introuvable),
-- 'soi' (soi-même), 'createur' (le créateur de la famille) ou 'deja'.
create or replace function public.ban_from_family(p_family_id bigint, p_target text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  t text := btrim(coalesce(p_target, ''));
  target uuid;
  mail text;
begin
  if coalesce(public.my_role_in(p_family_id), '') not in ('owner', 'admin') then
    raise exception 'Seuls le créateur et les administrateurs peuvent bannir' using errcode = '42501';
  end if;
  perform public.rate_hit('invite');
  if t = '' then return 'inconnu'; end if;
  if position('@' in t) > 0 then
    mail := lower(t);
    if mail !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or length(mail) > 254 then return 'inconnu'; end if;
    select u.id into target from auth.users u where lower(u.email) = mail;
  else
    select p.id into target from public.profiles p where p.reader_code = upper(replace(t, ' ', ''));
    if target is null then return 'inconnu'; end if;
  end if;
  if target = me then return 'soi'; end if;
  if target is not null and exists (select 1 from public.families f where f.id = p_family_id and f.owner_id = target) then
    return 'createur';
  end if;
  if (target is not null and public.is_banned_from(p_family_id, target))
     or (mail is not null and exists (select 1 from public.family_bans b where b.family_id = p_family_id and lower(b.email) = mail)) then
    return 'deja';
  end if;
  insert into public.family_bans (family_id, user_id, email, banned_by) values (p_family_id, target, mail, me);
  if target is not null then
    delete from public.family_members m where m.family_id = p_family_id and m.user_id = target;
    delete from public.invitations i where i.family_id = p_family_id and i.invitee_id = target;
  end if;
  return 'ok';
end;
$$;
revoke all on function public.ban_from_family(bigint, text) from public, anon;
grant execute on function public.ban_from_family(bigint, text) to authenticated;

-- Bannir un membre directement depuis la liste des membres.
create or replace function public.ban_member(p_family_id bigint, p_user_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  code text;
begin
  select p.reader_code into code from public.profiles p where p.id = p_user_id;
  if code is null then return 'inconnu'; end if;
  return public.ban_from_family(p_family_id, code);
end;
$$;
revoke all on function public.ban_member(bigint, uuid) from public, anon;
grant execute on function public.ban_member(bigint, uuid) to authenticated;

-- Liste des bannis (créateur et administrateurs) : nom du compte s'il est connu, sinon l'e-mail saisi.
create or replace function public.family_bans_list(p_family_id bigint)
returns table (id bigint, user_id uuid, label text, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if coalesce(public.my_role_in(p_family_id), '') not in ('owner', 'admin') then
    raise exception 'Réservé au créateur et aux administrateurs' using errcode = '42501';
  end if;
  return query
  select b.id, b.user_id,
         coalesce(nullif(btrim(concat_ws(' ', p.firstname, p.lastname)), ''), b.email, 'Lecteur ' || p.reader_code),
         b.created_at
  from public.family_bans b
  left join public.profiles p on p.id = b.user_id
  where b.family_id = p_family_id
  order by b.created_at desc;
end;
$$;
revoke all on function public.family_bans_list(bigint) from public, anon;
grant execute on function public.family_bans_list(bigint) to authenticated;

create or replace function public.unban(p_ban_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  fid bigint;
begin
  select b.family_id into fid from public.family_bans b where b.id = p_ban_id;
  if fid is null then raise exception 'Bannissement introuvable' using errcode = 'P0002'; end if;
  if coalesce(public.my_role_in(fid), '') not in ('owner', 'admin') then
    raise exception 'Réservé au créateur et aux administrateurs' using errcode = '42501';
  end if;
  delete from public.family_bans b where b.id = p_ban_id;
end;
$$;
revoke all on function public.unban(bigint) from public, anon;
grant execute on function public.unban(bigint) to authenticated;

-- Inviter : un banni ne peut pas être invité ('banni').
create or replace function public.invite_to_family(p_family_id bigint, p_reader_code text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  target uuid;
begin
  if coalesce(public.my_role_in(p_family_id), 'reader') = 'reader' then
    raise exception 'Tu ne peux pas inviter dans cette famille' using errcode = '42501';
  end if;
  perform public.rate_hit('invite');
  select p.id into target from public.profiles p
  where p.reader_code = upper(replace(btrim(p_reader_code), ' ', ''));
  if target is null then return 'inconnu'; end if;
  if target = me or exists (
    select 1 from public.family_members m where m.family_id = p_family_id and m.user_id = target
  ) then
    return 'deja';
  end if;
  if public.is_banned_from(p_family_id, target) then return 'banni'; end if;
  insert into public.invitations (family_id, inviter_id, invitee_id)
  values (p_family_id, me, target)
  on conflict (family_id, invitee_id) do nothing;
  return 'ok';
end;
$$;

-- Accepter une invitation : refusé si on a été banni entre-temps.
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
  if public.is_banned_from(fid, auth.uid()) then
    raise exception 'Tu ne peux pas rejoindre cette famille' using errcode = '42501';
  end if;
  delete from public.family_exclusions x where x.family_id = fid and x.user_id = auth.uid();
  insert into public.family_members (family_id, user_id) values (fid, auth.uid())
  on conflict do nothing;
end;
$$;

-- Ceinture et bretelles : aucune ligne de membre pour un banni, quel que soit le chemin.
create or replace function public.refuse_banned_member()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.is_banned_from(new.family_id, new.user_id) then
    raise exception 'Cette personne est bannie de la famille' using errcode = '42501';
  end if;
  return new;
end;
$$;
drop trigger if exists refuse_banned_member on public.family_members;
create trigger refuse_banned_member before insert on public.family_members
for each row execute function public.refuse_banned_member();
