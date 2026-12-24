-- Chaque question est rangée dans un chapitre choisi : par le lecteur qui la propose, puis par
-- l'administrateur. Le chapitre « Questions de la semaine » disparaît.

-- Tableau de bord : mettre une question tout de suite dans son chapitre, sans passer par la
-- question de la semaine. Soit une question écrite par l'administrateur (p_id vide), soit une
-- proposition en attente ou dans la file (p_id), qui sort alors de la liste.
create or replace function public.admin_publish_question(p_text text, p_text_en text, p_category_id bigint,
                                                         p_id bigint default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t text := btrim(regexp_replace(coalesce(p_text, ''), '\s+', ' ', 'g'));
  e text := nullif(btrim(regexp_replace(coalesce(p_text_en, ''), '\s+', ' ', 'g')), '');
  s public.question_suggestions;
  qid bigint;
begin
  if not public.is_app_admin() then raise exception 'Réservé à l''administrateur' using errcode = '42501'; end if;
  if char_length(t) < 5 or char_length(t) > 300 then
    raise exception 'La question doit faire entre 5 et 300 caractères' using errcode = '22023';
  end if;
  if not exists (select 1 from public.categories c where c.id = p_category_id and c.id <> 9000) then
    raise exception 'Chapitre introuvable' using errcode = 'P0002';
  end if;
  -- Même verrou que la question de la semaine : les deux prennent le numéro suivant.
  perform pg_advisory_xact_lock(hashtext('rmth-question-semaine'));
  if p_id is not null then
    select * into s from public.question_suggestions q
    where q.id = p_id and q.status in ('pending', 'accepted')
    for update;
    if not found then raise exception 'Proposition introuvable ou déjà publiée' using errcode = 'P0002'; end if;
  end if;

  select coalesce(max(q.id), 0) + 1 into qid from public.questions q;
  insert into public.questions (id, category_id, short_title, full_title, short_title_en, full_title_en, position)
  values (
    qid,
    p_category_id,
    -- Le titre court prévu ne sert que si le texte n'a pas été changé.
    coalesce(case when s.text = t then nullif(btrim(s.short_title), '') end,
             case when char_length(t) > 60 then left(t, 58) || '…' else t end),
    t,
    coalesce(case when s.text_en = e then nullif(btrim(s.short_title_en), '') end,
             case when char_length(e) > 60 then left(e, 58) || '…' else e end),
    e,
    qid
  );
  if p_id is not null then
    update public.question_suggestions
    set status = 'published', question_id = qid, decided_at = now(), text = t, text_en = e
    where id = p_id;
  end if;
end;
$$;
revoke all on function public.admin_publish_question(text, text, bigint, bigint) from public, anon;
grant execute on function public.admin_publish_question(text, text, bigint, bigint) to authenticated;

-- Les chapitres, pour la liste déroulante du tableau de bord.
create or replace function public.admin_categories()
returns table (id bigint, title text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then raise exception 'Réservé à l''administrateur' using errcode = '42501'; end if;
  return query select c.id, c.title from public.categories c where c.id <> 9000 order by c.position, c.id;
end;
$$;
revoke all on function public.admin_categories() from public, anon;
grant execute on function public.admin_categories() to authenticated;

-- Proposer une question, avec son chapitre (les applis pas encore à jour n'en envoient pas).
drop function if exists public.suggest_question(text, text);
create function public.suggest_question(p_text text, p_lang text default 'fr', p_category_id bigint default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  t text := btrim(regexp_replace(coalesce(p_text, ''), '\s+', ' ', 'g'));
begin
  if me is null then raise exception 'Connexion requise' using errcode = '28000'; end if;
  if char_length(t) < 5 then raise exception 'Ta question est trop courte' using errcode = '22023'; end if;
  if char_length(t) > 300 then raise exception 'Ta question est trop longue (300 caractères au plus)' using errcode = '22023'; end if;
  if (select count(*) from public.question_suggestions q
      where q.user_id = me and q.created_at > now() - interval '1 day') >= 5 then
    raise exception 'Tu as déjà proposé 5 questions aujourd''hui. Reviens demain !' using errcode = '42501';
  end if;
  insert into public.question_suggestions (user_id, text, lang, category_id)
  values (me, t, case when p_lang = 'en' then 'en' else 'fr' end,
          (select c.id from public.categories c where c.id = p_category_id and c.id <> 9000));
end;
$$;
revoke all on function public.suggest_question(text, text, bigint) from public, anon;
grant execute on function public.suggest_question(text, text, bigint) to authenticated;

-- La liste du tableau de bord montre le chapitre choisi.
drop function if exists public.admin_question_suggestions();
create function public.admin_question_suggestions()
returns table (id bigint, who text, text text, text_en text, lang text, status text, created_at timestamptz,
               queue_rank integer, category_id bigint)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then raise exception 'Réservé à l''administrateur' using errcode = '42501'; end if;
  return query
  select q.id,
         case when q.user_id is null and q.short_title is not null then 'Catalogue'
              else coalesce(nullif(btrim(concat_ws(' ', p.firstname, p.lastname)), ''), 'Lecteur ' || p.reader_code, 'Compte supprimé')
         end,
         q.text, q.text_en, q.lang, q.status, q.created_at,
         case when q.status = 'accepted'
              then (row_number() over (partition by q.status order by q.decided_at, q.id))::integer end,
         q.category_id
  from public.question_suggestions q
  left join public.profiles p on p.id = q.user_id
  where q.status in ('pending', 'accepted')
     or (q.status = 'published' and q.decided_at > now() - interval '60 days')
  order by case q.status when 'pending' then 0 when 'accepted' then 1 else 2 end, q.decided_at, q.id;
end;
$$;
revoke all on function public.admin_question_suggestions() from public, anon;
grant execute on function public.admin_question_suggestions() to authenticated;

-- Accepter ou modifier : le chapitre peut être changé.
drop function if exists public.admin_decide_suggestion(bigint, boolean, text, text);
create function public.admin_decide_suggestion(p_id bigint, p_accept boolean, p_text text default null,
                                               p_text_en text default null, p_category_id bigint default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t text := nullif(btrim(regexp_replace(coalesce(p_text, ''), '\s+', ' ', 'g')), '');
  e text := nullif(btrim(regexp_replace(coalesce(p_text_en, ''), '\s+', ' ', 'g')), '');
begin
  if not public.is_app_admin() then raise exception 'Réservé à l''administrateur' using errcode = '42501'; end if;
  update public.question_suggestions q
  set status = case when p_accept then 'accepted' else 'refused' end,
      text = coalesce(t, q.text),
      category_id = coalesce((select c.id from public.categories c where c.id = p_category_id and c.id <> 9000),
                             q.category_id),
      text_en = coalesce(e, q.text_en),
      -- Texte corrigé : l'ancien titre court ne colle plus, il sera refait à partir du texte.
      short_title = case when t is not null and t <> q.text then null else q.short_title end,
      short_title_en = case when e is not null and e is distinct from q.text_en then null else q.short_title_en end,
      decided_at = case when q.status = 'accepted' and p_accept then q.decided_at else now() end
  where q.id = p_id and q.status in ('pending', 'accepted');
  if not found then raise exception 'Proposition introuvable ou déjà publiée' using errcode = 'P0002'; end if;
end;
$$;
revoke all on function public.admin_decide_suggestion(bigint, boolean, text, text, bigint) from public, anon;
grant execute on function public.admin_decide_suggestion(bigint, boolean, text, text, bigint) to authenticated;

-- Question de la semaine : elle rejoint ensuite le chapitre choisi.
create or replace function public.publish_weekly_question()
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  week date := public.current_week_start();
  qid bigint;
  s record;
begin
  select w.question_id into qid from public.weekly_questions w where w.week_start = week;
  if found and qid is not null then return qid; end if;
  perform pg_advisory_xact_lock(hashtext('rmth-question-semaine'));
  select w.question_id into qid from public.weekly_questions w where w.week_start = week;
  if found and qid is not null then return qid; end if;

  select * into s from public.question_suggestions q
  where q.status = 'accepted'
  order by q.decided_at, q.id
  limit 1;
  if s.id is not null then
    select coalesce(max(q.id), 0) + 1 into qid from public.questions q;
    insert into public.questions (id, category_id, short_title, full_title, short_title_en, full_title_en,
                                  position, available_from)
    values (
      qid,
      -- Proposition venue d'une ancienne appli et acceptée sans chapitre : le premier.
      coalesce((select c.id from public.categories c where c.id = s.category_id and c.id <> 9000),
               (select c.id from public.categories c where c.id <> 9000 order by c.position, c.id limit 1)),
      coalesce(nullif(btrim(s.short_title), ''),
        case when char_length(btrim(s.text)) > 60 then left(btrim(s.text), 58) || '…' else btrim(s.text) end),
      btrim(s.text),
      coalesce(nullif(btrim(s.short_title_en), ''),
        case when char_length(btrim(s.text_en)) > 60 then left(btrim(s.text_en), 58) || '…' else nullif(btrim(s.text_en), '') end),
      nullif(btrim(s.text_en), ''),
      qid,
      ((week + 7)::timestamp at time zone 'Europe/Paris')
    );
    update public.question_suggestions set status = 'published', question_id = qid where id = s.id;
    insert into public.weekly_questions (week_start, question_id, from_queue) values (week, qid, true)
    on conflict (week_start) do update set question_id = excluded.question_id, from_queue = true;
  else
    -- File vide : une question déjà publiée au hasard, de préférence jamais tirée.
    select q.id into qid from public.questions q
    where q.available_from is null or q.available_from <= now()
    order by exists (select 1 from public.weekly_questions w where w.question_id = q.id), random()
    limit 1;
    if qid is null then return null; end if;
    insert into public.weekly_questions (week_start, question_id, from_queue) values (week, qid, false)
    on conflict (week_start) do update set question_id = excluded.question_id;
  end if;
  return qid;
end;
$$;
revoke all on function public.publish_weekly_question() from public, anon, authenticated;

-- Le chapitre ne part que s'il est vide : le supprimer emporterait ses questions et leurs pages.
delete from public.categories c
where c.id = 9000 and not exists (select 1 from public.questions q where q.category_id = c.id);
