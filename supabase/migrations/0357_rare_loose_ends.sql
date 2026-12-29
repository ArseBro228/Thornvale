-- Loose ends: the story in a kingdom of players, ships and groups that wait for their people, the week's ladder, gold that comes back to a debtor.
--
--   1. In a kingdom of players the steward has the story's first part (first_crown_1 to _15): the places, goals and pay of Ashcross, with words of its own.
--      It is for whoever has not finished a steward's fifteen.
--   2. A ship does not sail and is not towed while a guest aboard is in a fight.
--   3. A hero who is banned goes out of a Group Auto-Battle: it goes on for the others.
--   4. The first fight of a week that is written down for a hero opens that week for them, also when they have not come themselves.
--   5. Gold that comes back to a debtor says in the journal what the bank keeps of it.
--   6. Hiring soldiers answers with the price whenever the treasury does not cover it.
--   7. Asking a guild that is being disbanded at that moment says that the guild is gone.
--
-- It runs in one transaction and may be run again.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---- 1. The story in a kingdom of players
with t(n, title, intro) as (values
  (1, 'The steward''s war', 'The steward reads your papers and then looks at your banner. "A new crown. Very new. The ink is still wet on it." Your kingdom has no steward of its own yet, so this one writes down its war for now: borders, writs and sieges. Come back when you have heard it: this one is done as soon as you take it.'),
  (3, 'A threat at home', '"A crown is worth what it can keep safe. Start small." Something is killing people at The Paupers'' Field, outside the walls of Ashcross. Win 5 fights there. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.'),
  (4, 'Teeth for the road', '"Your crown cannot teach you yet. The dead can." Put five Fog Wraiths to rest at The Paupers'' Field. After that, look at the map: your own land may be far away, and the road there is easier with a few levels behind you.'),
  (2, 'Board and mailbox', '"Every subject of a young crown needs two things: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your guild knows where you are.'),
  (5, 'A path of your own', '"Old kingdoms have old names to hide behind. Yours has you." Choose a subclass: open the Skill tree and take one of the two paths of your class.'),
  (6, 'Somebody else''s toll', '"Somebody is collecting a toll under the streets of Ashcross, and your people pay it like everyone else. A crown that pays tolls is not much of a crown." The Toll Cellars start behind the old weigh-house, two minutes from the gate. Win 8 fights down there.'),
  (7, 'Receipts', '"Tolls with receipts and a stamp. Watch how it is done: your crown will want taxes one day." The Cellar Bravos carry the stamp books. Beat 6 of them in the Toll Cellars and find out whose name is on the stamp.'),
  (8, 'Nan Threepence', '"Her name is on the stamp. Nan Threepence: a penny to come in, a penny to look, a penny to leave." Beat Nan Threepence in the Toll Cellars, and take the news home: your crown looks after its own.'),
  (9, 'What she was paying for', '"Nan did not keep the money. Every coin went up to the Glass Gardens on the crater rim. A young crown had better know what its neighbours are buying." Win 8 fights in the Glass Gardens, four minutes from the gate.'),
  (10, 'The name they will remember', '"A new crown remembers only a few names, so it can afford to choose them well." Choose your specialization on the Skill tree: five are open to you.'),
  (11, 'The Head Gardener', '"He was planting for the Emperor when the Heartstone cracked. No one has told him that there are new crowns now." Beat the Head Gardener in the Glass Gardens.'),
  (12, 'The stair down', '"He was growing a stair down into the crater, and lamps are lit on it. What comes up will not ask whose subject you are." Win 10 fights on the Crater Stair, six minutes from the gate.'),
  (13, 'Those who came back up', '"The Empire sent four hundred miners down to the Heartstone. Now they are coming back up the stair, and not one of them has heard of your crown." Beat 6 Returned Miners on the Crater Stair.'),
  (14, 'Shards with a pulse', '"The shards on the stair beat like a heart, and lately they beat in step. Armies do that." Break 6 Heart Shards on the Crater Stair before they find the rhythm.'),
  (15, 'The last lamplighter', '"Somebody lights those lamps, one step lower every night. Put him out, and your crown has done what the old Empire could not." Beat the Last Lamplighter on the Crater Stair.')
)
insert into public.quests (id, npc, title, intro, min_level, max_level, requires, kind, target, need, target_level, reward_gold, reward_xp, reward_item, reward_consumable,
                           reward_qty, repeatable, sort, reward_class, reward_relic, land)
select 'first_crown_' || t.n, a.npc, t.title, t.intro, a.min_level, a.max_level, replace(a.requires, 'first_ashcross_', 'first_crown_'), a.kind, a.target, a.need, a.target_level,
       a.reward_gold, a.reward_xp, a.reward_item, a.reward_consumable, a.reward_qty, a.repeatable, a.sort, a.reward_class, a.reward_relic, a.land
  from t join public.quests a on a.id = 'first_ashcross_' || t.n
on conflict (id) do nothing;

select pg_temp.patch('public.accept_quest_core(text)'::regprocedure,
  $a$else c.side end) then   /* v0208 first days, v0350 */$a$,
  $b$else case when c.side like 'crown\_%' then 'crown' else c.side end end) then   /* v0208 first days, v0350, v0357 */$b$);
select pg_temp.patch('public.accept_quest_core(text)'::regprocedure,
  $a$  if c.level < q.min_level then$a$,
  $b$  if q.id like 'first\_crown\_%' and exists (select 1 from public.character_quests where character_id = c.id and times_done > 0 and quest_id like 'first\_%\_15') then   /* v0357 */
    raise exception 'Already done' using detail = public.err_ev('e_already_done', '[]'::jsonb);
  end if;
  if c.level < q.min_level then$b$);
select pg_temp.patch('public.get_city_state_core()'::regprocedure,
  $a$case when q.npc = 'surveyor' then tale else c.side end) and (q.max_level$a$,
  $b$case when q.npc = 'surveyor' then tale when c.side like 'crown\_%' then 'crown' else c.side end) and (q.id not like 'first\_crown\_%' or not fifteen) /* v0357 */ and (q.max_level$b$);
select pg_temp.patch('public.quest_afar(public.quests)'::regprocedure,
  $a$where s.id = split_part(q.id, '_', 2)), false);$a$,
  $b$where s.id = replace(split_part(q.id, '_', 2), 'crown', 'ashcross')), false);   /* v0357 */$b$);

-- ---- 2. Guests in a fight
select pg_temp.patch('public.ship_tow(bigint)'::regprocedure,
  $a$  for h in select unnest(ids) id loop perform public.gather_stop_for(h.id); end loop;$a$,
  $b$  for h in select unnest(ids) id loop perform public.gather_stop_for(h.id); end loop;
  if exists (select 1 from public.characters o where o.id = any (ids) and o.id <> c.id   /* v0357 */
               and (o.action in ('fight', 'pvp') or exists (select 1 from public.battles y where y.character_id = o.id and y.status = 'active'))) then
    raise exception 'Somebody aboard is in a fight' using detail = public.err_ev('e_sea_busy', '[]'::jsonb);
  end if;$b$);
select pg_temp.patch('public.ship_sail(bigint, integer[], text)'::regprocedure,
  $a$  update public.characters o set route = '{}', walk_route = '{}',$a$,
  $b$  if exists (select 1 from public.ship_aboard a join public.characters o on o.id = a.character_id where a.ship_id = s.id and o.id <> c.id   /* v0357 */
               and (o.action in ('fight', 'pvp') or exists (select 1 from public.battles y where y.character_id = o.id and y.status = 'active'))) then
    raise exception 'Somebody aboard is in a fight' using detail = public.err_ev('e_sea_busy', '[]'::jsonb);
  end if;
  update public.characters o set route = '{}', walk_route = '{}',$b$);

-- ---- 3. A banned hero leaves the run (party, run, heroes: locks in that order)
select pg_temp.patch('public.admin_mod_sanction(uuid, text, integer, text, boolean)'::regprocedure,
  $a$  insert into public.chat_sanctions (character_id, kind, reason, until, created_by)$a$,
  $b$  if p_kind = 'ban' and c.group_auto is not null then   /* v0357 */
    perform 1 from public.parties p where p.id = (select r.party_id from public.party_autos r where r.id = c.group_auto) for key share;
    perform public.party_auto_hand_on(c.id);
    perform public.party_auto_part(c.group_auto, c.id);
  end if;
  insert into public.chat_sanctions (character_id, kind, reason, until, created_by)$b$);

-- ---- 4. The week's ladder
-- `seen` is false for a line that only a fight opened: that hero is not counted among those who came that day.
alter table public.hero_days add column if not exists seen boolean not null default true;
select pg_temp.patch('public.hero_day_start(uuid, timestamp with time zone)'::regprocedure,
  $a$if p_at is null or p_at < public.ladder_week_at() then return; end if;$a$,
  $b$if p_at is null or p_at < public.ladder_week_at() then return; end if;
  if not exists (select 1 from public.hero_days x where x.character_id = p_hero and x.day >= public.ladder_week()) then   /* v0357 */
    insert into public.hero_days (day, character_id, level, xp, seen)
      select greatest(public.ladder_week(), (p_at at time zone 'utc')::date), c.id, c.level, c.xp + c.xp_over, false from public.characters c
       where c.id = p_hero and not exists (select 1 from public.lab_bots b where b.character_id = c.id) on conflict do nothing;
  end if;$b$);
select pg_temp.patch('public.hero_visit(uuid)'::regprocedure,
  $a$where b.character_id = c.id) on conflict do nothing;$a$,
  $b$where b.character_id = c.id) on conflict (day, character_id) do update set seen = true where not hero_days.seen;   /* v0357 */$b$);
select pg_temp.patch('public.world_day_note()'::regprocedure,
  $a$from public.hero_days h where h.day = d)$a$,
  $b$from public.hero_days h where h.day = d and h.seen)$b$);

-- ---- 5. Gold that comes back to a debtor
create or replace function public.bank_note(cid uuid, n bigint) returns void
 language plpgsql security definer set search_path to 'public'
as $function$
declare part bigint;
begin
  -- The same sum that bank_keep() takes; call it before the gold goes into the purse.
  select least(late, ceil(n * public.ct('bank_late_keep')))::bigint into part from public.bank_accounts where owner_id = cid and late is not null;
  if part > 0 then perform public.write_log(cid, 'debt', format('The bank keeps %s gold of it for your loan.', part)); end if;
end $function$;
revoke all on function public.bank_note(uuid, bigint) from public, anon, authenticated;
select pg_temp.patch('public.want_close(bigint, text)'::regprocedure,
  $a$    update public.characters set gold = gold + o.kept::int where id = o.buyer_id$a$,
  $b$    perform public.bank_note(o.buyer_id, o.kept) from public.characters where id = o.buyer_id and gold::bigint + o.kept <= 2000000000;   /* v0357 */
    update public.characters set gold = gold + o.kept::int where id = o.buyer_id$b$);
select pg_temp.patch('public.junk_bid(bigint, integer, integer)'::regprocedure,
  $a$    update public.characters set gold = least(2147483647, gold::bigint + s.bid)::int where id = s.bidder;$a$,
  $b$    perform public.bank_note(s.bidder, s.bid);   /* v0357 */
    update public.characters set gold = least(2147483647, gold::bigint + s.bid)::int where id = s.bidder;$b$);
select pg_temp.patch('public.junk_settle()'::regprocedure,
  $a$      update public.characters set gold = least(2147483647, gold::bigint + back)::int where id = s.bidder;$a$,
  $b$      perform public.bank_note(s.bidder, back);   /* v0357 */
      update public.characters set gold = least(2147483647, gold::bigint + back)::int where id = s.bidder;$b$);

-- ---- 6. Hiring soldiers
select pg_temp.patch('public.settlement_garrison(bigint, integer)'::regprocedure,
  $a$    if (select treasury from public.guilds where id = s.guild_id) < cost then$a$,
  $b$    update public.guilds set treasury = treasury - cost where id = s.guild_id and treasury >= cost;   /* v0357 */
    if not found then$b$);
do $$
declare src text := pg_get_functiondef('public.settlement_garrison(bigint, integer)'::regprocedure);
begin
  execute replace(src, E'\n    update public.guilds set treasury = treasury - cost where id = s.guild_id;', '');
end $$;

-- ---- 7. Asking while the guild goes
select pg_temp.patch('public.guild_request(uuid)'::regprocedure,
  $a$select * into g from public.guilds where id = p_guild;$a$,
  $b$select * into g from public.guilds where id = p_guild for key share;   /* v0357: a guild that is being disbanded is waited for */$b$);

-- ---- Ukrainian (written by npm run l10n -- 0357) ----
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
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

-- Interface, patch notes and journal lines (10)
with t(k, uk, src) as (values
  ('The bank keeps {0} gold of it for your loan.', 'Банк залишає з цього собі {0} золота на сплату твоєї позики.', 'The bank keeps {0} gold of it for your loan.'),
  ('Finishing Touches', 'Останні штрихи', 'Finishing Touches'),
  ('Deathless, Tidecaller and Unwritten heroes have portraits of their own, and their six paths have their own pictures behind the skill tree.', 'Безсмертні, Хвилекличі та Неписані герої мають власні портрети, а за деревом умінь у кожного з шести їхніх шляхів тепер своя картина.', 'Deathless, Tidecaller and Unwritten heroes have portraits of their own, and their six paths have their own pictures behind the skill tree.'),
  ('In a kingdom of players the steward now has the first part of the story too, for levels 1 to 15, with the same pay as in the other kingdoms.', 'У королівстві гравців управитель тепер дає й першу частину історії, для рівнів 1–15, з такою самою нагородою, як в інших королівствах.', 'In a kingdom of players the steward now has the first part of the story too, for levels 1 to 15, with the same pay as in the other kingdoms.'),
  ('The Settlements page loads faster, above all where buildings are many.', 'Сторінка «Поселення» завантажується швидше, особливо там, де будівель багато.', 'The Settlements page loads faster, above all where buildings are many.'),
  ('A ship no longer sails or is towed while a guest aboard is in a fight.', 'Корабель більше не відпливає і його не буксирують, поки гість на борту б''ється.', 'A ship no longer sails or is towed while a guest aboard is in a fight.'),
  ('A hero who is banned now leaves a Group Auto-Battle, and it goes on for the others.', 'Заблокований герой тепер виходить із групового автобою, а для решти бій триває.', 'A hero who is banned now leaves a Group Auto-Battle, and it goes on for the others.'),
  ('Fights your group wins before you first open the game in a week now count on the weekly ladder.', 'Бої, які твоя група виграла ще до того, як ти вперше за тиждень відкрив гру, тепер ідуть у тижневий рейтинг.', 'Fights your group wins before you first open the game in a week now count on the weekly ladder.'),
  ('When gold comes back to you while you owe the bank, the journal says how much of it the bank keeps.', 'Коли золото повертається тобі, а ти винен банку, журнал каже, скільки з нього банк забирає собі.', 'When gold comes back to you while you owe the bank, the journal says how much of it the bank keeps.'),
  ('If the treasury is too small to hire soldiers, the game now always says what they cost.', 'Якщо в скарбниці замало золота, щоб найняти воїнів, гра тепер завжди каже, скільки вони коштують.', 'If the treasury is too small to hire soldiers, the game now always says what they cost.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0357 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (16)
with t(k, uk, src) as (values
  ('Somebody else''s toll', 'Чуже мито', 'Somebody else''s toll'),
  ('The steward reads your papers and then looks at your banner. "A new crown. Very new. The ink is still wet on it." Your kingdom has no steward of its own yet, so this one writes down its war for now: borders, writs and sieges. Come back when you have heard it: this one is done as soon as you take it.', 'Управитель переглядає твої папери, а тоді дивиться на стяг. «Нова корона. Зовсім нова. Чорнило ще не висохло». Свого управителя в твого королівства ще немає, тож його війну поки що записує цей: кордони, грамоти й облоги. Повертайся, коли вислухаєш: це завдання зараховується, щойно ти його береш.', 'The steward reads your papers and then looks at your banner. "A new crown. Very new. The ink is still wet on it." Your kingdom has no steward of its own yet, so this one writes down its war for now: borders, writs and sieges. Come back when you have heard it: this one is done as soon as you take it.'),
  ('"A crown is worth what it can keep safe. Start small." Something is killing people at The Paupers'' Field, outside the walls of Ashcross. Win 5 fights there. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.', '«Корона варта стільки, скільки вона здатна вберегти. Почни з малого». Під мурами Попелохрестя, у місці «Поле вбогих», хтось убиває людей. Виграй там 5 боїв. Звірі ближче до муру тобі до снаги, а ті, що далі, чекають на героя 8 рівня чи вищого.', '"A crown is worth what it can keep safe. Start small." Something is killing people at The Paupers'' Field, outside the walls of Ashcross. Win 5 fights there. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.'),
  ('"Your crown cannot teach you yet. The dead can." Put five Fog Wraiths to rest at The Paupers'' Field. After that, look at the map: your own land may be far away, and the road there is easier with a few levels behind you.', '«Твоя корона ще не вміє навчати. А мертві вміють». Упокой п''ятьох туманних привидів, місце зветься «Поле вбогих». А тоді глянь на мапу: твоя земля може бути далеко, і дорога туди легша, коли за плечима кілька рівнів.', '"Your crown cannot teach you yet. The dead can." Put five Fog Wraiths to rest at The Paupers'' Field. After that, look at the map: your own land may be far away, and the road there is easier with a few levels behind you.'),
  ('"Every subject of a young crown needs two things: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your guild knows where you are.', '«Кожному підданому молодої корони потрібні дві речі: воєнна дошка й поштова скринька». Відкрий воєнну дошку (сторінка героя, рядок твоєї сторони), щоб побачити всі фронти, і надішли листа чи посилку з будь-якої пошти, щоб твоя гільдія знала, де ти.', '"Every subject of a young crown needs two things: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your guild knows where you are.'),
  ('"Old kingdoms have old names to hide behind. Yours has you." Choose a subclass: open the Skill tree and take one of the two paths of your class.', '«Старі королівства ховаються за старими іменами. У твого є тільки ти». Обери підклас: відкрий Дерево умінь і стань на один зі шляхів свого класу.', '"Old kingdoms have old names to hide behind. Yours has you." Choose a subclass: open the Skill tree and take one of the two paths of your class.'),
  ('"Somebody is collecting a toll under the streets of Ashcross, and your people pay it like everyone else. A crown that pays tolls is not much of a crown." The Toll Cellars start behind the old weigh-house, two minutes from the gate. Win 8 fights down there.', '«Хтось збирає мито під вулицями Попелохрестя, і твої люди платять його, як усі. Корона, що платить мито, то ще та корона». Місце зветься «Митні підвали», вхід за старою ваговою, дві хвилини від брами. Виграй там 8 боїв.', '"Somebody is collecting a toll under the streets of Ashcross, and your people pay it like everyone else. A crown that pays tolls is not much of a crown." The Toll Cellars start behind the old weigh-house, two minutes from the gate. Win 8 fights down there.'),
  ('"Tolls with receipts and a stamp. Watch how it is done: your crown will want taxes one day." The Cellar Bravos carry the stamp books. Beat 6 of them in the Toll Cellars and find out whose name is on the stamp.', '«Мито з розпискою та печаткою. Придивися, як це роблять: колись твоїй короні теж знадобляться податки». Книжки з печатками носить Підвальний зарізяка. Здолай 6 таких у місці «Митні підвали» і дізнайся, чиє імʼя на печатці.', '"Tolls with receipts and a stamp. Watch how it is done: your crown will want taxes one day." The Cellar Bravos carry the stamp books. Beat 6 of them in the Toll Cellars and find out whose name is on the stamp.'),
  ('"Her name is on the stamp. Nan Threepence: a penny to come in, a penny to look, a penny to leave." Beat Nan Threepence in the Toll Cellars, and take the news home: your crown looks after its own.', '«На печатці її імʼя. Нен Тригрошик: гріш за вхід, гріш за погляд, гріш за те, щоб піти». Ворог: Нен Тригрошик, місце «Митні підвали». А новину віднеси додому: твоя корона дбає про своїх.', '"Her name is on the stamp. Nan Threepence: a penny to come in, a penny to look, a penny to leave." Beat Nan Threepence in the Toll Cellars, and take the news home: your crown looks after its own.'),
  ('"Nan did not keep the money. Every coin went up to the Glass Gardens on the crater rim. A young crown had better know what its neighbours are buying." Win 8 fights in the Glass Gardens, four minutes from the gate.', '«Нен не лишала грошей собі. Кожна монета йшла нагору, до скляних садів на краю кратера. Молодій короні варто знати, що купують її сусіди». Місце «Скляні сади», чотири хвилини від брами. Виграй там 8 боїв.', '"Nan did not keep the money. Every coin went up to the Glass Gardens on the crater rim. A young crown had better know what its neighbours are buying." Win 8 fights in the Glass Gardens, four minutes from the gate.'),
  ('"A new crown remembers only a few names, so it can afford to choose them well." Choose your specialization on the Skill tree: five are open to you.', '«Нова корона памʼятає лише кілька імен, тож може вибирати їх прискіпливо». Обери спеціалізацію в Дереві умінь: тобі відкриті пʼять.', '"A new crown remembers only a few names, so it can afford to choose them well." Choose your specialization on the Skill tree: five are open to you.'),
  ('"He was planting for the Emperor when the Heartstone cracked. No one has told him that there are new crowns now." Beat the Head Gardener in the Glass Gardens.', '«Він саджав для імператора, коли тріснуло Серце-камінь. Ніхто не сказав йому, що тепер є нові корони». Ворог: Головний садівник, місце «Скляні сади».', '"He was planting for the Emperor when the Heartstone cracked. No one has told him that there are new crowns now." Beat the Head Gardener in the Glass Gardens.'),
  ('"He was growing a stair down into the crater, and lamps are lit on it. What comes up will not ask whose subject you are." Win 10 fights on the Crater Stair, six minutes from the gate.', '«Він вирощував сходи вниз, у кратер, і на них горять ліхтарі. Те, що підніметься, не спитає, чий ти підданий». Місце «Кратерні сходи», шість хвилин від брами. Виграй там 10 боїв.', '"He was growing a stair down into the crater, and lamps are lit on it. What comes up will not ask whose subject you are." Win 10 fights on the Crater Stair, six minutes from the gate.'),
  ('"The Empire sent four hundred miners down to the Heartstone. Now they are coming back up the stair, and not one of them has heard of your crown." Beat 6 Returned Miners on the Crater Stair.', '«Імперія послала до Серце-каменя чотириста рудокопів. Тепер вони вертаються сходами вгору, і про твою корону жоден з них не чув». Здолай 6 таких: Рудокоп, що повернувся, місце «Кратерні сходи».', '"The Empire sent four hundred miners down to the Heartstone. Now they are coming back up the stair, and not one of them has heard of your crown." Beat 6 Returned Miners on the Crater Stair.'),
  ('"The shards on the stair beat like a heart, and lately they beat in step. Armies do that." Break 6 Heart Shards on the Crater Stair before they find the rhythm.', '«Скалки на сходах бʼються, наче серце, а віднедавна всі в лад. Так роблять війська». Розбий 6 таких: Скалка Серця, місце «Кратерні сходи», поки вони не впіймали ритм.', '"The shards on the stair beat like a heart, and lately they beat in step. Armies do that." Break 6 Heart Shards on the Crater Stair before they find the rhythm.'),
  ('"Somebody lights those lamps, one step lower every night. Put him out, and your crown has done what the old Empire could not." Beat the Last Lamplighter on the Crater Stair.', '«Хтось світить ті ліхтарі, щоночі на сходинку нижче. Зупини його, і твоя корона зробить те, чого не змогла стара імперія». Ворог: Останній ліхтарник, місце «Кратерні сходи».', '"Somebody lights those lamps, one step lower every night. Put him out, and your crown has done what the old Empire could not." Beat the Last Lamplighter on the Crater Stair.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, '0357 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
