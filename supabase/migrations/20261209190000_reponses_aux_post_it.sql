-- Post-it = commentaires : on peut répondre à un post-it (un seul niveau de réponses).
-- « Ma version » n'est plus proposée dans l'app ; les anciennes s'affichent comme des post-it.

alter table public.comments
  add column if not exists reply_to bigint references public.comments (id) on delete cascade;
create index if not exists comments_reply_to_idx on public.comments (reply_to);

-- Une réponse vise un post-it de la même page, qui n'est pas lui-même une réponse.
create or replace function public.comment_reply_ok(p_reply_to bigint, p_answer_id bigint)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_reply_to is null or exists (
    select 1 from public.comments c
    where c.id = p_reply_to and c.answer_id = p_answer_id and c.reply_to is null
  );
$$;
revoke all on function public.comment_reply_ok(bigint, bigint) from public, anon;
grant execute on function public.comment_reply_ok(bigint, bigint) to authenticated;

drop policy if exists "écrire un mot" on public.comments;
create policy "écrire un mot" on public.comments for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and public.can_read_answer_id(answer_id)
    and public.comment_reply_ok(reply_to, answer_id)
  );
