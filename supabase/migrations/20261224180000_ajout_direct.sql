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
  if not exists (select 1 from public.categories c where c.id = p_category_id) then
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

-- Les chapitres, pour la liste déroulante du tableau de bord, et celui prévu pour chaque proposition.
create or replace function public.admin_categories()
returns table (id bigint, title text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then raise exception 'Réservé à l''administrateur' using errcode = '42501'; end if;
  return query select c.id, c.title from public.categories c order by c.position, c.id;
end;
$$;
revoke all on function public.admin_categories() from public, anon;
grant execute on function public.admin_categories() to authenticated;

create or replace function public.admin_suggestion_category(p_id bigint)
returns bigint
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_app_admin() then raise exception 'Réservé à l''administrateur' using errcode = '42501'; end if;
  return (select q.category_id from public.question_suggestions q where q.id = p_id);
end;
$$;
revoke all on function public.admin_suggestion_category(bigint) from public, anon;
grant execute on function public.admin_suggestion_category(bigint) to authenticated;
