-- v0.25.6 "Battle for the land" fixes (Arsen, 2026-12-15, after the local siege simulation).
-- Re-runnable. Needs 0187 (Siege engines).
--
-- * Fighters the server plays (garrison companies, ballistae, beasts and heroes on instinct) no longer all pile
--   onto the weakest besieger. Each one picks a foe that few of its side are already fighting, keeps it until it
--   falls, and goes for what it is built for: ballistae aim at enemy engines and companies, soldiers and beasts
--   at the heroes in front of them, heroes on instinct at wounded foes.
-- * Heroes strike soldiers, ballistae and beasts at 75% instead of the 45% meant for hero-against-hero fights
--   (combat_tune lb_vs_troops). Companies and engines hit as hard as before.
-- * Ballistae still standing when the battle ends go back to their guild's armoury; the battle report says so.
-- * siege_state shows the siege effects: burning walls (fire pot), the Bastion Crystal holding, a trebuchet used.
-- Numbers are guesses to tune.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('lb_vs_troops', 0.75, 'Battle for the land: share of their damage heroes deal to soldiers, ballistae and beasts (heroes against heroes use the PvP scale)')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Heroes against troops
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.pvp_troop(f jsonb) returns boolean
language sql immutable as $$ select (f ->> 'company') is not null $$;

-- The damage scale for a blow from a to t: the PvP scale, but heroes strike troops harder.
create or replace function public.pvp_scale_vs(a jsonb, t jsonb) returns numeric
language sql stable set search_path = public as $$
  select case when t is not null and public.pvp_troop(t) and not public.pvp_troop(a)
              then greatest(public.pvp_dmg_scale(public.pvp_fn(a, 'level')), public.ct('lb_vs_troops'))
              else public.pvp_dmg_scale(public.pvp_fn(a, 'level')) end
$$;

select pg_temp.patch('public.pvp_hit_v0170(public.pvp_fights,int,int,numeric,boolean,text,text,boolean)',
  'public.pvp_dmg_scale(public.pvp_fn(a, ''level''))', 'public.pvp_scale_vs(a, t)');
select pg_temp.patch('public.pvp_use_skill_v0170(public.pvp_fights,int,int,public.skills)',
  'public.pvp_dmg_scale(public.pvp_fn(a, ''level''))', 'public.pvp_scale_vs(a, t)');

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Server-played fighters spread over the foes
-- ---------------------------------------------------------------------------------------------------------------
-- The foe fighter i goes for: the one it already fights while that one stands, otherwise the best fit that few
-- of its side are fighting already.
create or replace function public.siege_ai_pick(p public.pvp_fights, i int) returns int
language plpgsql volatile set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; side text := f ->> 'side'; kind text; cur int := (f ->> 'tg')::int; ti int;
begin
  if cur is not null and p.state -> 'f' -> cur ->> 'out' is null and p.state -> 'f' -> cur ->> 'side' <> side then
    return cur;
  end if;
  kind := case when f ->> 'engine' = 'ballista' then 'ballista' when public.pvp_troop(f) then 'troop' else 'hero' end;
  select (e.ord - 1)::int into ti
    from jsonb_array_elements(p.state -> 'f') with ordinality e(x, ord)
   where e.x ->> 'side' <> side and e.x ->> 'out' is null
   order by
     -- how many of my side already fight it
     (select count(*) from jsonb_array_elements(p.state -> 'f') o
       where o ->> 'side' = side and o ->> 'out' is null and (o ->> 'tg')::int = (e.ord - 1)::int)
     -- what I am built for
     + case kind
         when 'ballista' then case when e.x ->> 'engine' is not null then 0 when public.pvp_troop(e.x) then 0.4 else 0.8 end
         when 'troop' then case when public.pvp_troop(e.x) then 0.6 else 0 end
         else public.pvp_fn(e.x, 'hp') / greatest(1, public.pvp_fn(e.x, 'max')) + case when public.pvp_troop(e.x) then 0.3 else 0 end
       end
     + random() * 0.5
   limit 1;
  return ti;
end $$;

create or replace function public.siege_ai_turn(p public.pvp_fights, i int) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; side text := f ->> 'side'; alive int; foes int; comps int; men int;
  ti int; sid text; sk record;
begin
  if coalesce((f ->> 'company')::bigint, 0) > 0 then
    -- As many soldiers strike as can reach: frontage per standing foe, shared by the companies.
    alive := ceil(public.pvp_fn(f, 'hp') / greatest(1, public.pvp_fn(f, 'shp')))::int;
    select count(*) filter (where x ->> 'side' <> side), count(*) filter (where x ->> 'side' = side and (x ->> 'company') is not null)
      into foes, comps
      from jsonb_array_elements(p.state -> 'f') x where x ->> 'out' is null;
    men := greatest(1, least(alive, ceil(public.siege_frontage() * foes::numeric / greatest(1, comps))::int));
    p := public.pvp_put(p, i, jsonb_build_object('atk', round(public.pvp_fn(f, 'sa') * men, 2)));
  end if;
  for n in 1 .. 4 loop
    f := p.state -> 'f' -> i;
    exit when p.status <> 'active' or public.pvp_fn(f, 'swings') <= 0 or f ->> 'out' is not null;
    ti := public.siege_ai_pick(p, i);   /* v0256: spread out, stick to a foe */
    exit when ti is null;
    p := public.pvp_put(p, i, jsonb_build_object('tg', ti));
    sid := null;
    if (f ->> 'company') is null then
      -- A hero on instinct: heals when low, otherwise the hardest-hitting skill that is ready.
      select s.id, s.mult into sk from public.pvp_skills((f ->> 'id')::uuid) s
       where coalesce((f -> 'cds' ->> s.id)::int, 0) = 0 and s.mana <= public.pvp_fn(f, 'mana')
         and public.cm_refuse(f -> 'cm', s, (p.state ->> 'round')::int, public.pvp_fn(f, 'hp'), public.pvp_fn(f, 'max')) is null /* v0171 */
         and ((s.heal_pct > 0 and public.pvp_fn(f, 'hp') < public.pvp_fn(f, 'max') * 0.4) or s.mult > 0 or public.cm_ai_pri(f, s) > 0)
       order by (s.heal_pct > 0 and public.pvp_fn(f, 'hp') < public.pvp_fn(f, 'max') * 0.4) desc, public.cm_ai_pri(f, s) desc, s.mult * s.hits desc limit 1; /* v0172 */
      sid := sk.id;
    end if;
    begin
      p := public.pvp_do(p, i, case when sid is not null then 'skill:' || sid else 'attack' end, ti);
    exception when others then
      p := public.pvp_do(p, i, 'attack', ti);
    end;
    if sid is not null then
      p := public.pvp_put(p, i, jsonb_build_object('swings', 0));
    end if;
  end loop;
  return p;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Surviving ballistae go home
-- ---------------------------------------------------------------------------------------------------------------
-- Gives every ballista still standing back to its guild's armoury. Returns one log line per guild.
create or replace function public.siege_engines_home(p public.pvp_fights, s public.sieges) returns jsonb
language plpgsql security definer set search_path = public as $$
declare sd text; g uuid; n int; gtag text; out_l jsonb := '[]'::jsonb;
begin
  foreach sd in array array['a', 'b'] loop
    g := case sd when 'a' then s.attacker else case when s.defender_kind = 'guild' then s.defender_ref::uuid end end;
    continue when g is null or not exists (select 1 from public.guilds where id = g);
    select count(*) into n from jsonb_array_elements(p.state -> 'f') x
     where x ->> 'side' = sd and x ->> 'engine' = 'ballista' and x ->> 'out' is null;
    continue when n = 0;
    insert into public.guild_engines (guild_id, kind, n) values (g, 'ballista', n)
    on conflict (guild_id, kind) do update set n = public.guild_engines.n + excluded.n;
    select coalesce(gl.tag, '') into gtag from public.guilds gl where gl.id = g;
    out_l := out_l || jsonb_build_array(case when n = 1 then format('A ballista of [%s] goes back to the guild armoury.', gtag)
                                             else format('%s ballistae of [%s] go back to the guild armoury.', n, gtag) end);
  end loop;
  return out_l;
end $$;
revoke execute on function public.siege_engines_home(public.pvp_fights, public.sieges) from public, anon, authenticated;
revoke execute on function public.siege_ai_pick(public.pvp_fights, int) from public, anon, authenticated;

select pg_temp.patch('public.siege_field_end(public.pvp_fights,text)',
  '  how := case win',
  '  for fx in select * from jsonb_array_elements(public.siege_engines_home(p, s)) loop   /* v0256 surviving ballistae */
    p := public.pvp_say(p, ''info'', fx #>> ''{}'');
  end loop;
  how := case win');
select pg_temp.patch('public.siege_field_end(public.pvp_fights,text)',
  '''out'', fx ->> ''out'', ''ai''',
  '''out'', fx ->> ''out'', ''engine'', fx ->> ''engine'', ''ai''');

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The siege effects in the siege panel
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.siege_state()',
  '''breached_at'', s.breached_at, ''battle_at''',
  '''breached_at'', s.breached_at, ''sfx'', s.sfx, ''battle_at''');

-- ---- Ukrainian (written by scripts/l10n0188/gen.mjs) ----
-- Interface, patch notes and journal lines (23)
with t(k, uk, src) as (values
  ('Battle for the land fixes', 'Виправлення битви за землю', 'Battle for the land fixes'),
  ('The battle for the land: soldiers, ballistae, beasts and heroes on instinct no longer all pile onto the weakest besieger. Each picks a foe that few of its side are fighting yet and keeps at it until it falls. Ballistae aim at enemy engines and companies, soldiers and beasts at the heroes in front of them.', 'Битва за землю: солдати, балісти, звірі й герої на інстинкті більше не накидаються всі разом на найслабшого облоговця. Кожен обирає ворога, з яким б’ється мало хто з його боку, і не відступає, доки той не впаде. Балісти цілять у ворожі машини й роти, солдати та звірі — у героїв перед собою.', 'The battle for the land: soldiers, ballistae, beasts and heroes on instinct no longer all pile onto the weakest besieger. Each picks a foe that few of its side are fighting yet and keeps at it until it falls. Ballistae aim at enemy engines and companies, soldiers and beasts at the heroes in front of them.'),
  ('Heroes now strike soldiers, ballistae and beasts at 75% instead of the 45% meant for fights between heroes. Garrisons and siege engines hit as hard as before.', 'Герої тепер б’ють солдатів, балісти й звірів на 75% замість 45%, призначених для боїв між героями. Гарнізони й облогові машини б’ють так само сильно, як і раніше.', 'Heroes now strike soldiers, ballistae and beasts at 75% instead of the 45% meant for fights between heroes. Garrisons and siege engines hit as hard as before.'),
  ('Ballistae still standing when the battle for the land ends go back to their guild''s armoury. The battle report shows which came back and which were destroyed.', 'Балісти, що вціліли до кінця битви за землю, повертаються до арсеналу своєї гільдії. Звіт про битву показує, які повернулися, а які знищено.', 'Ballistae still standing when the battle for the land ends go back to their guild''s armoury. The battle report shows which came back and which were destroyed.'),
  ('The siege panel now shows when the walls are burning after a fire pot, when the Bastion Crystal holds the garrison and when a trebuchet has already struck.', 'Панель облоги тепер показує, коли мури горять після вогняного горщика, коли Кристал бастіону тримає гарнізон і коли требушет уже вдарив.', 'The siege panel now shows when the walls are burning after a fire pot, when the Bastion Crystal holds the garrison and when a trebuchet has already struck.'),
  ('A fire pot set the walls burning: the defenders'' repairs are halved while they burn.', 'Вогняний горщик підпалив мури: поки вони горять, ремонти захисників удвічі слабші.', 'A fire pot set the walls burning: the defenders'' repairs are halved while they burn.'),
  ('🔥 The walls are burning: repairs halved for {0}', '🔥 Мури горять: ремонти вдвічі слабші ще {0}', '🔥 The walls are burning: repairs halved for {0}'),
  ('The defenders'' Bastion Crystal: the garrison cannot drop below a tenth while it holds. Once per siege.', 'Кристал бастіону захисників: поки він тримає, гарнізон не впаде нижче десятої частини. Раз за облогу.', 'The defenders'' Bastion Crystal: the garrison cannot drop below a tenth while it holds. Once per siege.'),
  ('💎 Bastion Crystal holds the garrison at a tenth for {0}', '💎 Кристал бастіону тримає гарнізон на десятій частині ще {0}', '💎 Bastion Crystal holds the garrison at a tenth for {0}'),
  ('The defenders'' Bastion Crystal has held once in this siege. It will not hold again.', 'Кристал бастіону захисників уже втримав мури в цій облозі. Удруге він не втримає.', 'The defenders'' Bastion Crystal has held once in this siege. It will not hold again.'),
  ('💎 Bastion Crystal spent', '💎 Кристал бастіону вичерпано', '💎 Bastion Crystal spent'),
  ('A trebuchet can strike only once per siege.', 'Требушет може вдарити лише раз за облогу.', 'A trebuchet can strike only once per siege.'),
  ('🪨 Trebuchet fired: no more trebuchet strikes in this siege', '🪨 Требушет уже вдарив: у цій облозі більше ударів требушетом не буде', '🪨 Trebuchet fired: no more trebuchet strikes in this siege'),
  ('Up to 3 join each battle for the land as companies. Those still standing come back to the armoury.', 'До 3 стають ротами в кожній битві за землю. Ті, що вціліли, повертаються до арсеналу.', 'Up to 3 join each battle for the land as companies. Those still standing come back to the armoury.'),
  ('back in the armoury', 'повернулася до арсеналу', 'back in the armoury'),
  ('destroyed', 'знищено', 'destroyed'),
  ('{0} ballistae of [{1}] go back to the guild armoury.', '{0} баліст [{1}] повертаються до арсеналу гільдії.', '{0} ballistae of [{1}] go back to the guild armoury.'),
  ('A ballista of [{0}] goes back to the guild armoury.', 'Баліста [{0}] повертається до арсеналу гільдії.', 'A ballista of [{0}] goes back to the guild armoury.'),
  ('<strong>Siege engines</strong> go to the guild armoury. Woodworking specialists build battering rams, ballistae and trebuchets at the Woodworking Master; Alchemy specialists brew fire pots at the Alchemy Master. In an assault any member can strike with a ram (adds 3% of the garrison) or throw a fire pot (a 50% stronger strike). A trebuchet strikes 8% off a garrison from a neighbouring land, once per siege. Up to 3 ballistae of each side join the battle for the land as companies; those still standing when it ends go back to the armoury. The siege panel shows when the walls are burning, when the Bastion Crystal holds and when a trebuchet has struck.', '<strong>Облогові машини</strong> йдуть до арсеналу гільдії. Фахівці деревообробки будують тарани, балісти й требушети в Майстра деревообробки; фахівці алхімії варять вогняні горщики в Майстра алхімії. Під час штурму будь-хто з гільдії може вдарити тараном (додає 3% гарнізону) або кинути вогняний горщик (удар на 50% сильніший). Требушет знімає 8% гарнізону з сусідньої землі, раз за облогу. До 3 баліст кожної сторони стають ротами в битві за землю; ті, що вціліли до її кінця, повертаються до арсеналу. Панель облоги показує, коли мури горять, коли тримає Кристал бастіону і коли вже вдарив требушет.', '<strong>Siege engines</strong> go to the guild armoury. Woodworking specialists build battering rams, ballistae and trebuchets at the Woodworking Master; Alchemy specialists brew fire pots at the Alchemy Master. In an assault any member can strike with a ram (adds 3% of the garrison) or throw a fire pot (a 50% stronger strike). A trebuchet strikes 8% off a garrison from a neighbouring land, once per siege. Up to 3 ballistae of each side join the battle for the land as companies; those still standing when it ends go back to the armoury. The siege panel shows when the walls are burning, when the Bastion Crystal holds and when a trebuchet has struck.'),
  ('<strong>Garrison companies</strong> act at once on their turn, played by the server. A company has the HP of all its soldiers; each soldier has 8% of the HP and 35% of the attack of the land''s guard (Castles raise the HP, Archer Towers the damage). It strikes with as many soldiers as can reach: 2 per standing enemy hero, shared among the companies. <strong>Ballistae</strong> and caught beasts fight the same way, as companies of one.', '<strong>Роти гарнізону</strong> діють одразу у свій хід, ними керує сервер. Рота має здоров’я всіх своїх солдатів; кожен солдат має 8% здоров’я і 35% атаки вартового землі (Замки додають здоров’я, Лучницькі вежі — шкоду). Рота б’є стількома солдатами, скільки дотягується: по 2 на кожного ворожого героя на ногах, поділені між ротами. <strong>Балісти</strong> й спіймані звірі б’ються так само, як роти з одного вояка.', '<strong>Garrison companies</strong> act at once on their turn, played by the server. A company has the HP of all its soldiers; each soldier has 8% of the HP and 35% of the attack of the land''s guard (Castles raise the HP, Archer Towers the damage). It strikes with as many soldiers as can reach: 2 per standing enemy hero, shared among the companies. <strong>Ballistae</strong> and caught beasts fight the same way, as companies of one.'),
  ('<strong>Who the server''s fighters strike.</strong> Companies, ballistae, beasts and heroes on instinct spread out: each picks a foe few of its side are fighting yet and keeps at it until it falls. Soldiers and beasts go for the heroes in front of them, ballistae for enemy engines and companies, heroes on instinct for wounded foes.', '<strong>Кого б’ють бійці сервера.</strong> Роти, балісти, звірі й герої на інстинкті розходяться: кожен обирає ворога, з яким б’ється ще мало хто з його боку, і не відступає, доки той не впаде. Солдати й звірі йдуть на героїв перед собою, балісти — на ворожі машини й роти, герої на інстинкті — на поранених ворогів.', '<strong>Who the server''s fighters strike.</strong> Companies, ballistae, beasts and heroes on instinct spread out: each picks a foe few of its side are fighting yet and keeps at it until it falls. Soldiers and beasts go for the heroes in front of them, ballistae for enemy engines and companies, heroes on instinct for wounded foes.'),
  ('<strong>On instinct.</strong> A hero who is away when the battle begins, or lets the clock run out three turns in a row, is played by the server: it heals when low and otherwise uses its hardest-hitting skill on its foe. Press <strong>Take command</strong> to play again, or <strong>Fight on instinct</strong> to hand your hero over. A single missed turn is played on instinct with plain attacks. <strong>Leave the field</strong> takes you out of the battle for good.', '<strong>На інстинкті.</strong> Героєм, якого немає на початку битви або який тричі поспіль пропустив хід, грає сервер: лікується, коли здоров’я мало, а інакше б’є свого ворога найсильнішим умінням. Натисни <strong>Взяти командування</strong>, щоб знову грати самому, або <strong>Битися на інстинкті</strong>, щоб передати героя серверу. Один пропущений хід грається на інстинкті звичайними атаками. <strong>Покинути поле</strong> назавжди виводить тебе з битви.', '<strong>On instinct.</strong> A hero who is away when the battle begins, or lets the clock run out three turns in a row, is played by the server: it heals when low and otherwise uses its hardest-hitting skill on its foe. Press <strong>Take command</strong> to play again, or <strong>Fight on instinct</strong> to hand your hero over. A single missed turn is played on instinct with plain attacks. <strong>Leave the field</strong> takes you out of the battle for good.'),
  ('<strong>Damage</strong> follows the ring''s rules: hits are scaled down with level (heals and shields by half), so a fight lasts many rounds. Heroes strike soldiers, ballistae and beasts harder than they strike each other (75% instead of 45% at higher levels).', '<strong>Шкода</strong> йде за правилами арени: удари зменшуються з рівнем (лікування й щити — наполовину), тож бій триває багато раундів. Солдатів, балісти й звірів герої б’ють сильніше, ніж одне одного (75% замість 45% на вищих рівнях).', '<strong>Damage</strong> follows the ring''s rules: hits are scaled down with level (heals and shields by half), so a fight lasts many rounds. Heroes strike soldiers, ballistae and beasts harder than they strike each other (75% instead of 45% at higher levels).')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.25.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
