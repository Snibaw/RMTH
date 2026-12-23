-- Suites de l'audit de sécurité du 23 décembre 2026.
--
-- 1. Un membre retiré ne laisse plus d'invitation derrière lui : sinon un deuxième compte à lui,
--    invité avant son retrait, pouvait encore entrer dans la famille.
-- 2. Une inscription par e-mail jamais confirmée ne réserve plus l'adresse : son vrai propriétaire
--    peut ouvrir son livre avec Google.

-- ---------------------------------------------------------------------------
-- 1. Invitations
-- ---------------------------------------------------------------------------

-- Départ, retrait, compte supprimé, ou passage en « lecteur seul » : ses invitations en attente partent.
create or replace function public.drop_invitations_of_member()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and exists (
    select 1 from public.families f where f.id = old.family_id and f.owner_id = old.user_id
  ) then
    return null; -- le créateur garde toujours le droit d'inviter
  end if;
  delete from public.invitations i where i.family_id = old.family_id and i.inviter_id = old.user_id;
  return null;
end;
$$;
revoke all on function public.drop_invitations_of_member() from public, anon, authenticated;

drop trigger if exists family_members_drop_invitations on public.family_members;
create trigger family_members_drop_invitations after delete on public.family_members
  for each row execute function public.drop_invitations_of_member();
drop trigger if exists family_members_reader_drop_invitations on public.family_members;
create trigger family_members_reader_drop_invitations after update of role on public.family_members
  for each row when (new.role = 'reader' and old.role is distinct from 'reader')
  execute function public.drop_invitations_of_member();

-- Deuxième verrou : l'invitant doit encore avoir le droit d'inviter au moment de l'acceptation.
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
    and exists (
      select 1 from public.family_members m
      join public.families f on f.id = m.family_id
      where m.family_id = i.family_id and m.user_id = i.inviter_id
        and (m.role <> 'reader' or f.owner_id = m.user_id)
    )
  returning i.family_id into fid;
  if fid is null then raise exception 'Invitation introuvable' using errcode = 'P0002'; end if;
  delete from public.family_exclusions x where x.family_id = fid and x.user_id = auth.uid();
  insert into public.family_members (family_id, user_id) values (fid, auth.uid())
  on conflict do nothing;
end;
$$;

-- Invitations déjà en attente dont l'auteur n'a plus le droit d'inviter.
delete from public.invitations i
where not exists (
  select 1 from public.family_members m
  join public.families f on f.id = m.family_id
  where m.family_id = i.family_id and m.user_id = i.inviter_id
    and (m.role <> 'reader' or f.owner_id = m.user_id)
);

-- ---------------------------------------------------------------------------
-- 2. Seule une adresse confirmée compte
-- ---------------------------------------------------------------------------

create or replace function public.email_login_kind(p_email text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when exists (select 1 from auth.identities i join auth.users u on u.id = i.user_id
                 where lower(u.email) = lower(btrim(p_email)) and i.provider = 'google') then 'google'
    when exists (select 1 from auth.users u
                 where lower(u.email) = lower(btrim(p_email)) and not coalesce(u.is_anonymous, false)
                   and u.email_confirmed_at is not null) then 'email'
  end;
$$;

create or replace function public.refuse_google_on_password()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.provider = 'google' then
    if exists (select 1 from auth.users u where u.id = new.user_id
               and coalesce(u.encrypted_password, '') <> '' and not coalesce(u.is_anonymous, false)
               and u.email_confirmed_at is not null) then
      raise exception 'COMPTE_EMAIL' using errcode = '42501';
    end if;
    -- Adresse jamais confirmée : le mot de passe a pu être choisi par quelqu'un d'autre.
    -- Google prouve à qui est l'adresse, l'ancien mot de passe ne doit pas survivre.
    update auth.users u set encrypted_password = ''
    where u.id = new.user_id and u.email_confirmed_at is null and coalesce(u.encrypted_password, '') <> '';
  end if;
  return new;
end;
$$;
