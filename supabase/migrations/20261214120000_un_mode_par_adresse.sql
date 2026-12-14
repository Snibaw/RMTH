-- Une adresse e-mail = UN seul mode de connexion (choix de Snibaw, 14 décembre 2026) :
-- un compte Google ne reçoit pas de mot de passe, un compte e-mail + mot de passe ne reçoit pas
-- de connexion Google. Les comptes qui ont déjà les deux (avant cette règle) restent tels quels.

-- Mode de connexion d'une adresse : 'google', 'email' ou null (aucun compte).
-- Appelée par l'app avant l'inscription, la connexion, « mot de passe oublié » et Google,
-- pour afficher « connecte-toi avec Google » (ou l'inverse) au lieu d'une erreur obscure.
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
                 where lower(u.email) = lower(btrim(p_email)) and not coalesce(u.is_anonymous, false)) then 'email'
  end;
$$;
revoke all on function public.email_login_kind(text) from public;
grant execute on function public.email_login_kind(text) to anon, authenticated;

-- Verrous côté serveur, au cas où l'app serait contournée.
-- 1. Pas de mot de passe sur un compte Google (inscription ou « mot de passe oublié »).
create or replace function public.refuse_password_on_google()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if coalesce(new.encrypted_password, '') <> ''
     and new.encrypted_password is distinct from old.encrypted_password
     and coalesce(old.encrypted_password, '') = ''
     and exists (select 1 from auth.identities i where i.user_id = new.id and i.provider = 'google') then
    raise exception 'COMPTE_GOOGLE' using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function public.refuse_password_on_google() from public, anon, authenticated;

-- 2. Pas de connexion Google ajoutée à un compte e-mail + mot de passe.
create or replace function public.refuse_google_on_password()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.provider = 'google'
     and exists (select 1 from auth.users u where u.id = new.user_id
                 and coalesce(u.encrypted_password, '') <> '' and not coalesce(u.is_anonymous, false)) then
    raise exception 'COMPTE_EMAIL' using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function public.refuse_google_on_password() from public, anon, authenticated;

do $$
begin
  drop trigger if exists pas_de_mot_de_passe_google on auth.users;
  create trigger pas_de_mot_de_passe_google before update of encrypted_password on auth.users
    for each row execute function public.refuse_password_on_google();
  drop trigger if exists pas_de_google_sur_mot_de_passe on auth.identities;
  create trigger pas_de_google_sur_mot_de_passe before insert on auth.identities
    for each row execute function public.refuse_google_on_password();
exception when others then
  raise warning 'verrous un mode par adresse : %', sqlerrm;
end;
$$;
