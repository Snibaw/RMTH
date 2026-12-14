-- Snibaw (14 décembre) : l'app passe en français ET en anglais.
-- Chaque texte du catalogue a sa version anglaise (colonnes *_en) ; l'app montre l'une ou l'autre
-- selon la langue du lecteur. Les questions de la semaine gardent aussi leurs deux versions :
-- l'administrateur les relit et les corrige dans l'Admin avant qu'elles partent.
-- Ce que les gens écrivent (pages, post-it, questions aux familles) n'est pas traduit.

-- ---------------------------------------------------------------------------
-- 1. Colonnes anglaises
-- ---------------------------------------------------------------------------

alter table public.categories add column if not exists title_en text;
alter table public.questions add column if not exists short_title_en text;
alter table public.questions add column if not exists full_title_en text;
alter table public.question_suggestions add column if not exists text_en text;
alter table public.question_suggestions add column if not exists short_title_en text;
-- Langue dans laquelle la question a été proposée (celle de l'app du lecteur).
alter table public.question_suggestions add column if not exists lang text not null default 'fr'
  check (lang in ('fr', 'en'));

-- ---------------------------------------------------------------------------
-- 2. Catalogue en anglais : 18 chapitres et 250 questions
-- ---------------------------------------------------------------------------

update public.categories c set title_en = v.t from (values
  (1, 'Origins'),
  (2, 'Childhood'),
  (3, 'School'),
  (4, 'The teenage years'),
  (5, 'Spreading your wings'),
  (6, 'Work'),
  (7, 'Love'),
  (8, 'Being a parent'),
  (9, 'The homes of your life'),
  (10, 'At the table'),
  (11, 'Travels'),
  (12, 'Your times'),
  (13, 'Passions and pastimes'),
  (14, 'Hard times'),
  (15, 'What life taught you'),
  (16, 'Anecdotes'),
  (17, 'Friends'),
  (18, 'For those who come after'),
  (9000, 'Questions of the week')
) v(id, t) where c.id = v.id;

update public.questions q set short_title_en = v.s, full_title_en = v.f from (values
  (1, 'The day you were born', 'What were you told about the day you were born? Where, when, and who was there?'),
  (2, 'Your first name', 'Why were you given your first name? Have you always liked it?'),
  (3, 'Your nicknames', 'What nicknames have you had over the years, and who came up with them?'),
  (4, 'Your family name', 'What do you know about the history of your family name?'),
  (5, 'Your parents before you', 'What do you know about your parents'' lives before you were born?'),
  (6, 'How your parents met', 'How did your parents meet?'),
  (7, 'Your grandparents', 'What do you remember about your grandparents? If you never knew them, what were you told about them?'),
  (8, 'What the elders did for a living', 'What jobs did your parents and grandparents do?'),
  (9, 'Where the family comes from', 'What region or country does your family come from? Did anyone leave to settle somewhere else?'),
  (10, 'A one-of-a-kind ancestor', 'Is there an ancestor in the family whose story people still tell?'),
  (11, 'An old photo', 'Which old family photo moves you the most? Tell us what it shows.'),
  (12, 'The world when you were born', 'What was the world like the year you were born? What has changed the most since?'),
  (13, 'Your first memory', 'What is your very first memory? How old were you?'),
  (14, 'Your childhood home', 'Describe the house you grew up in, room by room if you can.'),
  (15, 'Your bedroom', 'What was your bedroom like? Did you share it with anyone?'),
  (16, 'Your brothers and sisters', 'Tell us about your brothers and sisters: their personalities, and your place among them.'),
  (17, 'The house rules', 'What were the house rules, and which ones did you get around?'),
  (18, 'Your favorite game', 'What did you love to play, and with whom?'),
  (19, 'Your favorite toy', 'Which toy or stuffed animal did you never let go of?'),
  (20, 'A board game', 'What board game did your family play, and who always won?'),
  (21, 'Your neighborhood friends', 'Who were your childhood friends, and what did you do together?'),
  (22, 'Big trouble', 'What''s the worst mischief you ever got up to? Did you get caught?'),
  (23, 'After-school snack', 'What did you eat for your after-school snack, and who made it?'),
  (24, 'A childhood smell', 'What smell takes you straight back to your childhood?'),
  (25, 'Summer vacations', 'Where did you spend your summer vacations, and how did you fill your days?'),
  (26, 'The holidays', 'What were the end-of-year holidays like when you were a child? Was there a gift you never forgot?'),
  (27, 'A birthday', 'Tell us about a childhood birthday you never forgot.'),
  (28, 'A cartoon', 'What cartoon or TV show did you watch without ever missing an episode?'),
  (29, 'Your childhood fears', 'What were you afraid of when you were a child?'),
  (30, 'Your childhood dream', 'As a child, what did you dream of doing when you grew up?'),
  (31, 'A pet', 'Did you have a pet when you were a child? Tell us about it.'),
  (32, 'Sundays', 'What was an ordinary Sunday like when you were a child?'),
  (33, 'An adult who mattered', 'Apart from your parents, which adult mattered to you when you were a child?'),
  (34, 'Your childhood photo', 'Which photo of you as a child has the best story behind it?'),
  (35, 'The first day of school', 'Do you remember your first day of school? Tell us about it.'),
  (36, 'The way to school', 'How did you get to school, and what happened along the way?'),
  (37, 'A teacher', 'Which teacher mattered to you, and why?'),
  (38, 'Your favorite subject', 'What was your favorite subject, and the one you hated?'),
  (39, 'The playground', 'What games were played in your school playground?'),
  (40, 'The school cafeteria', 'What do you remember about the school cafeteria? A dish you couldn''t stand?'),
  (41, 'A school friendship', 'Which school friendship meant the most to you? Are you still in touch?'),
  (42, 'A report card that caused a stir', 'Tell us about a grade or report card that caused a stir at home.'),
  (43, 'A punishment at school', 'What''s the most memorable punishment you got at school?'),
  (44, 'An injustice at school', 'Did you experience an injustice at school? Tell us about it.'),
  (45, 'Speaking in front of the class', 'Do you remember the first time you had to speak in front of the whole class?'),
  (46, 'A school trip', 'Which school outing or trip left you with a memory?'),
  (47, 'Exams', 'Which exam or diploma made you the most nervous, and how did it go?'),
  (48, 'Your school bag', 'What was in your school bag? Have you kept anything from those years?'),
  (49, 'The last day', 'How did your very last day of school go?'),
  (50, 'What school taught you', 'Apart from the lessons, what did school really teach you?'),
  (51, 'Starting middle school', 'How did you feel about starting middle school?'),
  (52, 'Your teenage look', 'Describe the teenager you were: your hairstyle, your favorite clothes, your style.'),
  (53, 'Your music', 'What music did you listen to at 15, and what did you listen to it on?'),
  (54, 'Your teenage passions', 'What were you passionate about as a teenager?'),
  (55, 'Your crowd', 'Who did you hang out with, and where did you meet up?'),
  (56, 'Going out', 'What was your favorite night out? What time did you have to be home?'),
  (57, 'Your first phone', 'What was your first phone, and how did you use it?'),
  (58, 'Your first love', 'Tell us about your first love, or your first crush.'),
  (59, 'Your first heartbreak', 'Tell us about your first heartbreak.'),
  (60, 'Arguments with your parents', 'What did you argue about with your parents as a teenager?'),
  (61, 'Your rebellious phase', 'What was your biggest rebellious phase, and what were you rebelling against?'),
  (62, 'Behind their backs', 'What did you do behind your parents'' backs as a teenager?'),
  (63, 'A first time', 'Tell us about a memorable "first time": first concert, first party, first trip without your parents.'),
  (64, 'Your idol', 'Who did you look up to back then? A star, an athlete, someone close to you?'),
  (65, 'Your first money', 'How did you earn your first money, and what did you do with it?'),
  (66, 'Your dreams at 16', 'At 16, how did you imagine your adult life?'),
  (67, 'The day you grew up', 'Was there a moment when you felt you were no longer a child?'),
  (68, 'Leaving home', 'When and how did you leave your parents'' home?'),
  (69, 'Your first place', 'Describe your very first place of your own: the size, the furniture, the rent.'),
  (70, 'Your studies', 'What did you do after school, and why did you choose it?'),
  (71, 'Military service', 'Did you do military service or civic service? Tell us about it.'),
  (72, 'Your driving test', 'How did your driving test go?'),
  (73, 'Your first car', 'Tell us about your first car: how you got it, and where it took you.'),
  (74, 'Managing money', 'How did you learn to manage your money?'),
  (75, 'A first big purchase', 'What was your first big purchase, and how did you pay for it?'),
  (76, 'A first responsibility', 'What was your first real adult responsibility?'),
  (77, 'Learning on the job', 'What part of adult life did you have to learn as you went?'),
  (78, 'Doubts', 'What doubts did you have as you became an adult?'),
  (79, 'What you''d tell your 20-year-old self', 'What would you say to the person you were at 20?'),
  (80, 'Your first job', 'Tell us about your first real job: where it was, how much you earned, and your first day.'),
  (81, 'The jobs of your life', 'What jobs have you had, in order?'),
  (82, 'Choosing your job', 'Did you choose your job, or did it choose you?'),
  (83, 'The click', 'When did you realize what your path was?'),
  (84, 'A mentor', 'Did someone teach you your trade or take you under their wing?'),
  (85, 'A typical day', 'Describe an ordinary workday, from waking up to getting home.'),
  (86, 'An unforgettable colleague', 'Which colleague left you with a memory, good or bad?'),
  (87, 'A boss', 'Tell us about a manager or boss you never forgot.'),
  (88, 'The atmosphere at work', 'Which work atmosphere did you like the most, or the least?'),
  (89, 'Your pride at work', 'What work or achievement still makes you proud today?'),
  (90, 'A rough day at work', 'Tell us about a workday when everything went wrong.'),
  (91, 'A mistake that helped you grow', 'Which mistake at work taught you the most?'),
  (92, 'Busy times', 'How did you cope during rush periods or times of heavy pressure?'),
  (93, 'The tools of the trade', 'What tools or machines did you use? Which ones have since disappeared?'),
  (94, 'Changing course', 'Did you change jobs or direction along the way? Why?'),
  (95, 'Another job', 'If you could do a completely different job, which would you choose?'),
  (96, 'Retirement', 'How did you experience retiring, or how do you imagine it?'),
  (97, 'The meeting', 'How did you meet the person who shares, or shared, your life?'),
  (98, 'Love at first sight', 'Have you ever experienced love at first sight? Tell us about it.'),
  (99, 'What drew you in', 'What first attracted you to this person?'),
  (100, 'The first date', 'Tell us about your first date.'),
  (101, 'The first move', 'Who made the first move, and how?'),
  (102, 'Meeting the in-laws', 'How did your first meeting with the other person''s family go?'),
  (103, 'The big day', 'Tell us about your wedding day, your union, or the day you decided to live together.'),
  (104, 'Your song', 'Do you have a song of your own? What''s its story?'),
  (105, 'Something crazy for love', 'What crazy thing have you done for love?'),
  (106, 'A surprise', 'Tell us about a surprise you gave or received out of love.'),
  (107, 'Long-distance love', 'Have you had a long-distance relationship? How did you make it work?'),
  (108, 'A memorable argument', 'Tell us about an argument you laugh about today.'),
  (109, 'A love note', 'Do you keep a letter, a note or an object from this story? Tell us what it means.'),
  (110, 'What keeps you together', 'What kept you together, through good days and bad?'),
  (111, 'Love according to you', 'Looking back, what is love to you?'),
  (112, 'The news', 'How did you find out you were going to be a parent?'),
  (113, 'Your first child''s arrival', 'Tell us about the day your first child was born, or arrived.'),
  (114, 'Choosing the names', 'How did you choose your children''s names?'),
  (115, 'The first months', 'How did the first months with a baby at home go?'),
  (116, 'Each one''s personality', 'How would you describe each of your children when they were little?'),
  (117, 'Something a child said', 'What word or sentence from your children still makes you smile?'),
  (118, 'Your children''s mischief', 'Tell us about some mischief your children got up to that makes you laugh today.'),
  (119, 'Your family rituals', 'What rituals did you have as a family: bedtime stories, Sunday outings, a song?'),
  (120, 'Vacations with the children', 'Tell us about a vacation with your children that you still talk about.'),
  (121, 'A parent''s fear', 'What was your biggest scare as a parent?'),
  (122, 'Doing things differently', 'What did you want to do differently from your own parents?'),
  (123, 'What you passed on', 'What did you try to pass on to your children?'),
  (124, 'A proud moment', 'Tell us about a proud moment you owe to your children.'),
  (125, 'The children leaving home', 'How did you feel when your children left home?'),
  (126, 'Becoming a grandparent', 'How did you find out you were going to be a grandparent, and what did it change?'),
  (127, 'All your addresses', 'Where have you lived? List the places, in order.'),
  (128, 'Your favorite place', 'Of all the places you''ve lived, which do you like best, and why?'),
  (129, 'City or countryside', 'City or countryside: where did you prefer living, and why?'),
  (130, 'A move', 'Tell us about a memorable move.'),
  (131, 'The neighbors', 'Tell us about neighbors you never forgot.'),
  (132, 'Your own corner', 'In your home, which corner is yours, and why?'),
  (133, 'The garden', 'Did you have a garden or a vegetable patch? What did you grow?'),
  (134, 'An object with a story', 'Which object in the house has a story? Where does it come from?'),
  (135, 'Life in the house', 'What sounds and habits set the rhythm of daily life at home?'),
  (136, 'Your village, your neighborhood', 'How has the village or neighborhood of your childhood changed?'),
  (137, 'The dish of your childhood', 'Which dish from your childhood would you love to taste one more time?'),
  (138, 'What you refused to eat', 'What food did you refuse to eat as a child? And today?'),
  (139, 'The family recipe', 'Which recipe is handed down in the family? Write it the way you''d make it.'),
  (140, 'The big meals', 'What were the big family meals like? Who sat where?'),
  (141, 'Holiday food', 'What did your family eat on holidays?'),
  (142, 'Shopping back then', 'How did people do their shopping when you were young?'),
  (143, 'Your specialty', 'Which dish do you make best, and who taught you?'),
  (144, 'Your comfort food', 'Which dish is sure to cheer you up?'),
  (145, 'An unforgettable meal', 'Tell us about a meal you''ll never forget, at a restaurant or elsewhere.'),
  (146, 'Your first trip', 'What was your first real trip, and what do you remember from it?'),
  (147, 'Setting off on vacation', 'How did your family set off on vacation: the car, the luggage, the road?'),
  (148, 'A first time on a trip', 'Tell us about a first time: first plane, first time at the sea or in the mountains.'),
  (149, 'The best trip', 'What is the most beautiful trip of your life?'),
  (150, 'A breathtaking place', 'Which place took your breath away the first time you saw it?'),
  (151, 'A trip gone wrong', 'Tell us about a trip where nothing went as planned.'),
  (152, 'Lost on the way', 'Tell us about a time on a trip when you had no idea where you were.'),
  (153, 'A culture shock', 'Tell us about a culture shock you experienced while traveling.'),
  (154, 'Someone met along the way', 'Tell us about someone you met while traveling.'),
  (155, 'A dish from elsewhere', 'Which dish you tasted on a trip would you love to eat again?'),
  (156, 'The souvenir you brought back', 'What souvenir did you bring back from a trip, and what story does it tell?'),
  (157, 'What travel taught you', 'How has traveling changed the way you see the world?'),
  (158, 'The dream trip', 'Which trip have you never taken and would still love to?'),
  (159, 'A historic event', 'Which historic event did you witness up close? Where were you that day?'),
  (160, 'A fear of the times', 'What collective fear have you lived through: a crisis, a war, an epidemic?'),
  (161, 'The first screens', 'Do you remember the first television, phone or computer in your home?'),
  (162, 'The arrival of the internet', 'How did you experience the arrival of the internet and cell phones?'),
  (163, 'What things cost', 'What did bread, a coffee or a movie ticket cost when you were young?'),
  (164, 'Fashion', 'Which fashion from your youth makes you smile today?'),
  (165, 'What has disappeared', 'What existed in your youth that has completely disappeared?'),
  (166, 'An invention', 'Which invention changed your everyday life the most?'),
  (167, 'A step forward', 'Which change in your lifetime do you find the most positive?'),
  (168, 'What you miss from before', 'What do you miss from the days of your youth?'),
  (169, 'Keeping in touch', 'How did people keep in touch when you were young?'),
  (170, 'Nature changing', 'What changes in nature and the climate have you noticed over your life?'),
  (171, 'The world of tomorrow', 'How do you imagine the world in thirty years?'),
  (172, 'Your great passion', 'Which passion has lasted the longest in your life, and how did it start?'),
  (173, 'Sports', 'Which sport did you play or follow passionately?'),
  (174, 'A book', 'Which book mattered to you, and why?'),
  (175, 'A movie', 'Which movie could you watch ten times?'),
  (176, 'The song of your life', 'Which song brings back memories, and which ones?'),
  (177, 'An artist', 'Which artist, singer or painter has been with you for a long time?'),
  (178, 'Handmade', 'What do you like to make, fix or create with your hands?'),
  (179, 'A hidden talent', 'Do you have a talent that few people know about?'),
  (180, 'A collection', 'Have you ever collected something? Tell us about it.'),
  (181, 'A competition', 'Have you ever taken part in a competition or contest? Tell us about it.'),
  (182, 'The great outdoors', 'Which outdoor activity do you prefer: walking, fishing, cycling, gardening?'),
  (183, 'Your place to unwind', 'Where do you like to go to recharge?'),
  (184, 'A passion given up', 'Have you given up a passion? Why?'),
  (185, 'Passing on a passion', 'Have you passed one of your passions on to someone?'),
  (186, 'What you wish you''d learned', 'Which activity would you have liked to learn, and what stopped you?'),
  (187, 'A hard time', 'What hard time did you go through, and what helped you hold on?'),
  (188, 'Someone not to forget', 'Which person who has passed away would you like the family never to forget? Tell us about them.'),
  (189, 'When health failed', 'Did an illness or an accident change your life or the life of someone close to you?'),
  (190, 'Making ends meet', 'Did you go through a time when money was short? How did you manage?'),
  (191, 'A departure', 'Which departure or separation was the hardest for you?'),
  (192, 'A family falling-out', 'Did a falling-out ever divide members of your family? How did it end?'),
  (193, 'Courage', 'Tell us about a time when you had to show courage.'),
  (194, 'An emergency', 'Have you ever helped someone in an emergency?'),
  (195, 'Someone who was there', 'Who was there for you at the worst moment?'),
  (196, 'What hardship taught you', 'What did you learn about yourself going through a hard time?'),
  (197, 'Your greatest pride', 'What is your greatest source of pride in life?'),
  (198, 'A regret', 'Is there something you regret not having done?'),
  (199, 'A decision that changed everything', 'Which decision changed the course of your life the most?'),
  (200, 'The best advice you got', 'What''s the best advice you''ve ever been given, and who gave it to you?'),
  (201, 'Your values', 'What are the three values that matter most to you?'),
  (202, 'A role model', 'Which person has been a role model for you?'),
  (203, 'A moment of happiness', 'Tell us about a moment of pure happiness.'),
  (204, 'Gratitude', 'What are you most grateful for in your life?'),
  (205, 'Changing your mind', 'What have you completely changed your mind about over the years?'),
  (206, 'An injustice', 'Which injustice made you react, and what did you do?'),
  (207, 'A sacrifice', 'What sacrifice have you made for someone or for your values?'),
  (208, 'Freedom', 'What does freedom mean to you?'),
  (209, 'A good person', 'To you, what does it mean to be a good person?'),
  (210, 'What really matters', 'Looking back, what really matters in a life?'),
  (211, 'Your motto', 'Do you have a saying or a motto that guides you?'),
  (212, 'A day to live again', 'If you could live one single day of your life again, which would you choose?'),
  (213, 'Getting older', 'As you got older, what turned out better than you imagined?'),
  (214, 'A fit of laughter', 'Tell us about a fit of laughter you still remember.'),
  (215, 'Your most embarrassing moment', 'Tell us about your most embarrassing moment, now that you can laugh about it.'),
  (216, 'A blunder', 'What''s the biggest blunder you''ve ever made?'),
  (217, 'An incredible coincidence', 'Tell us about an incredible coincidence that happened to you.'),
  (218, 'The big scare', 'What''s the biggest scare of your life?'),
  (219, 'A famous person', 'Have you ever run into a famous person? Tell us about it.'),
  (220, 'The story that always comes up', 'Which family story comes up at every meal?'),
  (221, 'A bet', 'Tell us about a bet, won or lost.'),
  (222, 'A kitchen disaster', 'Tell us about a failed dish or a disaster in the kitchen.'),
  (223, 'A memorable breakdown', 'Tell us about a breakdown, of a car or something else, that turned into an adventure.'),
  (224, 'A good prank', 'What prank did you pull, or fall for?'),
  (225, 'A little lie', 'What little lie did you tell that nobody ever found out about?'),
  (226, 'A mix-up', 'Tell us about a misunderstanding that turned comical.'),
  (227, 'A gift gone wrong', 'Tell us about a gift gone wrong, given or received.'),
  (228, 'A costume', 'Tell us about a memorable costume or costume party.'),
  (229, 'Lost and found', 'Tell us about a time you lost something important and found it again.'),
  (230, 'An unforgettable evening', 'Which evening will stay etched in your memory?'),
  (231, 'A stroke of luck', 'Tell us about a day when luck was on your side.'),
  (232, 'An animal story', 'Tell us a funny story involving an animal.'),
  (233, 'Your first friendship', 'Who was your first real friend, and how did the friendship begin?'),
  (234, 'Your best friend', 'How did you meet your best friend?'),
  (235, 'A lifelong friendship', 'Which friendship has lasted the longest, and what keeps it going?'),
  (236, 'An unexpected friendship', 'Tell us about a friendship that began where you least expected it.'),
  (237, 'A helping hand', 'Tell us about a time when a friend was really there for you.'),
  (238, 'Vacations with friends', 'Tell us about a vacation or trip with friends.'),
  (239, 'Your rituals', 'Do you have a ritual with friends: a meal, an outing, a yearly get-together?'),
  (240, 'A memory for two', 'Which memory belongs only to you and a friend?'),
  (241, 'A falling-out', 'Tell us about an argument between friends, and how it ended.'),
  (242, 'A lost friendship', 'Who did you lose touch with, and why?'),
  (243, 'Your parents'' friends', 'Who were your parents'' friends, and what place did they have in your life?'),
  (244, 'Friendship according to you', 'To you, what is a true friend?'),
  (245, 'Advice for life', 'What advice would you like to leave to the generations to come?'),
  (246, 'What you wish for us', 'What do you wish for your family in the years to come?'),
  (247, 'A tradition to keep', 'Which family tradition would you like us to carry on?'),
  (248, 'The memory you leave', 'How would you like to be remembered?'),
  (249, 'A letter for later', 'Write a few words to a loved one who will read this page in twenty years.'),
  (250, 'A thank you', 'Who would you like to thank, and for what?')
) v(id, s, f) where q.id = v.id;

-- File des questions de la semaine (questions du catalogue mises en file le 10 décembre)
update public.question_suggestions s set short_title_en = v.s, text_en = v.f from (values
  ('Si ta maison brûlait, quel objet sauverais-tu en premier, et pourquoi ?', 'The object to save', 'If your house were on fire, which object would you save first, and why?'),
  ('Quelle chanson chantait-on en famille, en voiture ou à table ?', 'The family song', 'What song did your family sing together, in the car or at the table?'),
  ('Quelle rencontre, même brève, a changé le cours de ta vie ?', 'A life-changing encounter', 'Which encounter, even a brief one, changed the course of your life?'),
  ('Raconte un hiver, une tempête ou une canicule dont on parle encore.', 'Weather people still talk about', 'Tell us about a winter, a storm or a heat wave people still talk about.'),
  ('Quel est le plus beau cadeau que tu aies fait à quelqu''un ?', 'The gift you gave', 'What''s the most beautiful gift you''ve ever given someone?'),
  ('Qu''as-tu osé faire pour la première fois sur le tard ?', 'Late in life', 'What did you dare to do for the first time late in life?'),
  ('Quel trajet as-tu fait des centaines de fois, et que voyais-tu en chemin ?', 'A familiar route', 'Which route have you traveled hundreds of times, and what did you see along the way?'),
  ('Quelle lettre, carte ou message reçu as-tu gardé précieusement ?', 'A note you kept', 'Which letter, card or message have you treasured and kept?'),
  ('Raconte une journée ordinaire de tes 20 ans, du matin au soir.', 'A day at 20', 'Tell us about an ordinary day when you were 20, from morning to night.'),
  ('Quelle saison préfères-tu, et quel souvenir y est attaché ?', 'Your favorite season', 'Which season do you like best, and what memory goes with it?')
) v(t, s, f) where btrim(s.text) = v.t and s.text_en is null;

-- Questions de la semaine déjà publiées depuis la file : leur version anglaise suit
update public.questions q set
  short_title_en = coalesce(q.short_title_en, s.short_title_en),
  full_title_en = coalesce(q.full_title_en, s.text_en)
from public.question_suggestions s
where s.status = 'published' and s.question_id = q.id and s.text_en is not null;

-- ---------------------------------------------------------------------------
-- 3. Question de la semaine : la version anglaise suit la question
-- ---------------------------------------------------------------------------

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
      coalesce((select c.id from public.categories c where c.id = s.category_id), 9000),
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

drop function if exists public.weekly_question();
create function public.weekly_question()
returns table (question_id bigint, week_start date, short_title text, full_title text, category_id bigint,
               short_title_en text, full_title_en text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  qid bigint := public.publish_weekly_question();
begin
  return query
  select q.id, public.current_week_start(), q.short_title, q.full_title, q.category_id,
         q.short_title_en, q.full_title_en
  from public.questions q where q.id = qid;
end;
$$;
revoke all on function public.weekly_question() from public, anon;
grant execute on function public.weekly_question() to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Propositions : la langue du lecteur, et les deux versions dans l'Admin
-- ---------------------------------------------------------------------------

drop function if exists public.suggest_question(text);
create function public.suggest_question(p_text text, p_lang text default 'fr')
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
  insert into public.question_suggestions (user_id, text, lang)
  values (me, t, case when p_lang = 'en' then 'en' else 'fr' end);
end;
$$;
revoke all on function public.suggest_question(text, text) from public, anon;
grant execute on function public.suggest_question(text, text) to authenticated;

drop function if exists public.admin_question_suggestions();
create function public.admin_question_suggestions()
returns table (id bigint, who text, text text, text_en text, lang text, status text, created_at timestamptz,
               queue_rank integer)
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

-- Accepter (avec les deux versions éventuellement corrigées), modifier une question déjà dans la
-- file (sans changer sa place), ou refuser ; refuser retire aussi de la file.
drop function if exists public.admin_decide_suggestion(bigint, boolean, text);
create function public.admin_decide_suggestion(p_id bigint, p_accept boolean, p_text text default null,
                                               p_text_en text default null)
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
      text_en = coalesce(e, q.text_en),
      -- Texte corrigé : l'ancien titre court ne colle plus, il sera refait à partir du texte.
      short_title = case when t is not null and t <> q.text then null else q.short_title end,
      short_title_en = case when e is not null and e is distinct from q.text_en then null else q.short_title_en end,
      decided_at = case when q.status = 'accepted' and p_accept then q.decided_at else now() end
  where q.id = p_id and q.status in ('pending', 'accepted');
  if not found then raise exception 'Proposition introuvable ou déjà publiée' using errcode = 'P0002'; end if;
end;
$$;
revoke all on function public.admin_decide_suggestion(bigint, boolean, text, text) from public, anon;
grant execute on function public.admin_decide_suggestion(bigint, boolean, text, text) to authenticated;
