-- Snibaw (10 décembre) : nouveau catalogue de questions, validé par Romain.
-- 18 chapitres et 250 questions (de 6 à 22 par chapitre) remplacent tout l'ancien catalogue
-- (15 chapitres de 30 questions et les chapitres des anciens packs). Aucun lecteur réel encore :
-- les pages écrites sur les anciennes questions partent avec elles (choix de Romain).
-- 10 questions attendent aussi dans la file de la question de la semaine, chacune avec
-- son titre court et le chapitre qu'elle rejoint après sa semaine.

-- ---------------------------------------------------------------------------
-- 1. File : une proposition peut porter son titre court et son chapitre d'arrivée
-- ---------------------------------------------------------------------------

alter table public.question_suggestions add column if not exists short_title text;
alter table public.question_suggestions add column if not exists category_id bigint
  references public.categories (id) on delete set null;

-- Pas de mail à l'administrateur pour les questions du catalogue mises en file.
drop trigger if exists question_suggestions_mail on public.question_suggestions;
create trigger question_suggestions_mail after insert on public.question_suggestions
  for each row when (new.user_id is not null) execute function public.suggestion_mail();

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
      qid,
      coalesce((select c.id from public.categories c where c.id = s.category_id), 9000),
      coalesce(nullif(btrim(s.short_title), ''),
        case when char_length(btrim(s.text)) > 60 then left(btrim(s.text), 58) || '…' else btrim(s.text) end),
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
revoke all on function public.publish_weekly_question() from public, anon, authenticated;

create or replace function public.admin_question_suggestions()
returns table (id bigint, who text, text text, status text, created_at timestamptz, queue_rank integer)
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
         q.text, q.status, q.created_at,
         case when q.status = 'accepted'
              then (row_number() over (partition by q.status order by q.decided_at, q.id))::integer end
  from public.question_suggestions q
  left join public.profiles p on p.id = q.user_id
  where q.status in ('pending', 'accepted')
     or (q.status = 'published' and q.decided_at > now() - interval '60 days')
  order by case q.status when 'pending' then 0 when 'accepted' then 1 else 2 end, q.decided_at, q.id;
end;
$$;
revoke all on function public.admin_question_suggestions() from public, anon;
grant execute on function public.admin_question_suggestions() to authenticated;

-- ---------------------------------------------------------------------------
-- 2. Ancien catalogue retiré (le chapitre « Questions de la semaine » reste)
-- ---------------------------------------------------------------------------

delete from public.categories where id <> 9000;
delete from public.questions where category_id <> 9000;
delete from public.packs;

-- ---------------------------------------------------------------------------
-- 3. Nouveau catalogue
-- ---------------------------------------------------------------------------

insert into public.categories (id, title, icon_background_color, page_background_color, position) values
  (1, 'Les origines', '#B07A4F', '#FBF1E6', 1),
  (2, 'L''enfance', '#85B79D', '#F1F8EE', 2),
  (3, 'L''école', '#7FA7D6', '#EEF4FB', 3),
  (4, 'L''adolescence', '#9C7FC2', '#F3EFF9', 4),
  (5, 'Prendre son envol', '#5E9AA8', '#EAF4F5', 5),
  (6, 'Le travail', '#7A8B6F', '#F3F1E6', 6),
  (7, 'L''amour', '#D98C8C', '#FCEFEF', 7),
  (8, 'Être parent', '#E0A458', '#FCF3E6', 8),
  (9, 'Les maisons de ta vie', '#A68A64', '#F7F1E8', 9),
  (10, 'À table', '#C17A4A', '#F7EEE4', 10),
  (11, 'Voyages', '#4F7C93', '#EAF1F3', 11),
  (12, 'Ton époque', '#8A8F9E', '#F0F1F4', 12),
  (13, 'Passions et loisirs', '#C9A86A', '#FBF5E8', 13),
  (14, 'Les épreuves', '#6F7D8C', '#EEF0F3', 14),
  (15, 'Ce que la vie t''a appris', '#8C6A9E', '#F2ECF5', 15),
  (16, 'Anecdotes', '#D4A23C', '#FCF5E3', 16),
  (17, 'Les amis', '#6FA58A', '#EDF6F0', 17),
  (18, 'Pour ceux qui viendront', '#9E3B3B', '#F6EAEA', 18);

insert into public.questions (id, category_id, short_title, full_title, position) values
  (1, 1, 'Le jour de ta naissance', 'Que t''a-t-on raconté du jour de ta naissance ? Où, quand, et qui était là ?', 1),
  (2, 1, 'Ton prénom', 'Pourquoi t''a-t-on donné ce prénom ? L''as-tu toujours aimé ?', 2),
  (3, 1, 'Tes surnoms', 'Quels surnoms t''a-t-on donnés au fil de ta vie, et qui les avait trouvés ?', 3),
  (4, 1, 'Ton nom de famille', 'Que sais-tu de l''histoire de ton nom de famille ?', 4),
  (5, 1, 'Tes parents avant toi', 'Que sais-tu de la vie de tes parents avant ta naissance ?', 5),
  (6, 1, 'La rencontre de tes parents', 'Comment tes parents se sont-ils rencontrés ?', 6),
  (7, 1, 'Tes grands-parents', 'Quel souvenir gardes-tu de tes grands-parents ? Si tu ne les as pas connus, que t''en a-t-on raconté ?', 7),
  (8, 1, 'Les métiers des anciens', 'Quels métiers faisaient tes parents et tes grands-parents ?', 8),
  (9, 1, 'D''où vient la famille', 'De quelle région ou de quel pays vient ta famille ? Quelqu''un est-il parti s''installer ailleurs ?', 9),
  (10, 1, 'Un ancêtre à part', 'Y a-t-il dans la famille un ancêtre dont on raconte encore l''histoire ?', 10),
  (11, 1, 'Une vieille photo', 'Quelle vieille photo de famille te touche le plus ? Raconte ce qu''elle montre.', 11),
  (12, 1, 'Le monde à ta naissance', 'À quoi ressemblait le monde l''année de ta naissance ? Qu''est-ce qui a le plus changé depuis ?', 12),
  (13, 2, 'Ton premier souvenir', 'Quel est ton tout premier souvenir ? Quel âge avais-tu ?', 13),
  (14, 2, 'La maison d''enfance', 'Décris la maison où tu as grandi, pièce par pièce si tu peux.', 14),
  (15, 2, 'Ta chambre', 'À quoi ressemblait ta chambre ? La partageais-tu avec quelqu''un ?', 15),
  (16, 2, 'Tes frères et sœurs', 'Raconte tes frères et sœurs : leur caractère, et ta place parmi eux.', 16),
  (17, 2, 'Les règles de la maison', 'Quelles étaient les règles de la maison, et lesquelles contournais-tu ?', 17),
  (18, 2, 'Ton jeu préféré', 'À quoi aimais-tu jouer, et avec qui ?', 18),
  (19, 2, 'Ton jouet fétiche', 'Quel jouet ou quel doudou ne quittais-tu jamais ?', 19),
  (20, 2, 'Un jeu de société', 'À quel jeu de société jouait-on chez toi, et qui gagnait toujours ?', 20),
  (21, 2, 'Tes copains de quartier', 'Qui étaient tes copains d''enfance, et que faisiez-vous ensemble ?', 21),
  (22, 2, 'Une grosse bêtise', 'Quelle est la plus grosse bêtise que tu as faite ? T''es-tu fait prendre ?', 22),
  (23, 2, 'Le goûter', 'Que mangeais-tu au goûter, et qui te le préparait ?', 23),
  (24, 2, 'Une odeur d''enfance', 'Quelle odeur te ramène tout de suite en enfance ?', 24),
  (25, 2, 'Les vacances d''été', 'Où passais-tu tes vacances d''été, et que faisais-tu de tes journées ?', 25),
  (26, 2, 'Les fêtes de fin d''année', 'Comment se passaient les fêtes de fin d''année quand tu étais enfant ? Un cadeau t''a-t-il marqué ?', 26),
  (27, 2, 'Un anniversaire', 'Raconte un anniversaire d''enfance que tu n''as pas oublié.', 27),
  (28, 2, 'Un dessin animé', 'Quel dessin animé ou quelle émission regardais-tu sans jamais rater un épisode ?', 28),
  (29, 2, 'Tes peurs d''enfant', 'De quoi avais-tu peur quand tu étais enfant ?', 29),
  (30, 2, 'Ton rêve d''enfant', 'Que rêvais-tu de faire plus tard, quand tu étais enfant ?', 30),
  (31, 2, 'Un animal de compagnie', 'As-tu eu un animal quand tu étais enfant ? Raconte-le.', 31),
  (32, 2, 'Le dimanche', 'À quoi ressemblait un dimanche ordinaire quand tu étais enfant ?', 32),
  (33, 2, 'Un adulte qui comptait', 'En dehors de tes parents, quel adulte a compté pour toi quand tu étais enfant ?', 33),
  (34, 2, 'Ta photo d''enfance', 'Quelle photo de toi enfant a la plus belle histoire ?', 34),
  (35, 3, 'Le premier jour d''école', 'Te souviens-tu de ton premier jour d''école ? Raconte.', 35),
  (36, 3, 'Le chemin de l''école', 'Comment allais-tu à l''école, et que se passait-il en chemin ?', 36),
  (37, 3, 'Un enseignant', 'Quel enseignant a compté pour toi, et pourquoi ?', 37),
  (38, 3, 'Ta matière préférée', 'Quelle était ta matière préférée, et celle que tu détestais ?', 38),
  (39, 3, 'La cour de récréation', 'À quoi jouait-on dans ta cour de récréation ?', 39),
  (40, 3, 'La cantine', 'Quels souvenirs gardes-tu de la cantine ? Un plat que tu ne supportais pas ?', 40),
  (41, 3, 'Une amitié d''école', 'Quelle amitié d''école a le plus compté pour toi ? Êtes-vous toujours en contact ?', 41),
  (42, 3, 'Un bulletin qui a fait du bruit', 'Raconte une note ou un bulletin qui a fait du bruit à la maison.', 42),
  (43, 3, 'Une punition à l''école', 'Quelle est la punition la plus mémorable que tu as reçue à l''école ?', 43),
  (44, 3, 'Une injustice à l''école', 'As-tu vécu une injustice à l''école ? Raconte.', 44),
  (45, 3, 'Parler devant la classe', 'Te souviens-tu de la première fois où tu as dû parler devant toute la classe ?', 45),
  (46, 3, 'Une sortie scolaire', 'Quelle sortie ou quel voyage scolaire t''a laissé un souvenir ?', 46),
  (47, 3, 'Les examens', 'Quel examen ou quel diplôme t''a donné le plus de trac, et comment s''est-il passé ?', 47),
  (48, 3, 'Le cartable', 'Qu''y avait-il dans ton cartable ? As-tu gardé un objet de ces années-là ?', 48),
  (49, 3, 'Le dernier jour', 'Comment s''est passé ton tout dernier jour d''école ?', 49),
  (50, 3, 'Ce que l''école t''a appris', 'En dehors des leçons, qu''est-ce que l''école t''a vraiment appris ?', 50),
  (51, 4, 'L''entrée au collège', 'Comment as-tu vécu l''entrée au collège ?', 51),
  (52, 4, 'Ton look d''ado', 'Décris l''ado que tu étais : ta coiffure, tes habits préférés, ton style.', 52),
  (53, 4, 'Ta musique', 'Quelle musique écoutais-tu à 15 ans, et sur quoi l''écoutais-tu ?', 53),
  (54, 4, 'Tes passions d''ado', 'Qu''est-ce qui te passionnait à l''adolescence ?', 54),
  (55, 4, 'Ta bande', 'Avec qui traînais-tu, et où vous retrouviez-vous ?', 55),
  (56, 4, 'Les sorties', 'Quelle était ta sortie préférée ? À quelle heure devais-tu rentrer ?', 56),
  (57, 4, 'Ton premier téléphone', 'Quel a été ton premier téléphone, et comment t''en servais-tu ?', 57),
  (58, 4, 'Ton premier amour', 'Raconte ton premier amour, ou ton premier béguin.', 58),
  (59, 4, 'Ton premier chagrin d''amour', 'Raconte ton premier chagrin d''amour.', 59),
  (60, 4, 'Les disputes avec tes parents', 'Sur quoi te disputais-tu avec tes parents à l''adolescence ?', 60),
  (61, 4, 'Ta période rebelle', 'Quelle a été ta plus grande période de rébellion, et contre quoi ?', 61),
  (62, 4, 'En cachette', 'Qu''as-tu fait en cachette de tes parents à l''adolescence ?', 62),
  (63, 4, 'Une première fois', 'Raconte une « première fois » marquante : premier concert, première soirée, premier voyage sans tes parents.', 63),
  (64, 4, 'Ton idole', 'Qui admirais-tu à cette époque ? Une star, un sportif, un proche ?', 64),
  (65, 4, 'Ton premier argent', 'Comment as-tu gagné ton premier argent, et qu''en as-tu fait ?', 65),
  (66, 4, 'Tes rêves à 16 ans', 'À 16 ans, comment imaginais-tu ta vie d''adulte ?', 66),
  (67, 4, 'Le jour où tu as grandi', 'Y a-t-il un moment où tu as senti que tu n''étais plus un enfant ?', 67),
  (68, 5, 'Quitter la maison', 'Quand et comment as-tu quitté la maison de tes parents ?', 68),
  (69, 5, 'Ton premier chez-toi', 'Décris ton premier logement à toi : la taille, les meubles, le loyer.', 69),
  (70, 5, 'Les études', 'Qu''as-tu fait après l''école, et pourquoi ce choix ?', 70),
  (71, 5, 'Le service militaire', 'As-tu fait ton service militaire ou un service civique ? Raconte.', 71),
  (72, 5, 'Le permis', 'Comment s''est passé ton permis de conduire ?', 72),
  (73, 5, 'Ta première voiture', 'Raconte ta première voiture : comment tu l''as eue, et où elle t''a emmené.', 73),
  (74, 5, 'Gérer son argent', 'Comment as-tu appris à gérer ton argent ?', 74),
  (75, 5, 'Un premier gros achat', 'Quel a été ton premier gros achat, et comment l''as-tu payé ?', 75),
  (76, 5, 'Une première responsabilité', 'Quelle a été ta première vraie responsabilité d''adulte ?', 76),
  (77, 5, 'Apprendre sur le tas', 'Quelle chose de la vie d''adulte as-tu dû apprendre sur le tas ?', 77),
  (78, 5, 'Les doutes', 'Quels doutes as-tu eus en devenant adulte ?', 78),
  (79, 5, 'Ce que tu dirais à tes 20 ans', 'Que dirais-tu à la personne que tu étais à 20 ans ?', 79),
  (80, 6, 'Ton premier emploi', 'Raconte ton premier vrai travail : où c''était, combien tu gagnais, et ta première journée.', 80),
  (81, 6, 'Les métiers de ta vie', 'Quels métiers as-tu exercés, dans l''ordre ?', 81),
  (82, 6, 'Choisir son métier', 'Ton métier, tu l''as choisi ou c''est lui qui t''a choisi ?', 82),
  (83, 6, 'Le déclic', 'À quel moment as-tu compris quelle était ta voie ?', 83),
  (84, 6, 'Un mentor', 'Quelqu''un t''a-t-il appris ton métier ou pris sous son aile ?', 84),
  (85, 6, 'Une journée type', 'Décris une journée de travail ordinaire, du réveil au retour à la maison.', 85),
  (86, 6, 'Un collègue inoubliable', 'Quel collègue t''a laissé un souvenir, bon ou mauvais ?', 86),
  (87, 6, 'Un patron', 'Raconte un chef ou un patron que tu n''as pas oublié.', 87),
  (88, 6, 'L''ambiance au travail', 'Quelle ambiance de travail t''a le plus plu, ou le plus déplu ?', 88),
  (89, 6, 'Ta fierté au travail', 'Quel travail ou quelle réussite te donne encore de la fierté aujourd''hui ?', 89),
  (90, 6, 'Une galère au travail', 'Raconte une journée de travail où tout est allé de travers.', 90),
  (91, 6, 'Une erreur qui t''a fait grandir', 'Quelle erreur au travail t''a le plus appris ?', 91),
  (92, 6, 'Les coups de feu', 'Comment tenais-tu le coup dans les périodes de rush ou de forte pression ?', 92),
  (93, 6, 'Les outils du métier', 'Quels outils ou quelles machines utilisais-tu ? Lesquels ont disparu depuis ?', 93),
  (94, 6, 'Changer de voie', 'As-tu changé de métier ou de direction en cours de route ? Pourquoi ?', 94),
  (95, 6, 'Un autre métier', 'Si tu pouvais faire un tout autre métier, lequel choisirais-tu ?', 95),
  (96, 6, 'La retraite', 'Comment as-tu vécu le passage à la retraite, ou comment l''imagines-tu ?', 96),
  (97, 7, 'La rencontre', 'Comment as-tu rencontré la personne qui partage, ou a partagé, ta vie ?', 97),
  (98, 7, 'Le coup de foudre', 'As-tu déjà vécu un coup de foudre ? Raconte.', 98),
  (99, 7, 'Ce qui t''a plu', 'Qu''est-ce qui t''a plu en premier chez cette personne ?', 99),
  (100, 7, 'Le premier rendez-vous', 'Raconte votre premier rendez-vous.', 100),
  (101, 7, 'Le premier pas', 'Qui a fait le premier pas, et comment ?', 101),
  (102, 7, 'Rencontrer la belle-famille', 'Comment s''est passée ta première rencontre avec la famille de l''autre ?', 102),
  (103, 7, 'Le grand jour', 'Raconte le jour de votre mariage, de votre union, ou celui où vous avez décidé de vivre ensemble.', 103),
  (104, 7, 'Votre chanson', 'Avez-vous une chanson à vous ? Quelle est son histoire ?', 104),
  (105, 7, 'Une folie par amour', 'Quelle folie as-tu faite par amour ?', 105),
  (106, 7, 'Une surprise', 'Raconte une surprise que tu as faite ou reçue par amour.', 106),
  (107, 7, 'L''amour à distance', 'As-tu vécu un amour à distance ? Comment teniez-vous ?', 107),
  (108, 7, 'Une dispute mémorable', 'Raconte une dispute dont vous riez aujourd''hui.', 108),
  (109, 7, 'Un mot doux', 'Gardes-tu une lettre, un mot ou un objet de cette histoire ? Raconte ce qu''il représente.', 109),
  (110, 7, 'Ce qui vous fait tenir', 'Qu''est-ce qui vous a fait tenir ensemble, dans les bons et les mauvais jours ?', 110),
  (111, 7, 'L''amour selon toi', 'Avec le recul, c''est quoi l''amour pour toi ?', 111),
  (112, 8, 'L''annonce', 'Comment as-tu appris que tu allais être parent ?', 112),
  (113, 8, 'L''arrivée du premier enfant', 'Raconte le jour de la naissance, ou de l''arrivée, de ton premier enfant.', 113),
  (114, 8, 'Choisir les prénoms', 'Comment avez-vous choisi les prénoms de vos enfants ?', 114),
  (115, 8, 'Les premiers mois', 'Comment se sont passés les premiers mois avec un bébé à la maison ?', 115),
  (116, 8, 'Le caractère de chacun', 'Comment décrirais-tu chacun de tes enfants quand ils étaient petits ?', 116),
  (117, 8, 'Un mot d''enfant', 'Quel mot ou quelle phrase de tes enfants te fait encore sourire ?', 117),
  (118, 8, 'Une bêtise de tes enfants', 'Raconte une bêtise de tes enfants qui te fait rire aujourd''hui.', 118),
  (119, 8, 'Vos rituels de famille', 'Quels rituels aviez-vous en famille : histoire du soir, sortie du dimanche, chanson ?', 119),
  (120, 8, 'Les vacances avec les enfants', 'Raconte des vacances avec tes enfants dont vous parlez encore.', 120),
  (121, 8, 'Une peur de parent', 'Quelle a été ta plus grande frayeur de parent ?', 121),
  (122, 8, 'Faire autrement', 'Qu''as-tu voulu faire différemment de tes propres parents ?', 122),
  (123, 8, 'Ce que tu as transmis', 'Qu''as-tu essayé de transmettre à tes enfants ?', 123),
  (124, 8, 'Un moment de fierté', 'Raconte un moment de fierté que tu dois à tes enfants.', 124),
  (125, 8, 'Le départ des enfants', 'Comment as-tu vécu le départ des enfants de la maison ?', 125),
  (126, 8, 'Devenir grand-parent', 'Comment as-tu appris que tu allais être grand-parent, et qu''est-ce que ça a changé ?', 126),
  (127, 9, 'Toutes tes adresses', 'Dans quels endroits as-tu vécu ? Fais-en la liste, dans l''ordre.', 127),
  (128, 9, 'Ton lieu préféré', 'De tous les endroits où tu as vécu, lequel préfères-tu, et pourquoi ?', 128),
  (129, 9, 'Ville ou campagne', 'Ville ou campagne : où as-tu préféré vivre, et pourquoi ?', 129),
  (130, 9, 'Un déménagement', 'Raconte un déménagement mémorable.', 130),
  (131, 9, 'Les voisins', 'Raconte des voisins que tu n''as pas oubliés.', 131),
  (132, 9, 'Ton coin à toi', 'Dans ta maison, quel est ton coin à toi, et pourquoi ?', 132),
  (133, 9, 'Le jardin', 'As-tu eu un jardin ou un potager ? Qu''y faisais-tu pousser ?', 133),
  (134, 9, 'Un objet qui a une histoire', 'Quel objet de la maison a une histoire ? D''où vient-il ?', 134),
  (135, 9, 'La vie de la maison', 'Quels bruits et quelles habitudes rythmaient la maison au quotidien ?', 135),
  (136, 9, 'Ton village, ton quartier', 'Comment a changé le village ou le quartier de ton enfance ?', 136),
  (137, 10, 'Le plat de ton enfance', 'Quel plat de ton enfance aimerais-tu goûter encore une fois ?', 137),
  (138, 10, 'Ce que tu refusais de manger', 'Quel aliment refusais-tu de manger quand tu étais enfant ? Et aujourd''hui ?', 138),
  (139, 10, 'La recette de famille', 'Quelle recette se transmet dans la famille ? Écris-la comme tu la ferais.', 139),
  (140, 10, 'Les grands repas', 'Comment se passaient les grands repas de famille ? Qui était assis où ?', 140),
  (141, 10, 'Les jours de fête', 'Que mangeait-on chez toi les jours de fête ?', 141),
  (142, 10, 'Les courses d''autrefois', 'Comment faisait-on les courses quand tu étais jeune ?', 142),
  (143, 10, 'Ta spécialité', 'Quel plat réussis-tu le mieux, et qui te l''a appris ?', 143),
  (144, 10, 'Ton plat réconfort', 'Quel plat te remonte le moral à coup sûr ?', 144),
  (145, 10, 'Un repas inoubliable', 'Raconte un repas que tu n''oublieras jamais, au restaurant ou ailleurs.', 145),
  (146, 11, 'Ton premier voyage', 'Quel a été ton premier vrai voyage, et qu''en retiens-tu ?', 146),
  (147, 11, 'Les départs en vacances', 'Comment partiez-vous en vacances en famille : la voiture, les bagages, la route ?', 147),
  (148, 11, 'Une première fois en voyage', 'Raconte une première fois : premier avion, première fois à la mer ou à la montagne.', 148),
  (149, 11, 'Le plus beau voyage', 'Quel est le plus beau voyage de ta vie ?', 149),
  (150, 11, 'Un endroit à couper le souffle', 'Quel endroit t''a coupé le souffle la première fois que tu l''as vu ?', 150),
  (151, 11, 'Une galère de voyage', 'Raconte un voyage où rien ne s''est passé comme prévu.', 151),
  (152, 11, 'Perdu en route', 'Raconte une fois où tu ne savais plus du tout où tu étais en voyage.', 152),
  (153, 11, 'Un choc culturel', 'Raconte un choc culturel vécu en voyage.', 153),
  (154, 11, 'Une rencontre en chemin', 'Raconte une rencontre faite en voyage.', 154),
  (155, 11, 'Un plat d''ailleurs', 'Quel plat goûté en voyage aimerais-tu remanger ?', 155),
  (156, 11, 'Le souvenir rapporté', 'Quel souvenir as-tu rapporté d''un voyage, et que raconte-t-il ?', 156),
  (157, 11, 'Ce que les voyages t''ont appris', 'Qu''est-ce que les voyages ont changé dans ta façon de voir le monde ?', 157),
  (158, 11, 'Le voyage rêvé', 'Quel voyage n''as-tu jamais fait et voudrais-tu encore faire ?', 158),
  (159, 12, 'Un événement historique', 'Quel événement historique as-tu vécu de près ? Où étais-tu ce jour-là ?', 159),
  (160, 12, 'Une peur de l''époque', 'Quelle crainte collective as-tu connue : une crise, une guerre, une épidémie ?', 160),
  (161, 12, 'Les premiers écrans', 'Te souviens-tu de la première télévision, du premier téléphone ou du premier ordinateur à la maison ?', 161),
  (162, 12, 'L''arrivée d''internet', 'Comment as-tu vécu l''arrivée d''internet et des téléphones portables ?', 162),
  (163, 12, 'Ce que coûtaient les choses', 'Que coûtaient le pain, un café ou une place de cinéma quand tu étais jeune ?', 163),
  (164, 12, 'La mode', 'Quelle mode de ta jeunesse te fait sourire aujourd''hui ?', 164),
  (165, 12, 'Ce qui a disparu', 'Qu''est-ce qui existait dans ta jeunesse et qui a complètement disparu ?', 165),
  (166, 12, 'Une invention', 'Quelle invention a le plus changé ta vie de tous les jours ?', 166),
  (167, 12, 'Un progrès', 'Quel changement de ton vivant trouves-tu le plus positif ?', 167),
  (168, 12, 'Ce qui te manque d''avant', 'Qu''est-ce qui te manque de l''époque de ta jeunesse ?', 168),
  (169, 12, 'Donner des nouvelles', 'Comment prenait-on des nouvelles des autres quand tu étais jeune ?', 169),
  (170, 12, 'La nature qui change', 'Quels changements de la nature et du climat as-tu remarqués au fil de ta vie ?', 170),
  (171, 12, 'Le monde de demain', 'Comment imagines-tu le monde dans trente ans ?', 171),
  (172, 13, 'Ta grande passion', 'Quelle passion a tenu le plus longtemps dans ta vie, et comment a-t-elle commencé ?', 172),
  (173, 13, 'Le sport', 'Quel sport as-tu pratiqué ou suivi avec passion ?', 173),
  (174, 13, 'Un livre', 'Quel livre a compté pour toi, et pourquoi ?', 174),
  (175, 13, 'Un film', 'Quel film pourrais-tu revoir dix fois ?', 175),
  (176, 13, 'La chanson de ta vie', 'Quelle chanson te fait remonter des souvenirs, et lesquels ?', 176),
  (177, 13, 'Un artiste', 'Quel artiste, chanteur ou peintre t''accompagne depuis longtemps ?', 177),
  (178, 13, 'Fait main', 'Qu''aimes-tu fabriquer, réparer ou créer de tes mains ?', 178),
  (179, 13, 'Un talent caché', 'As-tu un talent que peu de gens connaissent ?', 179),
  (180, 13, 'Une collection', 'As-tu collectionné quelque chose ? Raconte.', 180),
  (181, 13, 'Une compétition', 'As-tu participé à une compétition ou à un concours ? Raconte.', 181),
  (182, 13, 'Le plein air', 'Quelle activité de plein air préfères-tu : marche, pêche, vélo, jardin ?', 182),
  (183, 13, 'Ton coin pour souffler', 'Où aimes-tu aller pour te ressourcer ?', 183),
  (184, 13, 'Une passion abandonnée', 'As-tu abandonné une passion ? Pourquoi ?', 184),
  (185, 13, 'Transmettre sa passion', 'As-tu transmis une de tes passions à quelqu''un ?', 185),
  (186, 13, 'Ce que tu aurais aimé apprendre', 'Quelle activité aurais-tu aimé apprendre, et qu''est-ce qui t''en a empêché ?', 186),
  (187, 14, 'Un moment difficile', 'Quel moment difficile as-tu traversé, et qu''est-ce qui t''a aidé à tenir ?', 187),
  (188, 14, 'Quelqu''un à ne pas oublier', 'Quelle personne disparue aimerais-tu que la famille n''oublie pas ? Raconte-la.', 188),
  (189, 14, 'Quand la santé a flanché', 'Une maladie ou un accident a-t-il changé ta vie ou celle d''un proche ?', 189),
  (190, 14, 'Les fins de mois difficiles', 'As-tu connu une période où l''argent manquait ? Comment faisiez-vous ?', 190),
  (191, 14, 'Un départ', 'Quel départ ou quelle séparation a été le plus dur pour toi ?', 191),
  (192, 14, 'Une brouille de famille', 'Une brouille a-t-elle séparé des membres de ta famille ? Comment s''est-elle terminée ?', 192),
  (193, 14, 'Le courage', 'Raconte un moment où tu as dû faire preuve de courage.', 193),
  (194, 14, 'Une urgence', 'As-tu déjà aidé quelqu''un dans une situation d''urgence ?', 194),
  (195, 14, 'Quelqu''un qui a été là', 'Qui a été là pour toi au pire moment ?', 195),
  (196, 14, 'Ce que l''épreuve t''a appris', 'Qu''as-tu appris sur toi en traversant une épreuve ?', 196),
  (197, 15, 'Ta plus grande fierté', 'Quelle est ta plus grande fierté dans la vie ?', 197),
  (198, 15, 'Un regret', 'Y a-t-il quelque chose que tu regrettes de ne pas avoir fait ?', 198),
  (199, 15, 'Une décision qui a tout changé', 'Quelle décision a le plus changé le cours de ta vie ?', 199),
  (200, 15, 'Le meilleur conseil reçu', 'Quel est le meilleur conseil qu''on t''ait donné, et qui te l''a donné ?', 200),
  (201, 15, 'Tes valeurs', 'Quelles sont les trois valeurs qui comptent le plus pour toi ?', 201),
  (202, 15, 'Un modèle', 'Quelle personne a été un modèle pour toi ?', 202),
  (203, 15, 'Un moment de bonheur', 'Raconte un moment de pur bonheur.', 203),
  (204, 15, 'La gratitude', 'Qu''est-ce qui te donne le plus de gratitude dans ta vie ?', 204),
  (205, 15, 'Changer d''avis', 'Sur quoi as-tu complètement changé d''avis avec les années ?', 205),
  (206, 15, 'Une injustice', 'Quelle injustice t''a fait réagir, et qu''as-tu fait ?', 206),
  (207, 15, 'Un sacrifice', 'Quel sacrifice as-tu fait pour quelqu''un ou pour tes valeurs ?', 207),
  (208, 15, 'La liberté', 'Que représente la liberté pour toi ?', 208),
  (209, 15, 'Une bonne personne', 'Pour toi, c''est quoi être une bonne personne ?', 209),
  (210, 15, 'Ce qui compte vraiment', 'Avec le recul, qu''est-ce qui compte vraiment dans une vie ?', 210),
  (211, 15, 'Ta devise', 'As-tu une phrase ou une devise qui te guide ?', 211),
  (212, 15, 'Une journée à revivre', 'Si tu pouvais revivre une seule journée de ta vie, laquelle choisirais-tu ?', 212),
  (213, 15, 'Prendre de l''âge', 'En prenant de l''âge, qu''est-ce qui s''est révélé mieux que ce que tu imaginais ?', 213),
  (214, 16, 'Un fou rire', 'Raconte un fou rire dont tu te souviens encore.', 214),
  (215, 16, 'Ton plus gros moment de honte', 'Raconte ton plus gros moment de honte, maintenant que tu peux en rire.', 215),
  (216, 16, 'Une gaffe', 'Quelle est la plus grosse gaffe que tu aies faite ?', 216),
  (217, 16, 'Un incroyable hasard', 'Raconte une coïncidence incroyable qui t''est arrivée.', 217),
  (218, 16, 'La grande frayeur', 'Quelle est la plus grande frayeur de ta vie ?', 218),
  (219, 16, 'Une personne célèbre', 'As-tu déjà croisé une personne célèbre ? Raconte.', 219),
  (220, 16, 'L''histoire qu''on ressort toujours', 'Quelle histoire de famille ressort à chaque repas ?', 220),
  (221, 16, 'Un pari', 'Raconte un pari, gagné ou perdu.', 221),
  (222, 16, 'Une catastrophe en cuisine', 'Raconte un plat raté ou une catastrophe en cuisine.', 222),
  (223, 16, 'Une panne mémorable', 'Raconte une panne, de voiture ou d''autre chose, qui a tourné à l''aventure.', 223),
  (224, 16, 'Une bonne farce', 'Quelle farce as-tu faite, ou subie ?', 224),
  (225, 16, 'Un petit mensonge', 'Quel petit mensonge as-tu raconté sans que personne ne le découvre ?', 225),
  (226, 16, 'Un quiproquo', 'Raconte un malentendu qui a tourné au comique.', 226),
  (227, 16, 'Un cadeau raté', 'Raconte un cadeau raté, offert ou reçu.', 227),
  (228, 16, 'Un déguisement', 'Raconte un déguisement ou une fête costumée mémorable.', 228),
  (229, 16, 'Perdu puis retrouvé', 'Raconte une fois où tu as perdu puis retrouvé quelque chose d''important.', 229),
  (230, 16, 'Une soirée inoubliable', 'Quelle soirée restera gravée dans ta mémoire ?', 230),
  (231, 16, 'Un coup de chance', 'Raconte un jour où la chance a été de ton côté.', 231),
  (232, 16, 'Une histoire d''animal', 'Raconte une histoire drôle avec un animal.', 232),
  (233, 17, 'Ta première amitié', 'Qui a été ta première vraie amitié, et comment est-elle née ?', 233),
  (234, 17, 'Ton ou ta meilleure amie', 'Comment as-tu rencontré ton ou ta meilleure amie ?', 234),
  (235, 17, 'Une amitié de toujours', 'Quelle amitié dure depuis le plus longtemps, et qu''est-ce qui la fait tenir ?', 235),
  (236, 17, 'Une amitié inattendue', 'Raconte une amitié née là où tu ne l''attendais pas.', 236),
  (237, 17, 'Un coup de main', 'Raconte une fois où un ami a vraiment été là pour toi.', 237),
  (238, 17, 'Les vacances entre amis', 'Raconte des vacances ou un voyage entre amis.', 238),
  (239, 17, 'Vos rituels', 'Avez-vous un rituel entre amis : un repas, une sortie, un rendez-vous chaque année ?', 239),
  (240, 17, 'Un souvenir à deux', 'Quel souvenir n''appartient qu''à toi et à un ami ?', 240),
  (241, 17, 'Une brouille', 'Raconte une dispute entre amis, et comment elle s''est terminée.', 241),
  (242, 17, 'Une amitié perdue', 'Avec qui as-tu perdu contact, et pourquoi ?', 242),
  (243, 17, 'Les amis de tes parents', 'Qui étaient les amis de tes parents, et quelle place avaient-ils ?', 243),
  (244, 17, 'L''amitié selon toi', 'C''est quoi, un vrai ami, pour toi ?', 244),
  (245, 18, 'Un conseil pour la vie', 'Quel conseil voudrais-tu laisser aux générations qui viennent ?', 245),
  (246, 18, 'Ce que tu nous souhaites', 'Que souhaites-tu à ta famille pour les années à venir ?', 246),
  (247, 18, 'Une tradition à garder', 'Quelle tradition de la famille aimerais-tu qu''on continue ?', 247),
  (248, 18, 'Le souvenir que tu laisses', 'Comment aimerais-tu qu''on se souvienne de toi ?', 248),
  (249, 18, 'Une lettre pour plus tard', 'Écris quelques mots à un proche qui lira cette page dans vingt ans.', 249),
  (250, 18, 'Un merci', 'À qui voudrais-tu dire merci, et pour quoi ?', 250);

-- La question de la semaine en cours (si elle venait de l'ancien catalogue) est retirée :
-- la première question de la file prend sa place.
delete from public.weekly_questions
where week_start = public.current_week_start() and question_id is null;

-- ---------------------------------------------------------------------------
-- 4. File de la question de la semaine (10 questions, dans l'ordre)
-- ---------------------------------------------------------------------------

insert into public.question_suggestions (user_id, text, short_title, category_id, status, decided_at) values
  (null, 'Si ta maison brûlait, quel objet sauverais-tu en premier, et pourquoi ?', 'L''objet à sauver', 9, 'accepted', now() - interval '1 day' + interval '0 second'),
  (null, 'Quelle chanson chantait-on en famille, en voiture ou à table ?', 'La chanson de famille', 2, 'accepted', now() - interval '1 day' + interval '1 second'),
  (null, 'Quelle rencontre, même brève, a changé le cours de ta vie ?', 'Une rencontre décisive', 15, 'accepted', now() - interval '1 day' + interval '2 second'),
  (null, 'Raconte un hiver, une tempête ou une canicule dont on parle encore.', 'Un temps dont on parle encore', 12, 'accepted', now() - interval '1 day' + interval '3 second'),
  (null, 'Quel est le plus beau cadeau que tu aies fait à quelqu''un ?', 'Le cadeau que tu as fait', 16, 'accepted', now() - interval '1 day' + interval '4 second'),
  (null, 'Qu''as-tu osé faire pour la première fois sur le tard ?', 'Sur le tard', 13, 'accepted', now() - interval '1 day' + interval '5 second'),
  (null, 'Quel trajet as-tu fait des centaines de fois, et que voyais-tu en chemin ?', 'Un trajet familier', 9, 'accepted', now() - interval '1 day' + interval '6 second'),
  (null, 'Quelle lettre, carte ou message reçu as-tu gardé précieusement ?', 'Un mot gardé', 17, 'accepted', now() - interval '1 day' + interval '7 second'),
  (null, 'Raconte une journée ordinaire de tes 20 ans, du matin au soir.', 'Une journée à 20 ans', 5, 'accepted', now() - interval '1 day' + interval '8 second'),
  (null, 'Quelle saison préfères-tu, et quel souvenir y est attaché ?', 'Ta saison préférée', 13, 'accepted', now() - interval '1 day' + interval '9 second');
