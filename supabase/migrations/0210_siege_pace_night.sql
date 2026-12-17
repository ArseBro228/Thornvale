-- v0.27.9: siege pace, necromancer battle health, the gloom over a siege. Re-runnable. Needs 0209.
--
-- Arsen (2026-12-17, after the 12-against-12 siege test):
-- 1) "Remove the +30 seconds per player for each turn. +3 seconds per player should be more than enough."
--    + "variant 1, but +20 sec as basic": a round of the battle for the land lasts 20 s + 3 s for each hero
--    playing their own turns (was 30 s each). Turns are taken one after another, so that round is shared out:
--    each hero's turn is 3 s + 20 s / (heroes playing). One hero: 23 s; 4: 8 s; 24: about 3.8 s.
--    Heroes played by the server (away) and garrison companies act at once and count for nothing.
--    Dials combat_tune siege_turn_base 20 / siege_turn_each 3. Duels and party fights keep turn_max (30 s).
--    A hero who lets the clock run out is played for that one turn by the server (skills and all) and keeps
--    command: no lock-out after three missed turns.
-- 2) "Slightly reduce the necromancers' [health]": in live fights the Bonelord's health goes from x2.6 to x2.0
--    and the Plaguebringer's from x1.9 to x1.6 (a level-58 bonelord had ~9.6k against a warden's 3.7k).
-- 3) "During sieges, reduce the damage caused by nighttime for players participating in the siege":
--    the gloom takes a quarter as much (dial gloom_siege 0.25) from a hero of either guild standing in a land
--    whose assault is open. HP is written down when an assault opens or ends, so the change counts from then.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;       -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('siege_turn_base', 20, 'battle for the land: seconds a round has before counting heroes'),
  ('siege_turn_each', 3,  'battle for the land: seconds added to a round for each hero playing their own turns'),
  ('gloom_siege', 0.25, 'the gloom takes this share from a hero of either guild in a land whose assault is open')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 1) Three seconds a turn, and a missed turn is played for you
-- ---------------------------------------------------------------------------------------------------------------
-- Heroes playing their own turns: standing, not played by the server, not a company or an engine.
create or replace function public.siege_turn_secs_of(p public.pvp_fights) returns integer language plpgsql stable as $$
declare n int;
begin
  select count(*) into n from jsonb_array_elements(p.state -> 'f') x
   where coalesce((x ->> 'company')::bigint, 0) = 0 and x ->> 'engine' is null and x ->> 'out' is null
     and not coalesce((x ->> 'ai')::boolean, false);
  return ceil(public.ct('siege_turn_each') + public.ct('siege_turn_base') / greatest(1, n))::int;
end $$;
revoke all on function public.siege_turn_secs_of(public.pvp_fights) from public, anon, authenticated;

select pg_temp.patch('public.pvp_begin(public.pvp_fights,timestamp with time zone)'::regprocedure,
  'public.siege_turn_secs()', 'public.siege_turn_secs_of(p)');
select pg_temp.patch('public.pvp_live_json(public.pvp_fights,uuid)'::regprocedure,
  'public.siege_turn_secs()', 'public.siege_turn_secs_of(p)');

select pg_temp.patch('public.pvp_timeout(public.pvp_fights)'::regprocedure,
  $a$  if afk >= 3 and p.siege_id is not null then   /* v0168 */
    p := public.pvp_put(p, i, jsonb_build_object('ai', true, 'away', true));
    p := public.pvp_say(p, 'info', format('%s has not answered for three turns and fights on instinct until they take command again.', f ->> 'name'));
    p := public.siege_ai_turn(p, i);$a$,
  $b$  if p.siege_id is not null then   /* v0279: a missed turn in the battle for the land is played for you, no lock-out */
    p := public.siege_ai_turn(p, i);$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 2) Necromancers' health in live fights
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.pvp_role_hp(p_role text) returns numeric language sql immutable as $$
  select case p_role when 'guardian' then 0.6 when 'stalker' then 2.0 when 'shepherd' then 1.6 when 'sage' then 1.5
                     when 'purifier' then 1.3 when 'bonelord' then 2.0 when 'plaguebringer' then 1.6   -- v0279: were 2.6 / 1.9
                     when 'skald' then 1.15 when 'trickster' then 1.5 when 'wildshaper' then 0.8 when 'grovewarden' then 0.9
                     when 'elementalist' then 0.8 else 1 end
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- 3) The gloom over a siege
-- ---------------------------------------------------------------------------------------------------------------
-- 1, or the gloom_siege share for a hero of the attacking or defending guild standing in a land whose assault is open.
create or replace function public.siege_shelter(c public.characters) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare g uuid;
begin
  if c.id is null then return 1; end if;
  g := public.guild_of(c.id);
  if g is null then return 1; end if;
  if exists (select 1 from public.sieges s join public.zones zz on zz.region = s.region
              where zz.id = case when c.action = 'travel' and c.action_zone is not null then c.action_zone else c.location end
                and s.status = 'pending' and s.starts_at <= now()
                and (s.attacker = g or (s.defender_kind = 'guild' and s.defender_ref = g::text))) then
    return public.ct('gloom_siege');
  end if;
  return 1;
end $$;
revoke all on function public.siege_shelter(public.characters) from public, anon, authenticated;

select pg_temp.patch('public.gloom_hp(public.characters,integer,integer,timestamp with time zone)'::regprocedure,
  $a$  night boolean; w numeric; regen numeric; tick numeric;$a$,
  $b$  night boolean; w numeric; regen numeric; tick numeric; shelter numeric := public.siege_shelter(c);  /* v0279 */$b$);
select pg_temp.patch('public.gloom_hp(public.characters,integer,integer,timestamp with time zone)'::regprocedure,
  $a$    if camp and not heals then regen := (public.gloom_parts(g, night, false, w)).regen; end if;$a$,
  $b$    if camp and not heals then regen := (public.gloom_parts(g, night, false, w)).regen; end if;
    tick := tick * shelter;  /* v0279: a siege in this land */$b$);

-- What the client shows ("The gloom: -N HP every 5 s").
select pg_temp.patch('public.clime_state(uuid)'::regprocedure,
  $a$    'tick', p.tick,$a$,
  $b$    'tick', p.tick * public.siege_shelter(c),  /* v0279 */$b$);

-- HP is written down for the heroes of both guilds in the land when an assault opens or ends,
-- so the lighter gloom counts only while the assault is open.
create or replace function public.sieges_gloom_stamp() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not public.clime_on() then return null; end if;
  update public.characters ch
     set hp = public.hp_at(ch.id, now()), hp_updated_at = now()
   where ch.location in (select zz.id from public.zones zz where zz.region = new.region)
     and public.guild_of(ch.id) in (new.attacker, case when new.defender_kind = 'guild' then new.defender_ref::uuid end)
     and ch.hp_updated_at < now();
  return null;
end $$;
drop trigger if exists sieges_gloom_stamp on public.sieges;
create trigger sieges_gloom_stamp after insert or update of status, starts_at on public.sieges
  for each row execute function public.sieges_gloom_stamp();

-- Siege battles still running keep their old per-turn clock until their next turn; nothing else to move.

-- ---- Ukrainian (written by scripts/l10n0210/gen.mjs) ----
-- Interface, patch notes and journal lines (13)
with t(k, uk, src) as (values
  ('Room on the field', 'Місце на полі бою', 'Room on the field'),
  ('Phones: at night outside a city, the gloom warning beside the Tend button no longer makes the page wider than the screen (the whole game slid sideways and the left edge was cut off).', 'Телефони: уночі за містом попередження про морок поруч із кнопкою «Підлікуватися» більше не робить сторінку ширшою за екран (уся гра зсувалася вбік, а лівий край обрізався).', 'Phones: at night outside a city, the gloom warning beside the Tend button no longer makes the page wider than the screen (the whole game slid sideways and the left edge was cut off).'),
  ('Phones: in a battle with many fighters, the second column of fighter cards stays on screen. Long names and the damage dealt wrap inside the card.', 'Телефони: у битві з багатьма бійцями друга колонка карток тепер лишається на екрані. Довгі імена й завдана шкода переносяться всередині картки.', 'Phones: in a battle with many fighters, the second column of fighter cards stays on screen. Long names and the damage dealt wrap inside the card.'),
  ('The battle screen no longer throws an error when two fighters, pets or effects share a name, such as two ballistae of one guild in the report of a battle for the land.', 'Екран битви більше не видає помилку, коли двоє бійців, улюбленців чи ефектів мають однакову назву, як-от дві балісти однієї гільдії у звіті про битву за землю.', 'The battle screen no longer throws an error when two fighters, pets or effects share a name, such as two ballistae of one guild in the report of a battle for the land.'),
  ('Quicker turns, gentler night', 'Швидші ходи, лагідніша ніч', 'Quicker turns, gentler night'),
  ('Battle for the land: a round lasts 20 seconds plus 3 for each hero playing their own turns, shared between them (was 30 seconds for every hero). With 24 heroes a turn is about 4 seconds; alone, 23.', 'Битва за землю: раунд триває 20 секунд плюс 3 за кожного героя, що ходить сам, і цей час ділиться між ними (було по 30 секунд на кожного героя). З 24 героями хід триває близько 4 секунд; наодинці — 23.', 'Battle for the land: a round lasts 20 seconds plus 3 for each hero playing their own turns, shared between them (was 30 seconds for every hero). With 24 heroes a turn is about 4 seconds; alone, 23.'),
  ('Battle for the land: if your clock runs out, the server plays that one turn for you, skills and all, and you keep command. The lock-out after three missed turns is gone.', 'Битва за землю: якщо ваш час вичерпався, сервер зіграє за вас лише цей хід, разом з уміннями, і ви лишаєтеся при командуванні. Блокування після трьох пропущених ходів прибрано.', 'Battle for the land: if your clock runs out, the server plays that one turn for you, skills and all, and you keep command. The lock-out after three missed turns is gone.'),
  ('Necromancers fight with less health in the ring and in the battle for the land: Bonelords ×2.0 (was ×2.6), Plaguebringers ×1.6 (was ×1.9).', 'Некроманти бʼються з меншим здоровʼям на арені й у битві за землю: шлях Bonelord ×2,0 (було ×2,6), шлях «Носій чуми» ×1,6 (було ×1,9).', 'Necromancers fight with less health in the ring and in the battle for the land: Bonelords ×2.0 (was ×2.6), Plaguebringers ×1.6 (was ×1.9).'),
  ('Sieges at night: while the assault on a land is open, the gloom takes only a quarter as much from the heroes of both guilds standing in it.', 'Облоги вночі: поки триває штурм землі, морок забирає лише чверть від звичного в героїв обох гільдій, що стоять у ній.', 'Sieges at night: while the assault on a land is open, the gloom takes only a quarter as much from the heroes of both guilds standing in it.'),
  ('<strong>The turn clock.</strong> A round lasts <strong>20 seconds plus 3 for each hero</strong> playing their own turns, shared out: each hero''s turn is 3 seconds + 20 seconds ÷ the heroes playing (one hero 23 s, four heroes 8 s, twenty-four heroes about 4 s). Companies, ballistae and heroes on instinct act at once and take no time.', '<strong>Годинник ходів.</strong> Раунд триває <strong>20 секунд плюс 3 за кожного героя</strong>, що ходить сам, і цей час ділиться: хід кожного героя — 3 секунди + 20 секунд ÷ кількість таких героїв (один герой — 23 с, четверо — 8 с, двадцять четверо — близько 4 с). Загони, балісти й герої на інстинкті діють одразу й часу не забирають.', '<strong>The turn clock.</strong> A round lasts <strong>20 seconds plus 3 for each hero</strong> playing their own turns, shared out: each hero''s turn is 3 seconds + 20 seconds ÷ the heroes playing (one hero 23 s, four heroes 8 s, twenty-four heroes about 4 s). Companies, ballistae and heroes on instinct act at once and take no time.'),
  ('<strong>On instinct.</strong> A hero who is away when the battle begins is played by the server: it heals when low and otherwise uses its hardest-hitting skill on its foe. Press <strong>Take command</strong> to play again, or <strong>Fight on instinct</strong> to hand your hero over. If your clock runs out, the server plays that one turn the same way and you keep command. <strong>Leave the field</strong> takes you out of the battle for good.', '<strong>На інстинкті.</strong> За героя, якого немає на початку битви, грає сервер: лікується, коли здоровʼя мало, а інакше бʼє ворога найсильнішим умінням. Натисніть <strong>Взяти командування</strong>, щоб грати знову, або <strong>Битися на інстинкті</strong>, щоб передати героя серверу. Якщо ваш час вичерпався, сервер так само зіграє лише цей хід, а командування лишається за вами. <strong>Покинути поле</strong> назавжди виводить вас із битви.', '<strong>On instinct.</strong> A hero who is away when the battle begins is played by the server: it heals when low and otherwise uses its hardest-hitting skill on its foe. Press <strong>Take command</strong> to play again, or <strong>Fight on instinct</strong> to hand your hero over. If your clock runs out, the server plays that one turn the same way and you keep command. <strong>Leave the field</strong> takes you out of the battle for good.'),
  ('<strong>A live battle, played by hand.</strong> When the muster ends, the battle opens on every fighter''s screen as a live turn-based fight, like the ring (see Party & PvP): the quicker move first each round, and on your turn you <strong>pick your target</strong> (tap an enemy card), then attack, use your skills and belt items, defend or wait. Each hero''s turn follows the <strong>turn clock</strong> below. Everyone stands in reach, so there is no distance to close. Anyone standing in the land can watch from the siege panel.', '<strong>Жива битва, яку грають власноруч.</strong> Коли збір закінчується, битва відкривається на екрані кожного бійця як живий покроковий бій, як на арені (див. «Група та PvP»): щораунду першим ходить швидший, а у свій хід ви <strong>обираєте ціль</strong> (торкніться картки ворога), а тоді атакуєте, використовуєте вміння й речі з пояса, захищаєтеся чи чекаєте. Хід кожного героя підкоряється <strong>годиннику ходів</strong> нижче. Усі стоять у межах досяжності, тож відстань долати не треба. Будь-хто в цій землі може стежити за битвою з панелі облоги.', '<strong>A live battle, played by hand.</strong> When the muster ends, the battle opens on every fighter''s screen as a live turn-based fight, like the ring (see Party & PvP): the quicker move first each round, and on your turn you <strong>pick your target</strong> (tap an enemy card), then attack, use your skills and belt items, defend or wait. Each hero''s turn follows the <strong>turn clock</strong> below. Everyone stands in reach, so there is no distance to close. Anyone standing in the land can watch from the siege panel.'),
  ('Each hero has {0} seconds this round (20 s + 3 s for each hero playing, shared out). A hero who lets the clock run out is played by the server for that turn and keeps command. Garrison companies act at once.', 'Кожен герой має {0} с у цьому раунді (20 с + 3 с за кожного героя, що грає, поділені між ними). За героя, чий час вичерпався, цей хід грає сервер, а командування лишається за ним. Загони гарнізону діють одразу.', 'Each hero has {0} seconds this round (20 s + 3 s for each hero playing, shared out). A hero who lets the clock run out is played by the server for that turn and keeps command. Garrison companies act at once.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.27.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
