-- Faille 4 : une page ne peut viser que des proches.
-- Avant, on pouvait envoyer une capsule ou une mention à n'importe quel lecteur (même inconnu),
-- et rattacher sa page à une question sur mesure posée à quelqu'un d'autre (en modifiant la page).
-- Faille 5 : codes de famille et de lecteur tirés avec un hasard sûr (pgcrypto).

create extension if not exists pgcrypto with schema extensions;

create or replace function public.check_answer_targets()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Une page ne change pas d'auteur.
  if tg_op = 'UPDATE' and new.user_id is distinct from old.user_id then
    raise exception 'Une page ne change pas d''auteur' using errcode = '42501';
  end if;
  -- Écritures du serveur lui-même (scripts, effacements en cascade) : pas de contrôle.
  if (select auth.uid()) is null then
    return new;
  end if;
  -- Capsule : destinataire = soi ou quelqu'un d'une de ses familles.
  if new.recipient_id is not null and new.recipient_id <> new.user_id
     and (tg_op = 'INSERT' or new.recipient_id is distinct from old.recipient_id)
     and not public.shares_family_with(new.recipient_id) then
    raise exception 'Cette capsule ne peut être adressée qu''à quelqu''un de tes familles' using errcode = '42501';
  end if;
  -- Mentions : on garde seulement les proches (les autres sont retirées sans bruit).
  if new.mentions is not null and cardinality(new.mentions) > 0
     and (tg_op = 'INSERT' or new.mentions is distinct from old.mentions) then
    new.mentions := coalesce(array(
      select distinct m from unnest(new.mentions) m
      where m <> new.user_id and public.shares_family_with(m)
      limit 50
    ), '{}');
  end if;
  -- Question sur mesure : seulement une question posée à l'auteur de la page.
  if new.custom_question_id is not null and (tg_op = 'INSERT' or new.custom_question_id is distinct from old.custom_question_id)
     and not exists (
       select 1 from public.custom_questions c where c.id = new.custom_question_id and c.target_id = new.user_id
     ) then
    raise exception 'Cette question n''a pas été posée à l''auteur de la page' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.check_answer_targets() from public, anon, authenticated;

drop trigger if exists answers_check_targets on public.answers;
create trigger answers_check_targets before insert or update on public.answers
  for each row execute function public.check_answer_targets();

-- Codes : hasard cryptographique au lieu de random().
create or replace function public.random_code(p_length integer)
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  bytes bytea := extensions.gen_random_bytes(p_length);
  result text := '';
begin
  for i in 0..p_length - 1 loop
    -- 248 = 8 × 31 : on écarte les octets au-delà pour que chaque lettre ait la même chance.
    while get_byte(bytes, i) >= 248 loop
      bytes := set_byte(bytes, i, get_byte(extensions.gen_random_bytes(1), 0));
    end loop;
    result := result || substr(alphabet, 1 + get_byte(bytes, i) % 31, 1);
  end loop;
  return result;
end;
$$;

revoke all on function public.random_code(integer) from public, anon, authenticated;

create or replace function public.new_reader_code()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  code text;
begin
  loop
    code := public.random_code(6);
    exit when not exists (select 1 from public.profiles p where p.reader_code = code);
  end loop;
  return code;
end;
$$;

create or replace function public.family_code(p_family_id bigint)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  result text;
begin
  if coalesce(public.my_role_in(p_family_id), 'reader') = 'reader' then
    raise exception 'Tu ne peux pas inviter dans cette famille' using errcode = '42501';
  end if;
  select c.code into result from public.family_codes c
  where c.family_id = p_family_id and c.expires_at > now() + interval '1 day'
  order by c.expires_at desc limit 1;
  if result is not null then return result; end if;
  loop
    result := public.random_code(8);
    exit when not exists (select 1 from public.family_codes c where c.code = result);
  end loop;
  insert into public.family_codes (code, family_id, created_by) values (result, p_family_id, auth.uid());
  return result;
end;
$$;

-- Fuite 2 : un « lecteur seul » lisait le code de la famille directement par l'API et pouvait
-- faire entrer n'importe qui comme membre. Le code est réservé à ceux qui peuvent inviter.
drop policy if exists "codes de mes familles" on public.family_codes;
create policy "codes de mes familles" on public.family_codes for select to authenticated
  using (coalesce(public.my_role_in(family_id), 'reader') <> 'reader');
