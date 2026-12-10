-- Snibaw (10 décembre) : la question de la semaine ne rejoint son chapitre qu'à la fin de sa
-- semaine, le lundi suivant, quand elle laisse la place à la nouvelle.

-- Publie la question de la semaine si ce n'est pas encore fait (appelé chaque heure et à la demande).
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
    insert into public.questions (id, category_id, short_title, full_title, position, available_from)
    values (
      qid, 9000,
      case when char_length(btrim(s.text)) > 60 then left(btrim(s.text), 58) || '…' else btrim(s.text) end,
      btrim(s.text),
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

update public.questions q
set available_from = ((w.week_start + 7)::timestamp at time zone 'Europe/Paris')
from public.weekly_questions w
where w.question_id = q.id and w.from_queue and q.available_from is not null;
