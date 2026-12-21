-- v0.33.0: sieges with 30 minutes' notice, stage 3 of the war and diplomacy design (Arsen, 2026-12-21). Re-runnable.
--
-- Arsen: "a region can only be besieged 30 minutes before the actual battle starts".
-- * Declaring a siege opens a 30 minute encirclement at once (combat_tune siege_notice_min), replacing the 12 hour
--   warning and the 2 hour assault. Attackers strike the walls and defenders repair them, as before. The walls start
--   at a quarter of their old strength (siege_wall_x), since there is a quarter of the time.
-- * At minute 30 the battle for a guild's land begins whatever the walls look like. What is left of the walls is the
--   defenders' bonus for the whole battle: +25% armour at full walls (siege_wall_armor), +2.5% per 10%. Walls broken to
--   nothing give the attackers Breach: +10% attack for 10 turns (siege_breach_atk). Breaking the walls early no longer
--   starts the battle early: it still begins at minute 30.
-- * Lands held by no guild (world rulers, crowns, no one) still need the walls broken inside the 30 minutes.
-- * Allies (guilds in the same alliance) standing in the land fight on their side in the battle.
-- * Quiet hours: no battle may start between 00:00 and 08:00 Kyiv time (Arsen 17:26 UTC: "lets change to 24-8"), so
--   the last siege of the evening is declared at 23:30. A battle already running at midnight is fought to the end.
-- * Limits: a land that held is safe for 12 hours, a land that changed hands for 24 (as before); at most 2 sieges a day
--   against the same guild.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('siege_notice_min', 30, 'sieges: minutes between declaring a siege and the battle for the land'),
  ('siege_wall_x', 0.25, 'sieges: wall strength against the old 2 hour assault'),
  ('siege_wall_armor', 0.25, 'sieges: defenders'' armour bonus in the battle at full walls'),
  ('siege_breach_atk', 0.10, 'sieges: attackers'' attack bonus for 10 turns when the walls are down'),
  ('siege_held_hours', 12, 'sieges: hours a land that held cannot be besieged'),
  ('siege_defender_day', 2, 'sieges: most sieges a day against one guild'),
  ('quiet_from', 0, 'sieges: quiet hours start (Kyiv hour): no battle for a land may start'),
  ('quiet_to', 8, 'sieges: quiet hours end (Kyiv hour)')
on conflict (key) do nothing;

-- The old clock: no warning, the encirclement is the window.
create or replace function public.siege_warning() returns interval
language sql stable as $$ select interval '0 seconds' $$;
create or replace function public.siege_window() returns interval
language plpgsql stable security definer set search_path = public as $$
begin
  return make_interval(mins => coalesce(public.ct('siege_notice_min'), 30)::int);
end $$;

-- When a land can next be besieged: 24 hours after it changed hands, 12 after it held.
create or replace function public.siege_land_free_at(p_region text) returns timestamptz
language plpgsql stable security definer set search_path = public as $$
begin
  return (select max(coalesce(resolved_at, ends_at)
                     + case when status = 'failed' then make_interval(hours => public.ct('siege_held_hours')::int)
                            else public.siege_truce() end)
            from public.sieges where region = p_region and status in ('won', 'failed'));
end $$;

-- True when a battle starting at that moment falls in the quiet hours (Kyiv time).
create or replace function public.siege_quiet(p_at timestamptz) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare h int := extract(hour from p_at at time zone 'Europe/Kiev')::int;
  a int := public.ct('quiet_from')::int; b int := public.ct('quiet_to')::int;
begin
  if a = b then return false; end if;
  return case when a < b then h >= a and h < b else h >= a or h < b end;
end $$;

-- Heroes of a guild and of its alliance who can be called to the battle for this land.
create or replace function public.siege_side_heroes(p_region text, p_guild uuid) returns uuid[]
language plpgsql stable security definer set search_path = public as $$
declare aid bigint := public.guild_alliance(p_guild); out uuid[] := public.siege_callable(p_region, p_guild); g uuid;
begin
  if aid is null then return out; end if;
  for g in select guild_id from public.alliance_members where alliance_id = aid and guild_id <> p_guild order by joined_at loop
    out := out || public.siege_callable(p_region, g);
  end loop;
  return out;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Declaring
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$  select max(coalesce(resolved_at, ends_at)) into last_end from public.sieges where region = r.id and status <> 'cancelled';$a$,
  $b$  last_end := public.siege_land_free_at(r.id) - public.siege_truce();   /* v0238: 12 h after a land held */
  if public.siege_quiet(now() + public.siege_window()) then
    raise exception 'No battle for a land may start between %:00 and %:00 Kyiv time', lpad(public.ct('quiet_from')::int::text, 2, '0'), lpad(public.ct('quiet_to')::int::text, 2, '0')
      using detail = public.err_ev('e_siege_quiet', jsonb_build_array(lpad(public.ct('quiet_from')::int::text, 2, '0'), lpad(public.ct('quiet_to')::int::text, 2, '0')));
  end if;
  if r.owner_kind = 'guild' and (select count(*) from public.sieges where defender_kind = 'guild' and defender_ref = r.owner_ref
                                    and status <> 'cancelled' and declared_at > now() - interval '24 hours') >= public.ct('siege_defender_day') then
    raise exception '% has already faced % sieges today', r.owner_name, public.ct('siege_defender_day')::int
      using detail = public.err_ev('e_siege_defender_day', jsonb_build_array(r.owner_name, public.ct('siege_defender_day')::int));
  end if;$b$);

select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$  hp := public.siege_garrison(r.id, r.owner_kind = 'guild');$a$,
  $b$  hp := greatest(1, round(public.siege_garrison(r.id, r.owner_kind = 'guild') * public.ct('siege_wall_x')))::bigint;   /* v0238 */$b$);

select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$format('%s declared a siege on %s. The assault opens in 12 hours and lasts 2.', c.name, r.name)$a$,
  $b$format('%s declared a siege on %s. The battle for the land begins in %s minutes: strike the walls until then.', c.name, r.name, public.ct('siege_notice_min')::int)$b$);

select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$format('%s [%s] has declared a siege on %s, held by %s. The assault opens in 12 hours.',$a$,
  $b$format('%s [%s] has declared a siege on %s, held by %s. The battle begins in 30 minutes.',$b$);

select pg_temp.patch('public.siege_declare(text)'::regprocedure,
  $a$format('%s [%s] has declared a siege on our land %s! Be there when the assault opens.', g.name, g.tag, r.name)$a$,
  $b$format('%s [%s] has declared a siege on our land %s! The battle begins in %s minutes: be there and repair the walls.', g.name, g.tag, r.name, public.ct('siege_notice_min')::int)$b$);

-- What the siege page shows as each land's truce.
select pg_temp.patch('public.siege_state()'::regprocedure,
  $a$                 select region, max(coalesce(resolved_at, ends_at)) + public.siege_truce() as until
                   from public.sieges where status <> 'cancelled' group by region
                 having max(coalesce(resolved_at, ends_at)) + public.siege_truce() > now()) x),$a$,
  $b$                 select region, public.siege_land_free_at(region) as until
                   from public.sieges where status in ('won', 'failed') group by region
                 having public.siege_land_free_at(region) > now()) x),
    'notice_min', public.ct('siege_notice_min')::int, 'quiet_from', public.ct('quiet_from')::int, 'quiet_to', public.ct('quiet_to')::int,
    'quiet_now', public.siege_quiet(now() + public.siege_window()),$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Minute 30
-- ---------------------------------------------------------------------------------------------------------------
-- Walls broken early: the battle still waits for minute 30.
select pg_temp.patch('public.siege_breach(bigint,text)'::regprocedure,
  $a$battle_at = now() + public.siege_muster()$a$,
  $b$battle_at = greatest(s.ends_at, now())$b$);
select pg_temp.patch('public.siege_breach(bigint,text)'::regprocedure,
  $a$  f := public.siege_field(s);$a$,
  $b$  f := public.siege_field(s);
  mins := greatest(0, ceil(extract(epoch from s.ends_at - now()) / 60))::int;   /* v0238 */$b$);

-- The encirclement ends: a guild's land goes to battle, walls or no walls; other lands held.
select pg_temp.patch('public.siege_tick()'::regprocedure,
  $a$    perform public.siege_lost(s.id, 'The garrison held.');$a$,
  $b$    if s.defender_kind = 'guild' and exists (select 1 from public.guilds where id::text = s.defender_ref) then   /* v0238 */
      update public.sieges set breached_at = now(), battle_at = now() where id = s.id;
      perform public.siege_battle(s.id);
      continue;
    end if;
    perform public.siege_lost(s.id, 'The garrison held.');$b$);

-- The battle: allies fight, the walls left are the defenders' armour, broken walls give Breach.
select pg_temp.patch('public.siege_battle(bigint)'::regprocedure,
  $a$  p public.pvp_fights; sold_n int := 0; fx jsonb; rid bigint;$a$,
  $b$  p public.pvp_fights; sold_n int := 0; fx jsonb; rid bigint; wl numeric; bi int;   /* v0238 */$b$);
select pg_temp.patch('public.siege_battle(bigint)'::regprocedure,
  $a$  a := public.siege_callable(s.region, s.attacker);$a$,
  $b$  a := public.siege_side_heroes(s.region, s.attacker);   /* v0238 allies */$b$);
select pg_temp.patch('public.siege_battle(bigint)'::regprocedure,
  $a$    b := public.siege_callable(s.region, s.defender_ref::uuid);$a$,
  $b$    b := public.siege_side_heroes(s.region, s.defender_ref::uuid);$b$);
select pg_temp.patch('public.siege_battle(bigint)'::regprocedure,
  $a$  -- The quicker move first, every round.$a$,
  $b$  -- v0238: what is left of the walls hardens the defenders.
  wl := case when s.garrison_max > 0 then greatest(0, least(1, s.garrison_hp::numeric / s.garrison_max)) else 0 end;
  if wl > 0 then
    select jsonb_agg(case when x ->> 'side' = 'b'
                          then x || jsonb_build_object('def', round(coalesce((x ->> 'def')::numeric, 0) * (1 + public.ct('siege_wall_armor') * wl), 2))
                          else x end order by o)
      into f from jsonb_array_elements(f) with ordinality e(x, o);
  end if;
  -- The quicker move first, every round.$b$);
select pg_temp.patch('public.siege_battle(bigint)'::regprocedure,
  $a$  p := public.pvp_say(p, 'info', format('%s moves first.', f -> (ord ->> 0)::int ->> 'name'));$a$,
  $b$  if wl <= 0 then   /* v0238 Breach */
    for bi in 0 .. jsonb_array_length(p.state -> 'f') - 1 loop
      if p.state -> 'f' -> bi ->> 'side' = 'a' then p := public.pvp_buff(p, bi, 'atk', public.ct('siege_breach_atk'), 10, 'Breach'); end if;
    end loop;
    p := public.pvp_say(p, 'info', 'The walls are down: the attackers pour through the breach.');
  else
    p := public.pvp_say(p, 'info', format('What is left of the walls shields the defenders: +%s%% armour.', round(public.ct('siege_wall_armor') * wl * 100)));
  end if;
  p := public.pvp_say(p, 'info', format('%s moves first.', f -> (ord ->> 0)::int ->> 'name'));$b$);

revoke all on function public.siege_land_free_at(text), public.siege_quiet(timestamptz), public.siege_side_heroes(text, uuid)
  from public, anon, authenticated;
-- ---- Ukrainian (written by scripts/l10n0238/gen.mjs) ----
-- Interface, patch notes and journal lines (34)
with t(k, uk, src) as (values
  ('Buildings make gold and goods for up to 3 days without a visit. Sieges run on their own clock: 30 minutes from the declaration to the battle for the land.', 'Будівлі дають золото й товари до 3 днів без відвідин. Облоги йдуть за власним годинником: 30 хвилин від оголошення до битви за землю.', 'Buildings make gold and goods for up to 3 days without a visit. Sieges run on their own clock: 30 minutes from the declaration to the battle for the land.'),
  ('A siege gives <strong>30 minutes'' notice</strong>: the <strong>encirclement</strong> starts the moment it is declared. Members of the besieging guild who are in the land press <strong>Assault the walls</strong> once a minute: the hit uses your attack and Intellect, and the walls hit back. Members of a guild that holds the land press <strong>Repair the walls</strong> instead.', 'Облога попереджає за <strong>30 хвилин</strong>: <strong>оточення</strong> починається, щойно її оголошено. Члени гільдії-облягача на цій землі раз на хвилину тиснуть <strong>Штурмувати стіни</strong>: удар залежить від вашої атаки й Інтелекту, а стіни б’ють у відповідь. Члени гільдії, що тримає землю, натомість тиснуть <strong>Лагодити стіни</strong>.', 'A siege gives <strong>30 minutes'' notice</strong>: the <strong>encirclement</strong> starts the moment it is declared. Members of the besieging guild who are in the land press <strong>Assault the walls</strong> once a minute: the hit uses your attack and Intellect, and the walls hit back. Members of a guild that holds the land press <strong>Repair the walls</strong> instead.'),
  ('<strong>A ruler''s land</strong> (or one held by no guild) must have its walls broken inside the 30 minutes: then the land and all its places go to the besieging guild at once; otherwise the siege fails.', '<strong>Землю володаря</strong> (або землю без гільдії) треба пробити протягом 30 хвилин: тоді земля з усіма її місцями одразу переходить до гільдії-облягача; інакше облога зазнає невдачі.', '<strong>A ruler''s land</strong> (or one held by no guild) must have its walls broken inside the 30 minutes: then the land and all its places go to the besieging guild at once; otherwise the siege fails.'),
  ('<strong>A guild''s land</strong> goes to the battle for the land at minute 30, walls or no walls. What is left of the walls shields the defenders for the whole battle: +25% armour at full walls, +2.5% for every 10%. Walls broken to nothing give the attackers <strong>Breach</strong>: +10% attack for their first 10 turns. Breaking the walls early does not bring the battle forward.', '<strong>Земля гільдії</strong> на 30-й хвилині переходить до битви за землю, зі стінами чи без. Те, що лишилося від стін, захищає оборонців усю битву: +25% броні за цілих стін, +2,5% за кожні 10%. Стіни, зруйновані дощенту, дають нападникам <strong>Пролом</strong>: +10% атаки на перші 10 ходів. Якщо пробити стіни раніше, битва не почнеться швидше.', '<strong>A guild''s land</strong> goes to the battle for the land at minute 30, walls or no walls. What is left of the walls shields the defenders for the whole battle: +25% armour at full walls, +2.5% for every 10%. Walls broken to nothing give the attackers <strong>Breach</strong>: +10% attack for their first 10 turns. Breaking the walls early does not bring the battle forward.'),
  ('<strong>Quiet hours:</strong> no battle for a land may start between <strong>00:00 and 08:00 Kyiv time</strong>, so the last siege of the evening is declared at 23:30. A battle already running at midnight is fought to the end.', '<strong>Тихі години:</strong> жодна битва за землю не може початися між <strong>00:00 і 08:00 за київським часом</strong>, тож останню вечірню облогу оголошують о 23:30. Битва, що вже йде опівночі, триває до кінця.', '<strong>Quiet hours:</strong> no battle for a land may start between <strong>00:00 and 08:00 Kyiv time</strong>, so the last siege of the evening is declared at 23:30. A battle already running at midnight is fought to the end.'),
  ('<strong>Limits:</strong> a guild runs one siege at a time. A land that changed hands is safe for 24 hours, a land that held for 12. A guild can face at most 2 sieges a day.', '<strong>Обмеження:</strong> гільдія веде одну облогу за раз. Земля, що змінила власника, у безпеці 24 години, земля, що встояла, — 12. Гільдію можуть облягати щонайбільше 2 рази на добу.', '<strong>Limits:</strong> a guild runs one siege at a time. A land that changed hands is safe for 24 hours, a land that held for 12. A guild can face at most 2 sieges a day.'),
  ('land is decided in a field battle at minute 30 of the siege, if any member of the holding guild (or of its alliance) stands in the land, or any of its buildings has soldiers. Otherwise it falls to the besiegers.', 'земля вирішується в польовій битві на 30-й хвилині облоги, якщо на землі є хтось із гільдії-власника (або її союзу) чи в будь-якій її будівлі є солдати. Інакше вона дістається облягачам.', 'land is decided in a field battle at minute 30 of the siege, if any member of the holding guild (or of its alliance) stands in the land, or any of its buildings has soldiers. Otherwise it falls to the besiegers.'),
  ('<strong>Muster.</strong> The 30 minutes of the encirclement are the muster: both guilds are told in guild chat at once. The land''s panel shows the countdown and who stands on the field. No new soldiers can be hired once the walls are down.', '<strong>Збір.</strong> 30 хвилин оточення — це і є збір: обидві гільдії одразу дізнаються в чаті гільдії. Панель землі показує відлік і тих, хто стоїть на полі. Коли стіни впали, нових солдатів найняти не можна.', '<strong>Muster.</strong> The 30 minutes of the encirclement are the muster: both guilds are told in guild chat at once. The land''s panel shows the countdown and who stands on the field. No new soldiers can be hired once the walls are down.'),
  ('<strong>Who fights.</strong> Besiegers: every member of the besieging guild and of its alliance standing anywhere in the land with at least 1 HP. Defenders: every member of the holding guild and of its alliance standing in the land, plus the <strong>regional garrison</strong>: the soldiers of every building in the whole land, each building as one <strong>company</strong>. Heroes on Auto-Battle, Group Auto-Battle or gathering there are called to the field (those runs stop). Heroes on the road, at a workbench or in another fight are left out.', '<strong>Хто б’ється.</strong> Облягачі: кожен член гільдії-облягача та її союзу, що стоїть будь-де на цій землі й має хоча б 1 ОЗ. Оборонці: кожен член гільдії-власника та її союзу на цій землі, а також <strong>регіональний гарнізон</strong>: солдати кожної будівлі на всій землі, кожна будівля як одна <strong>рота</strong>. Героїв в автобою, груповому автобою чи на збиранні там кличуть на поле (ці заняття зупиняються). Герої в дорозі, за верстатом чи в іншому бою не беруть участі.', '<strong>Who fights.</strong> Besiegers: every member of the besieging guild and of its alliance standing anywhere in the land with at least 1 HP. Defenders: every member of the holding guild and of its alliance standing in the land, plus the <strong>regional garrison</strong>: the soldiers of every building in the whole land, each building as one <strong>company</strong>. Heroes on Auto-Battle, Group Auto-Battle or gathering there are called to the field (those runs stop). Heroes on the road, at a workbench or in another fight are left out.'),
  ('<strong>A live battle, played by hand.</strong> When the 30 minutes end, the battle opens on every fighter''s screen as a live turn-based fight, like the ring (see Party & PvP): the quicker move first each round, and on your turn you <strong>pick your target</strong> (tap an enemy card), then attack, use your skills and belt items, defend or wait. Each hero''s turn follows the <strong>turn clock</strong> below. Everyone stands in reach, so there is no distance to close. Anyone standing in the land can watch from the siege panel.', '<strong>Жива битва вручну.</strong> Коли 30 хвилин минають, битва відкривається на екрані кожного бійця як жива покрокова сутичка, як на арені (див. «Загін і PvP»): щораунду першими ходять швидші, а у свій хід ви <strong>обираєте ціль</strong> (торкніться картки ворога), тоді атакуєте, використовуєте вміння й речі з пояса, захищаєтеся чи чекаєте. Хід кожного героя йде за <strong>годинником ходів</strong> нижче. Усі в межах досяжності, тож зближуватися не треба. Будь-хто на цій землі може дивитися з панелі облоги.', '<strong>A live battle, played by hand.</strong> When the 30 minutes end, the battle opens on every fighter''s screen as a live turn-based fight, like the ring (see Party & PvP): the quicker move first each round, and on your turn you <strong>pick your target</strong> (tap an enemy card), then attack, use your skills and belt items, defend or wait. Each hero''s turn follows the <strong>turn clock</strong> below. Everyone stands in reach, so there is no distance to close. Anyone standing in the land can watch from the siege panel.'),
  ('Members strike the walls until the battle for the land begins.', 'Члени гільдії б’ють по стінах, доки не почнеться битва за землю.', 'Members strike the walls until the battle for the land begins.'),
  ('Members repair the walls until the battle for the land begins: what is left of them shields you.', 'Члени гільдії лагодять стіни, доки не почнеться битва за землю: те, що від них лишиться, захищатиме вас.', 'Members repair the walls until the battle for the land begins: what is left of them shields you.'),
  ('The assault opens {0}.', 'Штурм почнеться {0}.', 'The assault opens {0}.'),
  ('The battle for the land begins when the time runs out, walls or no walls: what is left of them gives the defenders up to +25% armour, and walls broken to nothing give the attackers Breach.', 'Битва за землю почнеться, коли сплине час, зі стінами чи без: те, що від них лишиться, дає оборонцям до +25% броні, а стіни, зруйновані дощенту, дають нападникам Пролом.', 'The battle for the land begins when the time runs out, walls or no walls: what is left of them gives the defenders up to +25% armour, and walls broken to nothing give the attackers Breach.'),
  ('Break the walls before the time runs out, or the siege fails.', 'Пробийте стіни, поки не сплив час, інакше облога зазнає невдачі.', 'Break the walls before the time runs out, or the siege fails.'),
  ('When the time runs out, a live battle starts in {0}, played by hand turn by turn: the besiegers and their allies there against the defenders and their allies there and every soldier stationed in the land''s buildings. What is left of the walls shields the defenders. The winner holds the land.', 'Коли сплине час, у {0} почнеться жива покрокова битва вручну: облягачі та їхні союзники там проти оборонців, їхніх союзників там і всіх солдатів у будівлях землі. Те, що лишилося від стін, захищає оборонців. Переможець тримає землю.', 'When the time runs out, a live battle starts in {0}, played by hand turn by turn: the besiegers and their allies there against the defenders and their allies there and every soldier stationed in the land''s buildings. What is left of the walls shields the defenders. The winner holds the land.'),
  ('Your guild holds {0}. A guild at war with you can besiege it if its war claims it. You get 30 minutes'' warning, and no battle starts between 00:00 and 08:00 Kyiv time.', 'Ваша гільдія тримає {0}. Гільдія, що воює з вами, може взяти її в облогу, якщо її війна має на неї претензію. Ви отримаєте попередження за 30 хвилин, і жодна битва не почнеться між 00:00 і 08:00 за київським часом.', 'Your guild holds {0}. A guild at war with you can besiege it if its war claims it. You get 30 minutes'' warning, and no battle starts between 00:00 and 08:00 Kyiv time.'),
  ('A guild''s land can be besieged only in a war that claims it. 30 minutes after the siege is declared, the battle for the land begins against its defenders{0}; strike the walls until then.', 'Землю гільдії можна облягати лише у війні з претензією на неї. Через 30 хвилин після оголошення облоги почнеться битва за землю проти її оборонців{0}; доти бийте по стінах.', 'A guild''s land can be besieged only in a war that claims it. 30 minutes after the siege is declared, the battle for the land begins against its defenders{0}; strike the walls until then.'),
  ('A guild can besiege this land: declare, then break its walls within 30 minutes.', 'Гільдія може взяти цю землю в облогу: оголосіть облогу й пробийте стіни за 30 хвилин.', 'A guild can besiege this land: declare, then break its walls within 30 minutes.'),
  ('Quiet hours: no battle for a land may start between {0}:00 and {1}:00 Kyiv time', 'Тихі години: жодна битва за землю не може початися між {0}:00 і {1}:00 за київським часом', 'Quiet hours: no battle for a land may start between {0}:00 and {1}:00 Kyiv time'),
  ('Declare a siege on {0} for {1} gold? {2} will be warned. The battle for the land begins in {3} minutes: until then strike the walls, because what is left of them shields the defenders. {4}', 'Оголосити облогу {0} за {1} золота? {2} отримають попередження. Битва за землю почнеться через {3} хв: доти бийте по стінах, бо те, що від них лишиться, захищатиме оборонців. {4}', 'Declare a siege on {0} for {1} gold? {2} will be warned. The battle for the land begins in {3} minutes: until then strike the walls, because what is left of them shields the defenders. {4}'),
  ('Sieges with 30 minutes'' notice', 'Облоги з попередженням за 30 хвилин', 'Sieges with 30 minutes'' notice'),
  ('Sieges with 30 minutes'' notice, the third part of the new war system. Declaring a siege starts a 30 minute encirclement at once, in place of the 12 hours of warning and the 2 hour assault. Attackers strike the walls and defenders repair them as before; the walls start at a quarter of their old strength to fit the shorter time.', 'Облоги з попередженням за 30 хвилин — третя частина нової системи війни. Оголошення облоги одразу починає 30-хвилинне оточення замість 12 годин попередження та 2-годинного штурму. Нападники б’ють по стінах, а оборонці лагодять їх, як і раніше; стіни мають чверть колишньої міцності, щоб відповідати коротшому часу.', 'Sieges with 30 minutes'' notice, the third part of the new war system. Declaring a siege starts a 30 minute encirclement at once, in place of the 12 hours of warning and the 2 hour assault. Attackers strike the walls and defenders repair them as before; the walls start at a quarter of their old strength to fit the shorter time.'),
  ('A guild''s land goes to the battle for the land at minute 30, walls or no walls. What is left of the walls shields the defenders for the whole battle: +25% armour at full walls, +2.5% for every 10%. Walls broken to nothing give the attackers Breach: +10% attack for their first 10 turns. Breaking the walls early no longer brings the battle forward.', 'Земля гільдії на 30-й хвилині переходить до битви за землю, зі стінами чи без. Те, що лишилося від стін, захищає оборонців усю битву: +25% броні за цілих стін, +2,5% за кожні 10%. Стіни, зруйновані дощенту, дають нападникам Пролом: +10% атаки на перші 10 ходів. Раннє руйнування стін більше не пришвидшує битву.', 'A guild''s land goes to the battle for the land at minute 30, walls or no walls. What is left of the walls shields the defenders for the whole battle: +25% armour at full walls, +2.5% for every 10%. Walls broken to nothing give the attackers Breach: +10% attack for their first 10 turns. Breaking the walls early no longer brings the battle forward.'),
  ('A ruler''s land, or one held by no guild, must still have its walls broken inside the 30 minutes, or the siege fails.', 'Землю володаря або землю без гільдії, як і раніше, треба пробити протягом 30 хвилин, інакше облога зазнає невдачі.', 'A ruler''s land, or one held by no guild, must still have its walls broken inside the 30 minutes, or the siege fails.'),
  ('Allies fight: heroes of guilds in the same alliance as the besiegers or the defenders who stand in the land join the battle on their side.', 'Союзники б’ються: герої гільдій з того самого союзу, що й облягачі чи оборонці, які стоять на цій землі, вступають у битву на їхньому боці.', 'Allies fight: heroes of guilds in the same alliance as the besiegers or the defenders who stand in the land join the battle on their side.'),
  ('Quiet hours: no battle for a land may start between 00:00 and 08:00 Kyiv time, so the last siege of the evening is declared at 23:30. A battle already running at midnight is fought to the end.', 'Тихі години: жодна битва за землю не може початися між 00:00 і 08:00 за київським часом, тож останню вечірню облогу оголошують о 23:30. Битва, що вже йде опівночі, триває до кінця.', 'Quiet hours: no battle for a land may start between 00:00 and 08:00 Kyiv time, so the last siege of the evening is declared at 23:30. A battle already running at midnight is fought to the end.'),
  ('Limits: a land that held is safe for 12 hours (a land that changed hands for 24, as before), and a guild can face at most 2 sieges a day.', 'Обмеження: земля, що встояла, у безпеці 12 годин (земля, що змінила власника, — 24, як і раніше), а гільдію можуть облягати щонайбільше 2 рази на добу.', 'Limits: a land that held is safe for 12 hours (a land that changed hands for 24, as before), and a guild can face at most 2 sieges a day.'),
  ('Siege declared on {0}. The battle begins in 30 minutes.', 'Облогу {0} оголошено. Битва почнеться через 30 хвилин.', 'Siege declared on {0}. The battle begins in 30 minutes.'),
  ('{0} [{1}] has declared a siege on {2}, held by {3}. The battle begins in 30 minutes.', '{0} [{1}] оголосила облогу {2}, якою володіє {3}. Битва почнеться через 30 хвилин.', '{0} [{1}] has declared a siege on {2}, held by {3}. The battle begins in 30 minutes.'),
  ('{0} [{1}] has declared a siege on our land {2}! The battle begins in {3} minutes: be there and repair the walls.', '{0} [{1}] оголосила облогу нашої землі {2}! Битва почнеться через {3} хв: будьте там і лагодьте стіни.', '{0} [{1}] has declared a siege on our land {2}! The battle begins in {3} minutes: be there and repair the walls.'),
  ('{0} declared a siege on {1}. The battle for the land begins in {2} minutes: strike the walls until then.', '{0} оголосив облогу {1}. Битва за землю почнеться через {2} хв: доти бийте по стінах.', '{0} declared a siege on {1}. The battle for the land begins in {2} minutes: strike the walls until then.'),
  ('The walls are down: the attackers pour through the breach.', 'Стіни впали: нападники ринули крізь пролом.', 'The walls are down: the attackers pour through the breach.'),
  ('What is left of the walls shields the defenders: +{0}% armour.', 'Рештки стін захищають оборонців: +{0}% броні.', 'What is left of the walls shields the defenders: +{0}% armour.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.33.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (2)
with t(k, uk, src) as (values
  ('e_siege_defender_day', '{0} уже пережила {1} облоги сьогодні', '{0} has already faced {1} sieges today'),
  ('e_siege_quiet', 'Жодна битва за землю не може початися між {0}:00 і {1}:00 за київським часом', 'No battle for a land may start between {0}:00 and {1}:00 Kyiv time')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.33.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
