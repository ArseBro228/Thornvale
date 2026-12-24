-- v0.40.9: the first evening. What a new hero is told, and how far they have to walk for it.
--   1. A hero without a side walks the roads of Hearthmoor Isle in half the time.
--   2. A steward's quest whose goal lies in another land is handed in from the quest log, wherever the hero stands.
--   3. Two bounties for the hunting ground at the gate of every capital, from level 6 and from level 8.
--   4. "While you were away" tells of a hero whom the dark brought down meanwhile.
--   5. Texts: no crafting on the road, no wrong number of trainers, and the articles of three sides.
-- It runs in one transaction and may be run again.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. The roads of the isle
-- ------------------------------------------------------------------------------------------------

/* What a road takes for this hero, as a part of its length: half for a newcomer between two places of the isle. The client: isleMul() in lib/types.ts. */
create or replace function public.isle_pace(cid uuid, p_from text, p_to text)
 returns numeric
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select case when public.on_isle(p_from) and public.on_isle(p_to)
                   and exists (select 1 from public.characters c where c.id = cid and c.side is null) then 0.5 else 1 end
$function$;
revoke all on function public.isle_pace(uuid, text, text) from public, anon, authenticated;

select pg_temp.patch('public.travel(text)', $a$                                                        * (1 - public.mount_speed(c.id))));$a$,
  $b$                                                        * (1 - public.mount_speed(c.id))
                                                        * public.isle_pace(c.id, (select region from public.zones where id = c.location), z.region) /* v0409 */));$b$);
select pg_temp.patch('public.walk_leg_secs(uuid, text, text)', $a$public.clime_fx_zone(p_to, 'travel', now()) /* v0271 */)::int$a$,
  $b$public.clime_fx_zone(p_to, 'travel', now()) /* v0271 */
         * public.isle_pace(cid, (select region from public.zones where id = p_from), (select region from public.zones where id = p_to)) /* v0409 */)::int$b$);
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamp with time zone)', $a$  hold := public.beat_wait(bt, p_at)$a$,
  $b$  secs := greatest(60, secs * public.isle_pace(cid, cur, r.id));  /* v0409 */
  hold := public.beat_wait(bt, p_at)$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. The steward is told by letter
-- ------------------------------------------------------------------------------------------------

/* The steward's own work in a land that is not the steward's: it is paid where the hero stands. */
create or replace function public.quest_afar(q public.quests)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select q.npc = 'steward' and q.kind in ('land', 'zone', 'kill') and coalesce((
    select g.land <> h.region
      from (select case q.kind when 'land' then q.target
                               when 'zone' then (select z.region from public.zones z where z.id = q.target)
                               else (select z.region from public.monsters m join public.zones z on z.id = m.zone_id where m.id = q.target) end as land) g,
           public.sides s join public.city_spots cs on cs.id = lower(s.capital) || '_steward' join public.zones h on h.id = cs.city
     where s.id = split_part(q.id, '_', 2)), false)
$function$;
revoke all on function public.quest_afar(public.quests) from public, anon, authenticated;

select pg_temp.patch('public.claim_quest_v0206(text)', $a$  c := public.quest_giver_require(q);   /* v0215 */$a$,
  $b$  if public.quest_afar(q) then   /* v0409: from the quest log, but never in the middle of a fight */
    c := public.my_hero();
    if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
    if c.action in ('fight', 'pvp') then raise exception '%', public.busy_why(c); end if;
  else c := public.quest_giver_require(q); end if;   /* v0215 */$b$);
select pg_temp.patch('public.get_city_state_core()', $a$'repeatable', q.repeatable,$a$, $b$'repeatable', q.repeatable, 'afar', public.quest_afar(q) /* v0409 */,$b$);

-- ------------------------------------------------------------------------------------------------
-- 3. Bounties at the gate
-- ------------------------------------------------------------------------------------------------

-- The first counts every win at the place, the second only its level 8 monster. Paid like the bounty of a land of the same level.
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select 'gate_' || h.city || '_' || v.n, 'board',
       'Bounty: ' || case v.n when 1 then z.name else m.name end,
       case v.n when 1 then format('%s can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.', z.name)
                else format('At the gate they grumble about one kind more than any other: %s. The guard pays for fifteen.', m.name) end,
       v.lvl, case v.n when 1 then 'zone' else 'kill' end, case v.n when 1 then z.id else m.id end, 15,
       v.lvl + 2, 90 * (v.lvl + 2) + 75, 108 * (v.lvl + 2) + 54, true, 101 + v.lvl - (case v.n when 1 then 1 else 0 end), z.region
  from (select cs.city from public.sides s join public.city_spots cs on cs.id = lower(s.capital) || '_steward') h
  join public.zones z on z.id = 'hh_' || h.city
  join public.monsters m on m.zone_id = z.id and m.level = 8 and m.kind = 'normal'
 cross join (values (1, 6), (2, 8)) v(n, lvl)
on conflict (id) do update set title = excluded.title, intro = excluded.intro, min_level = excluded.min_level, kind = excluded.kind, target = excluded.target,
  need = excluded.need, target_level = excluded.target_level, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, sort = excluded.sort, land = excluded.land;

-- ------------------------------------------------------------------------------------------------
-- 4. While you were away
-- ------------------------------------------------------------------------------------------------

select pg_temp.patch('public.while_away()', $a$and l.kind not in ('win', 'loss', 'loot') order by$a$,
  $b$and (l.kind not in ('win', 'loss', 'loot') or (l.kind = 'loss' and l.body like 'While you were away%') /* v0409 */) order by$b$);

-- ------------------------------------------------------------------------------------------------
-- 5. Texts, and Auto-Battle as a part of the story
-- ------------------------------------------------------------------------------------------------

update public.quests set intro = replace(intro, 'The road is long: read, craft or talk on the way.',
    'The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.')
 where id like 'first\_%\_4' and intro like '%The road is long: read, craft or talk on the way.%';
update public.quests set intro = replace(intro, 'eight trainers each take one kind of hero', 'every trainer takes one kind of hero')
 where id = 'story_calling' and intro like '%eight trainers each take one kind of hero%';
update public.quests set intro = regexp_replace(intro, 'every soldier of (Free City of Ashcross|Sunreach Dominion|Sylvarran Covenant) needs', 'every soldier of the \1 needs')
 where id like 'first\_%\_2' and intro ~ 'every soldier of (Free City of Ashcross|Sunreach Dominion|Sylvarran Covenant) needs';

-- Five wins at Millbrook unlock Auto-Battle on the isle: that is the moment to show it (the card: lib/storyline.ts).
update public.quests set requires = 'story_mill' where id = 'story_auto' and requires is distinct from 'story_mill';

-- ---- Ukrainian (written by scripts/l10n0316/gen.mjs) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;

-- Interface, patch notes and journal lines (38)
with t(k, uk, src) as (values
  ('Good for a first hero', 'Добре для першого героя', 'Good for a first hero'),
  ('One for each way to fight, and none has a rule of its own to learn first.', 'По одному на кожен спосіб бою, і жоден не має власного правила, яке треба спершу вивчити.', 'One for each way to fight, and none has a rule of its own to learn first.'),
  ('More unusual', 'Незвичніші', 'More unusual'),
  ('Most fight by a rule of their own. You can take any of them right now too.', 'Більшість б''ється за власним правилом. Будь-який із них теж можна взяти просто зараз.', 'Most fight by a rule of their own. You can take any of them right now too.'),
  ('Close up: takes the most blows and hits back.', 'Зблизька: витримує найбільше ударів і дає здачі.', 'Close up: takes the most blows and hits back.'),
  ('From afar: shoots before the monster arrives. Needs arrows.', 'Здалеку: стріляє, перш ніж ворог підійде. Потрібні стріли.', 'From afar: shoots before the monster arrives. Needs arrows.'),
  ('With magic: strikes the hardest, but breaks easily.', 'Магією: б''є найсильніше, але сам тендітний.', 'With magic: strikes the hardest, but breaks easily.'),
  ('With light: fights and heals, alone or for a party.', 'Світлом: б''ється й лікує, сам або в загоні.', 'With light: fights and heals, alone or for a party.'),
  ('All right', 'Гаразд', 'All right'),
  ('You lost no gold, but you need to rest.', 'Золота ви не втратили, але вам треба перепочити.', 'You lost no gold, but you need to rest.'),
  ('<strong>The story of your banner.</strong> The steward has eleven more quests, one for almost every second level from 10 to 30: your subclass and your specialization, lands, dungeon guardians and bosses, a different story for each of the seven sides. A quest that leads into another land is handed in from your quest log, wherever you stand. Three of them pay with a <strong>gift of the crown</strong> made for your class: a ring around level 15, a necklace around 21 and an artifact at 30.', '<strong>Історія вашого стягу.</strong> Намісник має ще одинадцять завдань, майже на кожен другий рівень від 10 до 30: підклас і спеціалізація, краї, вартові підземель і боси, своя історія для кожної із семи сторін. Завдання, що веде в інший край, здають із журналу завдань, хоч би де ви стояли. За три з них платять <strong>дарунком корони</strong>, зробленим для вашого класу: перстень близько 15 рівня, намисто близько 21 й артефакт на 30.', '<strong>The story of your banner.</strong> The steward has eleven more quests, one for almost every second level from 10 to 30: your subclass and your specialization, lands, dungeon guardians and bosses, a different story for each of the seven sides. A quest that leads into another land is handed in from your quest log, wherever you stand. Three of them pay with a <strong>gift of the crown</strong> made for your class: a ring around level 15, a necklace around 21 and an artifact at 30.'),
  ('<strong>Between lands</strong> you take a long road from the <strong>world map</strong> (tap the land and press Set out). A long road takes <strong>30 to 60 minutes on foot</strong>, and only a few minutes on a good horse (see Horses). On Hearthmoor Isle a newcomer walks the short roads in half the time: a minute and a half at most. It arrives at the land''s first place, where something may be waiting. Pick any land you know of and the shortest known way is taken, one long road after another, or plan a route with your own stops in order. There are no level locks: you may go anywhere at your own risk (⚠ marks lands well above you). Turn back, or stop at the next land, any time.', '<strong>Між краями</strong> ведуть довгі дороги з <strong>мапи світу</strong> (торкніться краю й натисніть «Вирушити»). Довга дорога забирає <strong>від 30 до 60 хвилин пішки</strong> і лише кілька хвилин на доброму коні (див. «Коні»). На острові Гартмур новачок долає короткі дороги вдвічі швидше: щонайбільше за півтори хвилини. Дорога приводить до першого місця краю, де на вас може хтось чекати. Оберіть будь-який відомий край, і ви підете найкоротшим відомим шляхом, однією довгою дорогою за іншою, або складіть маршрут із власними зупинками. Обмежень за рівнем немає: іти можна куди завгодно на власний ризик (⚠ позначає краї, набагато сильніші за вас). Повернути назад чи зупинитися в наступному краї можна будь-коли.', '<strong>Between lands</strong> you take a long road from the <strong>world map</strong> (tap the land and press Set out). A long road takes <strong>30 to 60 minutes on foot</strong>, and only a few minutes on a good horse (see Horses). On Hearthmoor Isle a newcomer walks the short roads in half the time: a minute and a half at most. It arrives at the land''s first place, where something may be waiting. Pick any land you know of and the shortest known way is taken, one long road after another, or plan a route with your own stops in order. There are no level locks: you may go anywhere at your own risk (⚠ marks lands well above you). Turn back, or stop at the next land, any time.'),
  ('On iPhone and iPad save your hero first, then log in from the new icon: it starts without the hero you play here.', 'На iPhone та iPad спершу збережіть героя, а тоді увійдіть через нову іконку: вона відкривається без героя, яким ви граєте тут.', 'On iPhone and iPad save your hero first, then log in from the new icon: it starts without the hero you play here.'),
  ('You play as a guest, and Safari forgets a guest who stays away for a week: {0} would be gone. An email and a password keep your hero.', 'Ви граєте як гість, а Safari забуває гостя, якого не було тиждень: ваш герой {0} зникне. Пошта й пароль збережуть його.', 'You play as a guest, and Safari forgets a guest who stays away for a week: {0} would be gone. An email and a password keep your hero.'),
  ('On iPhone and iPad the icon on the home screen starts without the hero you play here. Save your hero first, then add the icon and log in from it.', 'На iPhone та iPad іконка на початковому екрані відкривається без героя, яким ви граєте тут. Спершу збережіть героя, а тоді додайте іконку й увійдіть через неї.', 'On iPhone and iPad the icon on the home screen starts without the hero you play here. Save your hero first, then add the icon and log in from it.'),
  ('Open Thornvale from its new icon and log in there.', 'Відкрийте Thornvale через нову іконку й увійдіть там.', 'Open Thornvale from its new icon and log in there.'),
  ('Auto-Battle is running.', 'Автобій триває.', 'Auto-Battle is running.'),
  ('Stop it', 'Зупинити', 'Stop it'),
  ('Your hero fights on alone, also while you are away. Stop it whenever you like.', 'Ваш герой б''ється далі сам, навіть коли вас немає. Зупинити можна будь-коли.', 'Your hero fights on alone, also while you are away. Stop it whenever you like.'),
  ('{0} of {1} wins against {2}: then Auto-Battle fights it for you.', 'Перемоги: {0} з {1}, ворог: {2}. Далі з ним за вас битиметься автобій.', '{0} of {1} wins against {2}: then Auto-Battle fights it for you.'),
  ('You are hurt ({0}% HP), and the dark lets no wound close here.', 'Ви поранені ({0}% здоров''я), а в темряві тут рани не гояться.', 'You are hurt ({0}% HP), and the dark lets no wound close here.'),
  ('Use a bandage or go back to town.', 'Накладіть бинт або поверніться до міста.', 'Use a bandage or go back to town.'),
  ('Go back to town.', 'Поверніться до міста.', 'Go back to town.'),
  ('🩹 Use a bandage', '🩹 Накласти бинт', '🩹 Use a bandage'),
  ('🏘 Back to {0}{1}', '🏘 Назад: {0}{1}', '🏘 Back to {0}{1}'),
  ('You are hurt ({0}% HP). Rest here, about {1}: wounds close by themselves.', 'Ви поранені ({0}% здоров''я). Перепочиньте тут, приблизно {1}: рани гояться самі.', 'You are hurt ({0}% HP). Rest here, about {1}: wounds close by themselves.'),
  ('Go anyway{0}', 'Усе одно йти{0}', 'Go anyway{0}'),
  ('minute|minutes', 'хвилину|хвилини|хвилин|хвилини', 'minute|minutes'),
  ('Done. You hand this one in from where you stand: a letter goes to the steward.', 'Виконано. Це завдання можна здати просто звідси: до намісника піде лист.', 'Done. You hand this one in from where you stand: a letter goes to the steward.'),
  ('You hand this one in from where you stand: a letter goes to the steward.', 'Це завдання можна здати просто звідси: до намісника піде лист.', 'You hand this one in from where you stand: a letter goes to the steward.'),
  ('When it is done, you hand it in right here, wherever you stand.', 'Коли його виконано, ви здаєте його просто тут, хоч би де стояли.', 'When it is done, you hand it in right here, wherever you stand.'),
  ('Spend your points: {0} are left.', 'Витратьте свої очки, лишилося: {0}.', 'Spend your points: {0} are left.'),
  ('Put on what lies in your bag.', 'Вдягніть те, що лежить у сумці.', 'Put on what lies in your bag.'),
  ('Use {0}: in a fight your skills have buttons of their own.', 'Користуйтеся вмінням «{0}»: у бою вміння мають власні кнопки.', 'Use {0}: in a fight your skills have buttons of their own.'),
  ('Buy bandages: they heal you in the middle of a fight.', 'Купіть бинти: вони лікують просто посеред бою.', 'Buy bandages: they heal you in the middle of a fight.'),
  ('🩹 To the apothecary', '🩹 До аптекаря', '🩹 To the apothecary'),
  ('Call for help in the fight when it goes badly.', 'Кличте в бою на допомогу, коли справи кепські.', 'Call for help in the fight when it goes badly.'),
  ('{0} beat you last time. Before you try again:', 'Минулого разу вас здолав ворог: {0}. Перш ніж пробувати знову:', '{0} beat you last time. Before you try again:')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.40.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (38)
with t(k, uk, src) as (values
  ('"You have outgrown the fields by the wall. Salthithe is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.', '«Поля під мурами вам уже замалі. Край «{{Salthithe}}» наш на мапі, а вночі нічий. Беріть їжу, беріть бинти, вирушайте в довгу дорогу й покажіть їм, чия це земля». Перемагайте в боях будь-де в тому краю. Дорога довга: читайте або розмовляйте дорогою. Коли завдання виконано, здайте його з журналу завдань, хоч би де ви стояли.', '"You have outgrown the fields by the wall. Salthithe is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.'),
  ('"You have outgrown the fields by the wall. Greyfell is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.', '«Поля під мурами вам уже замалі. Край «{{Greyfell}}» наш на мапі, а вночі нічий. Беріть їжу, беріть бинти, вирушайте в довгу дорогу й покажіть їм, чия це земля». Перемагайте в боях будь-де в тому краю. Дорога довга: читайте або розмовляйте дорогою. Коли завдання виконано, здайте його з журналу завдань, хоч би де ви стояли.', '"You have outgrown the fields by the wall. Greyfell is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.'),
  ('"You have outgrown the fields by the wall. Brightdune is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.', '«Поля під мурами вам уже замалі. Край «{{Brightdune}}» наш на мапі, а вночі нічий. Беріть їжу, беріть бинти, вирушайте в довгу дорогу й покажіть їм, чия це земля». Перемагайте в боях будь-де в тому краю. Дорога довга: читайте або розмовляйте дорогою. Коли завдання виконано, здайте його з журналу завдань, хоч би де ви стояли.', '"You have outgrown the fields by the wall. Brightdune is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.'),
  ('"You have outgrown the fields by the wall. Rowanring is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.', '«Поля під мурами вам уже замалі. Край «{{Rowanring}}» наш на мапі, а вночі нічий. Беріть їжу, беріть бинти, вирушайте в довгу дорогу й покажіть їм, чия це земля». Перемагайте в боях будь-де в тому краю. Дорога довга: читайте або розмовляйте дорогою. Коли завдання виконано, здайте його з журналу завдань, хоч би де ви стояли.', '"You have outgrown the fields by the wall. Rowanring is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.'),
  ('"You have outgrown the fields by the wall. Greyton is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.', '«Поля під мурами вам уже замалі. Край «{{Greyton}}» наш на мапі, а вночі нічий. Беріть їжу, беріть бинти, вирушайте в довгу дорогу й покажіть їм, чия це земля». Перемагайте в боях будь-де в тому краю. Дорога довга: читайте або розмовляйте дорогою. Коли завдання виконано, здайте його з журналу завдань, хоч би де ви стояли.', '"You have outgrown the fields by the wall. Greyton is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.'),
  ('"You have outgrown the fields by the wall. Rustpit is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.', '«Поля під мурами вам уже замалі. Край «{{Rustpit}}» наш на мапі, а вночі нічий. Беріть їжу, беріть бинти, вирушайте в довгу дорогу й покажіть їм, чия це земля». Перемагайте в боях будь-де в тому краю. Дорога довга: читайте або розмовляйте дорогою. Коли завдання виконано, здайте його з журналу завдань, хоч би де ви стояли.', '"You have outgrown the fields by the wall. Rustpit is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.'),
  ('"Two things every soldier of the Free City of Ashcross needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.', '«Кожному, хто служить під стягом «{{Free City of Ashcross}}», потрібні дві речі: воєнна дошка й поштова скринька». Відкрийте воєнну дошку (сторінка героя, рядок вашої сторони), щоб побачити всі фронти, і надішліть листа чи посилку з будь-якої пошти, щоб друзі знали, куди вас занесло.', '"Two things every soldier of the Free City of Ashcross needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.'),
  ('"Two things every soldier of the Sunreach Dominion needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.', '«Кожному, хто служить під стягом «{{Sunreach Dominion}}», потрібні дві речі: воєнна дошка й поштова скринька». Відкрийте воєнну дошку (сторінка героя, рядок вашої сторони), щоб побачити всі фронти, і надішліть листа чи посилку з будь-якої пошти, щоб друзі знали, куди вас занесло.', '"Two things every soldier of the Sunreach Dominion needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.'),
  ('"Two things every soldier of the Sylvarran Covenant needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.', '«Кожному, хто служить під стягом «{{Sylvarran Covenant}}», потрібні дві речі: воєнна дошка й поштова скринька». Відкрийте воєнну дошку (сторінка героя, рядок вашої сторони), щоб побачити всі фронти, і надішліть листа чи посилку з будь-якої пошти, щоб друзі знали, куди вас занесло.', '"Two things every soldier of the Sylvarran Covenant needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.'),
  ('"The Watch needs more than another sword arm." In the Class Masters district, every trainer takes one kind of hero, and any of them will take you today. If you have not joined one yet, take a trainer''s initiation and become one of them.', '«Варті потрібна не лише ще одна рука з мечем». У кварталі Майстрів класів кожен тренер бере свій тип героя, і будь-хто з них візьме вас уже сьогодні. Якщо ви ще не приєдналися до жодного, пройдіть посвячення в тренера й станьте одним із них.', '"The Watch needs more than another sword arm." In the Class Masters district, every trainer takes one kind of hero, and any of them will take you today. If you have not joined one yet, take a trainer''s initiation and become one of them.'),
  ('Bounty: The Paupers'' Field', 'Винагорода: {{The Paupers'' Field}}', 'Bounty: The Paupers'' Field'),
  ('The Paupers'' Field can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.', '«{{The Paupers'' Field}}»: це місце видно з міського муру, і видно, хто там живе. Варта біля брами платить за п''ятнадцятьох, байдуже яких.', 'The Paupers'' Field can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.'),
  ('Bounty: Gallows Robber', 'Винагорода: {{Gallows Robber}}', 'Bounty: Gallows Robber'),
  ('At the gate they grumble about one kind more than any other: Gallows Robber. The guard pays for fifteen.', 'Біля брами на одного ворога нарікають більше, ніж на решту: {{Gallows Robber}}. Варта платить за п''ятнадцятьох.', 'At the gate they grumble about one kind more than any other: Gallows Robber. The guard pays for fifteen.'),
  ('Bounty: The Herdsmen''s Wells', 'Винагорода: {{The Herdsmen''s Wells}}', 'Bounty: The Herdsmen''s Wells'),
  ('The Herdsmen''s Wells can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.', '«{{The Herdsmen''s Wells}}»: це місце видно з міського муру, і видно, хто там живе. Варта біля брами платить за п''ятнадцятьох, байдуже яких.', 'The Herdsmen''s Wells can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.'),
  ('Bounty: Water Thief', 'Винагорода: {{Water Thief}}', 'Bounty: Water Thief'),
  ('At the gate they grumble about one kind more than any other: Water Thief. The guard pays for fifteen.', 'Біля брами на одного ворога нарікають більше, ніж на решту: {{Water Thief}}. Варта платить за п''ятнадцятьох.', 'At the gate they grumble about one kind more than any other: Water Thief. The guard pays for fifteen.'),
  ('Bounty: The King''s Orchard', 'Винагорода: {{The King''s Orchard}}', 'Bounty: The King''s Orchard'),
  ('The King''s Orchard can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.', '«{{The King''s Orchard}}»: це місце видно з міського муру, і видно, хто там живе. Варта біля брами платить за п''ятнадцятьох, байдуже яких.', 'The King''s Orchard can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.'),
  ('Bounty: Orchard Brigand', 'Винагорода: {{Orchard Brigand}}', 'Bounty: Orchard Brigand'),
  ('At the gate they grumble about one kind more than any other: Orchard Brigand. The guard pays for fifteen.', 'Біля брами на одного ворога нарікають більше, ніж на решту: {{Orchard Brigand}}. Варта платить за п''ятнадцятьох.', 'At the gate they grumble about one kind more than any other: Orchard Brigand. The guard pays for fifteen.'),
  ('Bounty: The Slag Terraces', 'Винагорода: {{The Slag Terraces}}', 'Bounty: The Slag Terraces'),
  ('The Slag Terraces can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.', '«{{The Slag Terraces}}»: це місце видно з міського муру, і видно, хто там живе. Варта біля брами платить за п''ятнадцятьох, байдуже яких.', 'The Slag Terraces can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.'),
  ('Bounty: Scrap Robber', 'Винагорода: {{Scrap Robber}}', 'Bounty: Scrap Robber'),
  ('At the gate they grumble about one kind more than any other: Scrap Robber. The guard pays for fifteen.', 'Біля брами на одного ворога нарікають більше, ніж на решту: {{Scrap Robber}}. Варта платить за п''ятнадцятьох.', 'At the gate they grumble about one kind more than any other: Scrap Robber. The guard pays for fifteen.'),
  ('Bounty: The Root Gardens', 'Винагорода: {{The Root Gardens}}', 'Bounty: The Root Gardens'),
  ('The Root Gardens can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.', '«{{The Root Gardens}}»: це місце видно з міського муру, і видно, хто там живе. Варта біля брами платить за п''ятнадцятьох, байдуже яких.', 'The Root Gardens can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.'),
  ('Bounty: Moss Stag', 'Винагорода: {{Moss Stag}}', 'Bounty: Moss Stag'),
  ('At the gate they grumble about one kind more than any other: Moss Stag. The guard pays for fifteen.', 'Біля брами на одного ворога нарікають більше, ніж на решту: {{Moss Stag}}. Варта платить за п''ятнадцятьох.', 'At the gate they grumble about one kind more than any other: Moss Stag. The guard pays for fifteen.'),
  ('Bounty: The Old Slipways', 'Винагорода: {{The Old Slipways}}', 'Bounty: The Old Slipways'),
  ('The Old Slipways can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.', '«{{The Old Slipways}}»: це місце видно з міського муру, і видно, хто там живе. Варта біля брами платить за п''ятнадцятьох, байдуже яких.', 'The Old Slipways can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.'),
  ('Bounty: Drowned Shipwright', 'Винагорода: {{Drowned Shipwright}}', 'Bounty: Drowned Shipwright'),
  ('At the gate they grumble about one kind more than any other: Drowned Shipwright. The guard pays for fifteen.', 'Біля брами на одного ворога нарікають більше, ніж на решту: {{Drowned Shipwright}}. Варта платить за п''ятнадцятьох.', 'At the gate they grumble about one kind more than any other: Drowned Shipwright. The guard pays for fifteen.'),
  ('Bounty: The Winter Folds', 'Винагорода: {{The Winter Folds}}', 'Bounty: The Winter Folds'),
  ('The Winter Folds can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.', '«{{The Winter Folds}}»: це місце видно з міського муру, і видно, хто там живе. Варта біля брами платить за п''ятнадцятьох, байдуже яких.', 'The Winter Folds can be seen from the city wall, and so can what lives there. The gate guard pays for fifteen of them, whichever you like.'),
  ('Bounty: Snow Lynx', 'Винагорода: {{Snow Lynx}}', 'Bounty: Snow Lynx'),
  ('At the gate they grumble about one kind more than any other: Snow Lynx. The guard pays for fifteen.', 'Біля брами на одного ворога нарікають більше, ніж на решту: {{Snow Lynx}}. Варта платить за п''ятнадцятьох.', 'At the gate they grumble about one kind more than any other: Snow Lynx. The guard pays for fifteen.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.40.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
