-- v0.33.8: winning lost lands back in the same war, allies at the walls. Re-runnable.
--
-- * A claimed land the attackers took in an open war can be besieged back by the defending side (the guild or an ally
--   who joined the war), 12 hours after it changed hands. Won back, it returns to the guild it was taken from, whoever
--   led the siege. The attackers may claim it again after another 12 hours, and so on until the war ends.
-- * Allies who joined the war (and a crown's vassals at their capital) strike and repair the walls like the two guilds
--   themselves, with siege engines from their own armoury. They also get a note in guild chat when the siege begins.
-- * Fixed: a battle for a land could hang for good when soldiers left the garrison while it was fought.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('war_retake_hours', 12, 'v0.33.8: hours a claimed land that changed hands is safe from the other side of the same war')
on conflict (key) do nothing;

-- ---- Who may besiege what in a war ----

-- Side a may besiege a claimed land the defender holds, side d one that a guild of side a holds now.
create or replace function public.war_can_siege(p_guild uuid, p_region text) returns boolean
language plpgsql stable security definer set search_path = public as $$
begin
  return exists (select 1 from public.guild_wars w
                   join public.war_sides s on s.war_id = w.id and s.guild_id = p_guild and s.joined_at is not null
                   join public.regions r on r.id = p_region and r.owner_kind = 'guild'
                  where w.status = 'open' and w.ends_at > now() and p_region = any (w.claims)
                    and ((s.side = 'a' and r.owner_ref = w.defender::text)
                      or (s.side = 'd' and exists (select 1 from public.war_sides y where y.war_id = w.id and y.side = 'a'
                                                      and y.joined_at is not null and y.guild_id::text = r.owner_ref))));
end $$;

-- The guild a land goes back to when the defending side takes it from the attackers; null for any other siege.
create or replace function public.war_retake_for(p_region text, p_attacker uuid, p_holder text) returns uuid
language plpgsql stable security definer set search_path = public as $$
begin
  return (select w.defender from public.guild_wars w
            join public.war_sides x on x.war_id = w.id and x.guild_id = p_attacker and x.side = 'd' and x.joined_at is not null
            join public.war_sides y on y.war_id = w.id and y.guild_id::text = p_holder and y.side = 'a' and y.joined_at is not null
           where w.status = 'open' and p_region = any (w.claims) order by w.id limit 1);
end $$;

-- The guilds that besiege p_defender on the same side of a war as p_guild (their sieges share the daily limits).
create or replace function public.war_comrades(p_guild uuid, p_defender text) returns uuid[]
language plpgsql stable security definer set search_path = public as $$
begin
  return array(select p_guild union
    select y.guild_id from public.guild_wars w
      join public.war_sides x on x.war_id = w.id and x.guild_id = p_guild and x.joined_at is not null
      join public.war_sides h on h.war_id = w.id and h.guild_id::text = p_defender and h.joined_at is not null and h.side <> x.side
      join public.war_sides y on y.war_id = w.id and y.side = x.side and y.joined_at is not null
     where w.status = 'open');
end $$;

-- v0245, now: a land that changed hands inside this very war rests 12 hours instead of 24.
create or replace function public.siege_land_free_at(p_region text, p_guild uuid) returns timestamptz
language plpgsql stable security definer set search_path = public as $$
declare r public.regions; mates uuid[]; opened timestamptz; foes uuid[];
begin
  select * into r from public.regions where id = p_region;
  if p_guild is null or r.owner_kind is distinct from 'guild' then return public.siege_land_free_at(p_region); end if;
  mates := public.war_comrades(p_guild, r.owner_ref);
  if public.war_can_siege(p_guild, p_region) then
    select w.opens_at, array(select z.guild_id from public.war_sides z where z.war_id = w.id and z.joined_at is not null)
      into opened, foes
      from public.guild_wars w
      join public.war_sides x on x.war_id = w.id and x.guild_id = p_guild and x.joined_at is not null
      join public.war_sides y on y.war_id = w.id and y.guild_id::text = r.owner_ref and y.joined_at is not null and y.side <> x.side
     where w.status = 'open' and p_region = any (w.claims) order by w.id limit 1;
  end if;
  return (select max(coalesce(resolved_at, ends_at)
                     + case when status = 'failed' then make_interval(hours => public.ct('siege_held_hours')::int)
                            when opened is not null and resolved_at >= opened and attacker = any (foes)
                              then make_interval(hours => public.ct('war_retake_hours')::int)
                            else public.siege_truce() end)
            from public.sieges where region = p_region and (status = 'won' or (status = 'failed' and attacker = any (mates))));
end $$;

-- The pending sieges of a war, by either side.
create or replace function public.war_sieges(p_war bigint) returns setof public.sieges
language plpgsql stable security definer set search_path = public as $$
begin
  return query select s.* from public.guild_wars w
    join public.war_sides x on x.war_id = w.id and x.joined_at is not null
    join public.war_sides y on y.war_id = w.id and y.joined_at is not null and y.side <> x.side
    join public.sieges s on s.attacker = x.guild_id and s.status = 'pending' and s.region = any (w.claims)
                        and s.defender_kind = 'guild' and s.defender_ref = y.guild_id::text
   where w.id = p_war;
end $$;

select pg_temp.patch('public.war_end(bigint,text)',
$a$     where status = 'pending' and defender_kind = 'guild' and defender_ref = w.defender::text and region = any (w.claims)
       and attacker in (select guild_id from public.war_sides where war_id = w.id and side = 'a' and joined_at is not null)
    returning region)$a$,
$b$     where id in (select x.id from public.war_sieges(w.id) x)   /* v0246 of either side */
    returning region)$b$);

-- ---- Allies at the walls ----

-- 'attack', 'defend' or null: the side a guild takes in a siege. Allies count once they joined the war.
create or replace function public.siege_side_of(p_siege public.sieges, p_guild uuid) returns text
language plpgsql stable security definer set search_path = public as $$
begin
  if p_guild is null then return null; end if;
  if p_siege.attacker = p_guild then return 'attack'; end if;
  if p_siege.defender_kind is distinct from 'guild' then return null; end if;
  if p_siege.defender_ref = p_guild::text then return 'defend'; end if;
  if p_siege.attacker is not null and p_guild = any (public.siege_side_guilds(p_siege.region, p_siege.attacker)) then return 'attack'; end if;
  if p_guild = any (public.siege_side_guilds(p_siege.region, p_siege.defender_ref::uuid)) then return 'defend'; end if;
  return null;
end $$;

create or replace function public.war_my_side(p_siege public.sieges, p_guild uuid) returns text
language plpgsql stable security definer set search_path = public as $$
begin
  return case public.siege_side_of(p_siege, p_guild) when 'attack' then 'a' when 'defend' then 'd' end;
end $$;

select pg_temp.patch('public.siege_strike()',
$a$  if m.guild_id is not null and m.guild_id = s.attacker then side := 'attack';
  elsif m.guild_id is not null and s.defender_kind = 'guild' and m.guild_id::text = s.defender_ref then side := 'defend';
  else raise$a$,
$b$  side := public.siege_side_of(s, m.guild_id);   /* v0246 allies too */
  if side is null then raise$b$);
select pg_temp.patch('public.siege_strike()', $a$public.engine_take(s.attacker, eng)$a$, $b$public.engine_take(m.guild_id, eng)$b$);
select pg_temp.patch('public.siege_strike()', $a$public.guild_fx(s.attacker, 'wildfire')$a$, $b$public.guild_fx(m.guild_id, 'wildfire')$b$);
select pg_temp.patch('public.siege_strike()', $a$public.guild_fx(s.attacker, 'g_fire')$a$, $b$public.guild_fx(m.guild_id, 'g_fire')$b$);
select pg_temp.patch('public.siege_strike()', $a$public.guild_fx(s.attacker, 'g_ram')$a$, $b$public.guild_fx(m.guild_id, 'g_ram')$b$);

select pg_temp.patch('public.siege_state()', $a$'field', case when s.status = 'pending' then public.siege_field(s) end,$a$,
$b$'field', case when s.status = 'pending' then public.siege_field(s) end,
        'my_side', case when s.status = 'pending' then public.siege_side_of(s, m.guild_id) end,   /* v0246 */$b$);

-- The confirm window can say 3 hours for the capital of a player kingdom.
select pg_temp.patch('public.siege_state()', $a$'notice_min', public.ct('siege_notice_min')::int,$a$,
$b$'notice_min', public.ct('siege_notice_min')::int, 'crown_notice_min', public.ct('crown_siege_min')::int,   /* v0246 */
    'capitals', (select coalesce(jsonb_agg(t.region), '[]'::jsonb) from public.sides x join public.settlements t on t.id = x.capital_settlement where x.kind = 'crown'),$b$);

select pg_temp.patch('public.siege_declare(text)',
$a$ minutes: be there and repair the walls.', g.name, g.tag, r.name, (extract(epoch from win) / 60)::int));
  end if;$a$,
$b$ minutes: be there and repair the walls.', g.name, g.tag, r.name, (extract(epoch from win) / 60)::int));
    perform public.guild_note(x, format('Our ally %s [%s] besieges %s. The battle for the land begins in %s minutes: be there, strike the walls and fight beside them.',   /* v0246 */
              g.name, g.tag, r.name, (extract(epoch from win) / 60)::int))
       from unnest(public.siege_side_guilds(r.id, g.id)) x where x <> g.id;
    perform public.guild_note(x, format('%s [%s] besieges %s, a land of our ally %s! The battle for the land begins in %s minutes: be there, repair the walls and fight beside them.',
              g.name, g.tag, r.name, r.owner_name, (extract(epoch from win) / 60)::int))
       from unnest(public.siege_side_guilds(r.id, r.owner_ref::uuid)) x where x <> r.owner_ref::uuid;
  end if;$b$);

-- ---- The land won back ----

create or replace function public.siege_won(p_id bigint, p_how text) returns void
language plpgsql security definer set search_path = public as $$
declare s public.sieges; land text; back uuid; own public.guilds;   /* v0246 */
begin
  select * into s from public.sieges where id = p_id for update;
  if s.id is null or s.status <> 'pending' then return; end if;
  select name into land from public.regions where id = s.region;
  update public.sieges set status = 'won', resolved_at = now(), garrison_hp = 0 where id = s.id;
  -- The garrisons are scattered: the new holders hire their own.
  update public.settlements set soldiers = 0 where region = s.region and soldiers > 0;
  if s.attacker is null or not exists (select 1 from public.guilds where id = s.attacker) then return; end if;
  if s.defender_kind = 'guild' then back := public.war_retake_for(s.region, s.attacker, s.defender_ref); end if;   /* v0246 */
  perform public.land_set_owner(s.region, coalesce(back, s.attacker));
  perform public.war_siege_done(s.id, true);   /* v0239 war score */
  perform public.siege_feast(s.id, s.attacker);  /* v0255 */
  if back is null then
    perform public.system_chat(format('%s [%s] has taken %s! %s', s.attacker_name, s.attacker_tag, land, p_how));
    perform public.guild_note(s.attacker, format('%s is ours! %s', land, p_how));
  else
    select * into own from public.guilds where id = back;
    if back = s.attacker then
      perform public.system_chat(format('%s [%s] has won back %s! %s', s.attacker_name, s.attacker_tag, land, p_how));
    else
      perform public.system_chat(format('%s [%s] has won back %s for %s [%s]! %s', s.attacker_name, s.attacker_tag, land, own.name, own.tag, p_how));
    end if;
    perform public.guild_note(back, format('%s is ours again! %s', land, p_how));
    if back <> s.attacker then perform public.guild_note(s.attacker, format('We won back %s for our ally %s. %s', land, own.name, p_how)); end if;
  end if;
  if s.defender_kind = 'guild' and exists (select 1 from public.guilds where id::text = s.defender_ref) then
    perform public.guild_note(s.defender_ref::uuid, format('We lost %s to %s. %s', land, s.attacker_name, p_how));
  end if;
  insert into public.adventure_log (character_id, kind, body)
    select gm.character_id, 'info', case when back is null then format('Your guild took %s in a siege.', land)
                                         else format('Your guild won back %s in a siege.', land) end
      from public.guild_members gm where gm.guild_id = s.attacker;
end $$;

-- War score: +40 to the side that took the land, +25 to the side that held it.
select pg_temp.patch('public.war_siege_done(bigint,boolean)', $a$declare s public.sieges; d uuid; war bigint; land text;$a$,
$b$declare s public.sieges; d uuid; war bigint; land text; sd text;   /* v0246 */$b$);
select pg_temp.patch('public.war_siege_done(bigint,boolean)',
$a$    select w.id into war from public.guild_wars w
      join public.war_sides x on x.war_id = w.id and x.guild_id = s.attacker and x.side = 'a' and x.joined_at is not null
     where w.status = 'open' and w.defender = d and s.region = any (w.claims)
     order by w.id limit 1;$a$,
$b$    select w.id, x.side into war, sd from public.guild_wars w   /* v0246 either side may besiege */
      join public.war_sides x on x.war_id = w.id and x.guild_id = s.attacker and x.joined_at is not null
      join public.war_sides y on y.war_id = w.id and y.guild_id = d and y.joined_at is not null and y.side <> x.side
     where w.status = 'open' and s.region = any (w.claims)
     order by w.id limit 1;$b$);
select pg_temp.patch('public.war_siege_done(bigint,boolean)', $a$public.war_score_add(war, 'a', 'siege_won', public.ct('war_pts_siege')::int, jsonb_build_object('land', land))$a$,
$b$public.war_score_add(war, sd, 'siege_won', public.ct('war_pts_siege')::int, jsonb_build_object('land', land, 'back', sd = 'd'))$b$);
select pg_temp.patch('public.war_siege_done(bigint,boolean)', $a$public.war_score_add(war, 'd', 'siege_held',$a$,
$b$public.war_score_add(war, case sd when 'a' then 'd' else 'a' end, 'siege_held',$b$);

-- "has risen to 1 stars" read badly in both languages.
select pg_temp.patch('public.glory_add(uuid,numeric,uuid)', $a$'%s [%s] has risen to %s stars of Glory!'$a$, $b$'%s [%s] rises in Glory! Stars: %s.'$b$);

-- ---- A battle that could never end ----

-- Found by a random play-through: when soldiers left a garrison while its battle was being fought (unpaid, or sent
-- home), the end of the battle tried to put the survivors back, the "no new soldiers during a battle" rule refused, and
-- the battle never ended: its heroes stayed in it, and no other live fight was moved on by the server either.
select pg_temp.patch('public.siege_field_end(public.pvp_fights,text)', $a$update public.settlements set soldiers = left_n where$a$,
$b$update public.settlements set soldiers = least(soldiers, left_n) /* v0246 */ where$b$);

-- One fight or siege that fails no longer holds up the others.
select pg_temp.patch('public.pvp_settle_all()', $a$    perform public.pvp_settle(r.id);
$a$, $b$    begin   /* v0246 */
      perform public.pvp_settle(r.id);
    exception when others then raise warning 'pvp_settle %: %', r.id, sqlerrm; end;
$b$);
create or replace function public.siege_tick() returns void
language plpgsql security definer set search_path = public as $$
declare s public.sieges;
begin
  -- Battles whose muster is over.
  for s in select * from public.sieges where status = 'pending' and breached_at is not null and battle_at <= now() and battle is null
            order by id for update skip locked loop
    begin   /* v0246 */
      perform public.siege_battle(s.id);
    exception when others then raise warning 'siege_tick %: %', s.id, sqlerrm; end;
  end loop;
  -- Assaults that ran out of time with the walls standing.
  for s in select * from public.sieges where status = 'pending' and breached_at is null and ends_at <= now()
            order by id for update skip locked loop
    begin
      if s.defender_kind = 'guild' and exists (select 1 from public.guilds where id::text = s.defender_ref) then   /* v0238 */
        update public.sieges set breached_at = now(), battle_at = now() where id = s.id;
        perform public.siege_battle(s.id);
        continue;
      end if;
      perform public.siege_lost(s.id, 'The garrison held.');
    exception when others then raise warning 'siege_tick %: %', s.id, sqlerrm; end;
  end loop;
end $$;

do $$
declare f text;
begin
  foreach f in array array['war_retake_for(text,uuid,text)', 'siege_side_of(public.sieges,uuid)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;

-- ---- Ukrainian (written by scripts/l10n0246/gen.mjs) ----
-- Interface, patch notes and journal lines (36)
with t(k, uk, src) as (values
  ('<strong>Guild orders</strong>: on the Treasury page of the Guild tab, members post orders for gear, potions, dishes or materials with the gold put aside. A specialist with Work Orders or Supply Contracts in that profession''s charter fills them by parcel to the post where the order was posted, and is paid for each piece.', '<strong>Замовлення гільдії</strong>: на сторінці «Скарбниця» вкладки «Гільдія» учасники розміщують замовлення на спорядження, зілля, страви чи матеріали, відкладаючи під них золото. Фахівець із Замовленнями чи Контрактами на постачання в грамоті цієї професії виконує їх посилкою на ту пошту, де розмістили замовлення, і отримує плату за кожну річ.', '<strong>Guild orders</strong>: on the Treasury page of the Guild tab, members post orders for gear, potions, dishes or materials with the gold put aside. A specialist with Work Orders or Supply Contracts in that profession''s charter fills them by parcel to the post where the order was posted, and is paid for each piece.'),
  ('The <strong>Guild tab</strong> shows your guild from anywhere, on four pages: <strong>Members</strong>, <strong>Treasury</strong> (gold, storehouse, armoury and orders), <strong>Diplomacy</strong> (relations, wars, the ladder) and <strong>Kingdom</strong> (Guild Hall upgrades, founding and ruling a kingdom). The chat panel gets a <strong>Guild</strong> tab that only your guild can read, and a read-only <strong>Guild System Messages</strong> tab for guild notices.', '<strong>Вкладка «Гільдія»</strong> показує вашу гільдію звідусіль на чотирьох сторінках: <strong>Учасники</strong>, <strong>Скарбниця</strong> (золото, склад, арсенал і замовлення), <strong>Дипломатія</strong> (стосунки, війни, рейтинг) і <strong>Королівство</strong> (покращення зали гільдії, заснування королівства й правління ним). У чаті з’являється вкладка <strong>Гільдія</strong>, яку читає лише ваша гільдія, і вкладка <strong>Системні повідомлення гільдії</strong> лише для читання.', 'The <strong>Guild tab</strong> shows your guild from anywhere, on four pages: <strong>Members</strong>, <strong>Treasury</strong> (gold, storehouse, armoury and orders), <strong>Diplomacy</strong> (relations, wars, the ladder) and <strong>Kingdom</strong> (Guild Hall upgrades, founding and ruling a kingdom). The chat panel gets a <strong>Guild</strong> tab that only your guild can read, and a read-only <strong>Guild System Messages</strong> tab for guild notices.'),
  ('<strong>Treasury:</strong> members give gold to their guild on the Treasury page of the Guild tab. It pays for buildings and garrisons.', '<strong>Скарбниця:</strong> учасники дають золото своїй гільдії на сторінці «Скарбниця» вкладки «Гільдія». Ним платять за будівлі та гарнізони.', '<strong>Treasury:</strong> members give gold to their guild on the Treasury page of the Guild tab. It pays for buildings and garrisons.'),
  ('<strong>Storehouse:</strong> on the Treasury page of the Guild tab. Any member can give materials from their Resource Bag; officers hand materials out to members.', '<strong>Склад:</strong> на сторінці «Скарбниця» вкладки «Гільдія». Будь-який учасник може дати матеріали зі своєї сумки ресурсів; офіцери видають матеріали учасникам.', '<strong>Storehouse:</strong> on the Treasury page of the Guild tab. Any member can give materials from their Resource Bag; officers hand materials out to members.'),
  ('Every pair of guilds is <strong>Allied</strong>, under a <strong>Pact</strong> or <strong>Neutral</strong>. The <strong>Diplomacy</strong> page of the Guild tab lists every other guild with its kingdom, members, lands, Standing and your relation to it. Only the guild <strong>leader</strong> makes and answers offers; an offer lasts a day.', 'Кожна пара гільдій — <strong>Союзники</strong>, у <strong>Пакті</strong> або <strong>Нейтральні</strong>. Сторінка <strong>Дипломатія</strong> вкладки «Гільдія» показує кожну іншу гільдію з її королівством, учасниками, землями, репутацією та вашими стосунками. Лише <strong>ватажок</strong> гільдії робить пропозиції й відповідає на них; пропозиція діє добу.', 'Every pair of guilds is <strong>Allied</strong>, under a <strong>Pact</strong> or <strong>Neutral</strong>. The <strong>Diplomacy</strong> page of the Guild tab lists every other guild with its kingdom, members, lands, Standing and your relation to it. Only the guild <strong>leader</strong> makes and answers offers; an offer lasts a day.'),
  ('<strong>Declaring:</strong> the guild leader presses <strong>⚔ War</strong> beside a guild on the Diplomacy page of the Guild tab, ticks 1 to 3 of its lands and picks when the war opens: <strong>3 to 48 hours</strong> ahead. Both guilds, their allies and the whole server are told at once.', '<strong>Оголошення:</strong> ватажок гільдії натискає <strong>⚔ Війна</strong> біля гільдії на сторінці «Дипломатія» вкладки «Гільдія», позначає 1–3 її землі й обирає, коли почнеться війна: через <strong>3–48 годин</strong>. Обидві гільдії, їхні союзники й увесь сервер дізнаються одразу.', '<strong>Declaring:</strong> the guild leader presses <strong>⚔ War</strong> beside a guild on the Diplomacy page of the Guild tab, ticks 1 to 3 of its lands and picks when the war opens: <strong>3 to 48 hours</strong> ahead. Both guilds, their allies and the whole server are told at once.'),
  ('<strong>Winning a land back:</strong> the defenders may besiege a claimed land they lost in this war, but no other land of the attackers. A land that changed hands rests <strong>12 hours</strong> before the next siege of the same war. A land won back goes to the guild it was taken from, also when an ally wins the battle.', '<strong>Повернення землі:</strong> оборонці можуть облягати заявлену землю, яку втратили в цій війні, але жодної іншої землі нападників. Земля, що змінила власника, відпочиває <strong>12 годин</strong> до наступної облоги тієї самої війни. Повернута земля дістається гільдії, у якої її забрали, навіть якщо битву виграв союзник.', '<strong>Winning a land back:</strong> the defenders may besiege a claimed land they lost in this war, but no other land of the attackers. A land that changed hands rests <strong>12 hours</strong> before the next siege of the same war. A land won back goes to the guild it was taken from, also when an ally wins the battle.'),
  ('<strong>War score:</strong> each side of an open war earns points. A claimed land taken or won back in a siege gives <strong>+40</strong> to the side that took it; a siege beaten off gives <strong>+25</strong> to the side that held; at the end of each war day the defenders get <strong>+5</strong> for each claimed land they still hold; each enemy hero beaten in the field gives <strong>+1</strong> (at most 15 a day per side and 3 a day for the same hero, nothing for a hero 10 or more levels below you). The war card shows the score and what earned it.', '<strong>Рахунок війни:</strong> кожна сторона відкритої війни заробляє очки. Заявлена земля, взята або повернута в облозі, дає <strong>+40</strong> стороні, що її взяла; відбита облога дає <strong>+25</strong> стороні, що встояла; наприкінці кожного дня війни оборонці отримують <strong>+5</strong> за кожну заявлену землю, яку ще тримають; кожен ворожий герой, переможений у полі, дає <strong>+1</strong> (щонайбільше 15 на добу для сторони й 3 на добу за того самого героя, нічого за героя на 10 і більше рівнів нижчого за вас). Картка війни показує рахунок і за що його здобуто.', '<strong>War score:</strong> each side of an open war earns points. A claimed land taken or won back in a siege gives <strong>+40</strong> to the side that took it; a siege beaten off gives <strong>+25</strong> to the side that held; at the end of each war day the defenders get <strong>+5</strong> for each claimed land they still hold; each enemy hero beaten in the field gives <strong>+1</strong> (at most 15 a day per side and 3 a day for the same hero, nothing for a hero 10 or more levels below you). The war card shows the score and what earned it.'),
  ('<strong>Keeping watch:</strong> while your guild is at war, a badge beside your name counts down to the next thing that matters (a war opening, a siege''s battle) and opens the Diplomacy page. On the World map, lands of guilds you fight are ringed in red, your allies'' in blue, and the lands your wars claim carry a ⚑ flag.', '<strong>Пильність:</strong> поки ваша гільдія воює, значок біля вашого імені відлічує час до наступної важливої події (початку війни, битви облоги) і відкриває сторінку «Дипломатія». На мапі світу землі гільдій, з якими ви воюєте, обведено червоним, землі союзників — синім, а землі, на які претендують ваші війни, позначено прапорцем ⚑.', '<strong>Keeping watch:</strong> while your guild is at war, a badge beside your name counts down to the next thing that matters (a war opening, a siege''s battle) and opens the Diplomacy page. On the World map, lands of guilds you fight are ringed in red, your allies'' in blue, and the lands your wars claim carry a ⚑ flag.'),
  ('<strong>Founding a kingdom:</strong> an independent guild with the Royal charter that holds 8 lands joined by roads, one with a city of its own, can proclaim a kingdom on the Kingdom page of the Guild tab for 100,000 gold and the Crown regalia (rare ingots and planks). The leader names it, picks which guild city becomes the capital (the others stay as its towns) and one royal edict, an advantage with a drawback. For 7 days the realm must hold while any guild may declare war on it, with no new-land shield; if it drops below 8 joined lands or loses the capital, the coronation fails and half the gold is lost. On day 7 the kingdom is crowned and every hero of the guild becomes its citizen. At most 2 player kingdoms at a time.', '<strong>Заснування королівства:</strong> незалежна гільдія з королівською грамотою, що тримає 8 земель, поєднаних дорогами, і серед них одну зі своїм містом, може проголосити королівство на сторінці «Королівство» вкладки «Гільдія» за 100 000 золота та королівські регалії (рідкісні злитки й дошки). Лідер дає йому назву, обирає, яке місто гільдії стане столицею (інші лишаються його містами), та один королівський едикт — перевагу з вадою. 7 днів держава мусить вистояти, поки будь-яка гільдія може оголосити їй війну без захисту нових земель; якщо поєднаних земель стане менше 8 або буде втрачено столицю, коронація зривається, і половина золота пропадає. На 7-й день королівство коронують, і кожен герой гільдії стає його громадянином. Одночасно щонайбільше 2 королівства гравців.', '<strong>Founding a kingdom:</strong> an independent guild with the Royal charter that holds 8 lands joined by roads, one with a city of its own, can proclaim a kingdom on the Kingdom page of the Guild tab for 100,000 gold and the Crown regalia (rare ingots and planks). The leader names it, picks which guild city becomes the capital (the others stay as its towns) and one royal edict, an advantage with a drawback. For 7 days the realm must hold while any guild may declare war on it, with no new-land shield; if it drops below 8 joined lands or loses the capital, the coronation fails and half the gold is lost. On day 7 the kingdom is crowned and every hero of the guild becomes its citizen. At most 2 player kingdoms at a time.'),
  ('<strong>Vassals:</strong> an independent guild can pledge itself to a crown on the Kingdom page of the Guild tab. Before the crowning only the founders'' allies can, and their lands count toward the realm. Afterwards any independent guild that holds land may ask, and the <strong>Monarch</strong> (the leader of the royal guild) accepts. A vassal keeps its lands, treasury and leader, its heroes become citizens for free, and it leaves by declaring independence. The royal guild itself cannot leave.', '<strong>Васали:</strong> незалежна гільдія може присягнути короні на сторінці «Королівство» вкладки «Гільдія». До коронації це можуть лише союзники засновників, і їхні землі зараховуються до держави. Після неї проситися може будь-яка незалежна гільдія, що тримає землю, а <strong>Монарх</strong> (лідер королівської гільдії) приймає. Васал зберігає свої землі, скарбницю й лідера, його герої стають громадянами безкоштовно, і він може піти, проголосивши незалежність. Сама королівська гільдія піти не може.', '<strong>Vassals:</strong> an independent guild can pledge itself to a crown on the Kingdom page of the Guild tab. Before the crowning only the founders'' allies can, and their lands count toward the realm. Afterwards any independent guild that holds land may ask, and the <strong>Monarch</strong> (the leader of the royal guild) accepts. A vassal keeps its lands, treasury and leader, its heroes become citizens for free, and it leaves by declaring independence. The royal guild itself cannot leave.'),
  ('<strong>Glory</strong> is a guild''s record of victory: a siege won against a guild <strong>3</strong>, a siege held <strong>2</strong>, a ruler''s or crown land taken <strong>1</strong>, a war won <strong>10</strong>, defenders who hold every claimed land when an open war of at least a day ends (lands won back count) <strong>6</strong>, each ally on the winning side <strong>4</strong>.', '<strong>Слава</strong> — це літопис перемог гільдії: облога, виграна проти гільдії, <strong>3</strong>, відбита облога <strong>2</strong>, взята земля володаря чи корони <strong>1</strong>, виграна війна <strong>10</strong>, оборонці, що тримають усі заявлені землі, коли закінчується відкрита війна тривалістю щонайменше день (повернуті землі рахуються), <strong>6</strong>, кожен союзник на боці переможців <strong>4</strong>.', '<strong>Glory</strong> is a guild''s record of victory: a siege won against a guild <strong>3</strong>, a siege held <strong>2</strong>, a ruler''s or crown land taken <strong>1</strong>, a war won <strong>10</strong>, defenders who hold every claimed land when an open war of at least a day ends (lands won back count) <strong>6</strong>, each ally on the winning side <strong>4</strong>.'),
  ('A siege gives <strong>30 minutes'' notice</strong>: the <strong>encirclement</strong> starts the moment it is declared. Members of the besieging guild who are in the land press <strong>Assault the walls</strong> once a minute: the hit uses your attack and Intellect, and the walls hit back. Members of the guild that holds the land press <strong>Repair the walls</strong> instead. Heroes of allied guilds that answered the call to arms do the same for their side, with siege engines from their own armoury.', 'Облога попереджає за <strong>30 хвилин</strong>: <strong>оточення</strong> починається, щойно її оголошено. Члени гільдії-облягача на цій землі раз на хвилину тиснуть <strong>Штурмувати стіни</strong>: удар залежить від вашої атаки й Інтелекту, а стіни б’ють у відповідь. Члени гільдії, що тримає землю, натомість тиснуть <strong>Лагодити стіни</strong>. Герої союзних гільдій, що відповіли на заклик до зброї, роблять те саме для своєї сторони, з облоговими машинами з власного арсеналу.', 'A siege gives <strong>30 minutes'' notice</strong>: the <strong>encirclement</strong> starts the moment it is declared. Members of the besieging guild who are in the land press <strong>Assault the walls</strong> once a minute: the hit uses your attack and Intellect, and the walls hit back. Members of the guild that holds the land press <strong>Repair the walls</strong> instead. Heroes of allied guilds that answered the call to arms do the same for their side, with siege engines from their own armoury.'),
  ('<strong>Limits:</strong> a guild runs one siege at a time. A land that changed hands is safe for 24 hours (12 from the two sides of the war it changed hands in). A land that held is safe from the same side for 12, and a guild can face at most 2 sieges a day from one side of a war.', '<strong>Обмеження:</strong> гільдія веде одну облогу за раз. Земля, що змінила власника, у безпеці 24 години (12 від обох сторін війни, у якій вона змінила власника). Земля, що встояла, 12 годин у безпеці від тієї самої сторони, і одна сторона війни може облягати гільдію щонайбільше 2 рази на добу.', '<strong>Limits:</strong> a guild runs one siege at a time. A land that changed hands is safe for 24 hours (12 from the two sides of the war it changed hands in). A land that held is safe from the same side for 12, and a guild can face at most 2 sieges a day from one side of a war.'),
  ('Guild page', 'Сторінка гільдії', 'Guild page'),
  ('Our side besieges this land: the battle begins when the countdown ends', 'Наша сторона облягає цю землю: битва почнеться, коли скінчиться відлік', 'Our side besieges this land: the battle begins when the countdown ends'),
  ('Our side defends this land: the battle begins when the countdown ends', 'Наша сторона обороняє цю землю: битва почнеться, коли скінчиться відлік', 'Our side defends this land: the battle begins when the countdown ends'),
  ('{0} Travel to {1} to strike or repair the walls and fight beside them.', '{0} Щоб бити або лагодити стіни й битися поруч із ними, вирушайте сюди: {1}.', '{0} Travel to {1} to strike or repair the walls and fight beside them.'),
  ('The capital of a player kingdom can be besieged only in a war that claims it. The battle begins 3 hours after the siege is declared, against its defenders and 30 crown soldiers; strike the walls until then.', 'Столицю королівства гравців можна облягати лише у війні, що заявляє на неї претензію. Битва почнеться через 3 години після оголошення облоги, проти її оборонців і 30 королівських солдатів; до того бийте стіни.', 'The capital of a player kingdom can be besieged only in a war that claims it. The battle begins 3 hours after the siege is declared, against its defenders and 30 crown soldiers; strike the walls until then.'),
  (' · held by {0}', ' · тримає {0}', ' · held by {0}'),
  ('A claimed land the attackers took can be besieged back 12 hours after it fell. Won back, it returns to {0}, whoever leads the siege.', 'Заявлену землю, яку взяли нападники, можна облягати у відповідь через 12 годин після її падіння. Повернута земля дістається гільдії {0}, хто б не вів облогу.', 'A claimed land the attackers took can be besieged back 12 hours after it fell. Won back, it returns to {0}, whoever leads the siege.'),
  ('{0} won back {1} in a siege.', '{0}: повернуто в облозі землю {1}.', '{0} won back {1} in a siege.'),
  ('Winning lands back, allies at the walls', 'Повернення земель, союзники біля стін', 'Winning lands back, allies at the walls'),
  ('Winning a land back: the defenders of a war can now besiege a claimed land they lost in it. A land that changed hands rests 12 hours before the next siege of the same war. A land won back returns to the guild it was taken from, also when an ally wins the battle, and it gives the defenders the same 40 points of war score.', 'Повернення землі: оборонці війни тепер можуть облягати заявлену землю, яку в ній втратили. Земля, що змінила власника, відпочиває 12 годин до наступної облоги тієї самої війни. Повернута земля дістається гільдії, у якої її забрали, навіть якщо битву виграв союзник, і дає оборонцям ті самі 40 очок рахунку війни.', 'Winning a land back: the defenders of a war can now besiege a claimed land they lost in it. A land that changed hands rests 12 hours before the next siege of the same war. A land won back returns to the guild it was taken from, also when an ally wins the battle, and it gives the defenders the same 40 points of war score.'),
  ('Allies at the walls: heroes of allied guilds that joined the war can now strike the walls or repair them for their side, with siege engines from their own guild''s armoury. When a siege is declared, the allies of both sides are told in their guild chat.', 'Союзники біля стін: герої союзних гільдій, що вступили у війну, тепер можуть бити або лагодити стіни для своєї сторони, з облоговими машинами з арсеналу власної гільдії. Коли оголошують облогу, союзники обох сторін дізнаються про це в чаті своєї гільдії.', 'Allies at the walls: heroes of allied guilds that joined the war can now strike the walls or repair them for their side, with siege engines from their own guild''s armoury. When a siege is declared, the allies of both sides are told in their guild chat.'),
  ('The Guild tab has four pages now: Members, Treasury, Diplomacy and Kingdom, with a number on the page where an offer waits for an answer. The war badge opens Diplomacy.', 'На вкладці «Гільдія» тепер чотири сторінки: Учасники, Скарбниця, Дипломатія і Королівство, з числом на сторінці, де пропозиція чекає на відповідь. Значок війни відкриває «Дипломатію».', 'The Guild tab has four pages now: Members, Treasury, Diplomacy and Kingdom, with a number on the page where an offer waits for an answer. The war badge opens Diplomacy.'),
  ('Besieging the capital of a player kingdom: the confirmation now says that the battle comes after 3 hours, not 30 minutes.', 'Облога столиці королівства гравців: вікно підтвердження тепер каже, що битва буде через 3 години, а не через 30 хвилин.', 'Besieging the capital of a player kingdom: the confirmation now says that the battle comes after 3 hours, not 30 minutes.'),
  ('Fixed: a battle for a land could hang forever if soldiers left the garrison while it was being fought. It also held up other battles and duels on the server.', 'Виправлено: битва за землю могла зависнути назавжди, якщо під час неї солдати залишали гарнізон. Вона також затримувала інші битви й дуелі на сервері.', 'Fixed: a battle for a land could hang forever if soldiers left the garrison while it was being fought. It also held up other battles and duels on the server.'),
  ('{0} [{1}] besieges {2}, a land of our ally {3}! The battle for the land begins in {4} minutes: be there, repair the walls and fight beside them.', '{0} [{1}] облягає {2}, землю нашого союзника {3}! Битва за землю почнеться за {4} хв: будьте там, лагодьте стіни й бийтеся поруч із ними.', '{0} [{1}] besieges {2}, a land of our ally {3}! The battle for the land begins in {4} minutes: be there, repair the walls and fight beside them.'),
  ('{0} [{1}] has won back {2} for {3} [{4}]! {5}', '{0} [{1}] повертає {2} для гільдії {3} [{4}]! {5}', '{0} [{1}] has won back {2} for {3} [{4}]! {5}'),
  ('{0} [{1}] has won back {2}! {3}', '{0} [{1}] повертає собі {2}! {3}', '{0} [{1}] has won back {2}! {3}'),
  ('{0} [{1}] rises in Glory! Stars: {2}.', 'Слава гільдії {0} [{1}] зростає! Зірок: {2}.', '{0} [{1}] rises in Glory! Stars: {2}.'),
  ('{0} is ours again! {1}', '{0} знову наша! {1}', '{0} is ours again! {1}'),
  ('Our ally {0} [{1}] besieges {2}. The battle for the land begins in {3} minutes: be there, strike the walls and fight beside them.', 'Наш союзник {0} [{1}] облягає {2}. Битва за землю почнеться за {3} хв: будьте там, бийте стіни й бийтеся поруч із ними.', 'Our ally {0} [{1}] besieges {2}. The battle for the land begins in {3} minutes: be there, strike the walls and fight beside them.'),
  ('We won back {0} for our ally {1}. {2}', 'Ми повернули {0} для нашого союзника {1}. {2}', 'We won back {0} for our ally {1}. {2}'),
  ('Your guild won back {0} in a siege.', 'Ваша гільдія повернула {0} в облозі.', 'Your guild won back {0} in a siege.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.33.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
