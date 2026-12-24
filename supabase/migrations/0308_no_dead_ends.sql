-- v0.40.0: no dead ends. What a hero could begin and never finish, and what a player was never told.
--   1. The quests of Hearthmoor Isle end with the isle: the ship pays the finished ones and strikes the others out. Heroes who
--      sailed earlier get the same once, at the end of this part. A finished quest can be given up too.
--   2. A class can be taken and changed on the mainland: there a trainer's trial counts wins over any monster near the hero's level.
--   3. Ten tasks of the isle that lead over the sea hang on the Bounty Boards of the mainland now, once for each hero.
--   4. The Briar King has the health for those who strike him lately, and pays by the level of the hero.
--   5. The journal keeps 50 lines about fights and 50 about everything else; while_away() tells what happened meanwhile.
--   6. A call for help reaches the party, the guild and the friends of the hero who calls.
--   7. Three forests of Worldthorn in the lands of level 70 and more.
--   8. Days: who played (hero_days), the world once a day (world_days), and admin_stats() for the admin panel.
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
-- 5a. The journal (first, because the clean-up of part 1 writes into it)
-- ------------------------------------------------------------------------------------------------

-- Fights and finds ('win', 'loss', 'loot') and everything else are counted apart, so that a night of Auto-Battle no longer
-- pushes out the line about a sale or a loan.
create or replace function public.write_log(cid uuid, k text, b text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
#variable_conflict use_column
declare f boolean := k in ('win', 'loss', 'loot');
begin
  insert into public.adventure_log (character_id, kind, body) values (cid, k, b);
  delete from public.adventure_log where character_id = cid and (kind in ('win', 'loss', 'loot')) = f
     and id < (select id from public.adventure_log where character_id = cid and (kind in ('win', 'loss', 'loot')) = f order by id desc offset 49 limit 1);
end
$function$;
revoke all on function public.write_log(uuid, text, text) from public, anon, authenticated;

-- Deals, parcels, wages and work are news, not loot: kinds of their own ('trade', 'work').
select pg_temp.patch('public.auction_buy_core(bigint)', $a$(c.id, 'loot', format('You bought$a$, $b$(c.id, 'trade', format('You bought$b$);
select pg_temp.patch('public.auction_buy_core(bigint)', $a$(l.seller_id, 'loot', format('%s bought your$a$, $b$(l.seller_id, 'trade', format('%s bought your$b$);
select pg_temp.patch('public.auction_buy_resource_untaxed(bigint, integer)', $a$'loot', format('You bought$a$, $b$'trade', format('You bought$b$);
select pg_temp.patch('public.auction_buy_resource_untaxed(bigint, integer)', $a$'loot', format('%s bought %s$a$, $b$'trade', format('%s bought %s$b$);
select pg_temp.patch('public.trade_accept(bigint, text)', $a$'loot', format('Trade with$a$, $b$'trade', format('Trade with$b$);
select pg_temp.patch('public.mail_collect(bigint)', $a$'loot', format('You collected a parcel$a$, $b$'trade', format('You collected a parcel$b$);
select pg_temp.patch('public.junk_bid(bigint, integer, integer)', $a$public.write_log(s.bidder, 'loot',$a$, $b$public.write_log(s.bidder, 'trade',$b$);
select pg_temp.patch('public.junk_bid(bigint, integer, integer)', $a$'loot', format('You bid$a$, $b$'trade', format('You bid$b$);
select pg_temp.patch('public.shop_till()', $a$'loot', format('You take$a$, $b$'trade', format('You take$b$);
select pg_temp.patch('public.settlement_collect(bigint)', $a$'loot', format('Your share as governor$a$, $b$'trade', format('Your share as governor$b$);
select pg_temp.patch('public.bank_settle(uuid)', $a$'loss', format('Your loan was due$a$, $b$'debt', format('Your loan was due$b$);
select pg_temp.patch('public.craft_finish(uuid, boolean)', $a$'loss', format('The work on$a$, $b$'work', format('The work on$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)', $a$case when ok > 0 then 'loot' else 'loss' end$a$, $b$'work'$b$);
select pg_temp.patch('public.gather_finish(uuid)', $a$case when coalesce((run ->> 'hits')::int, 0) > 0 then 'loot' else 'info' end$a$, $b$'work'$b$);
select pg_temp.patch('public.gather_finish(uuid)', $a$'loss', public.gather_summary$a$, $b$'work', public.gather_summary$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)', $a$case when (run ->> 'hits')::int > 0 then 'loot' else 'info' end$a$, $b$'work'$b$);
select pg_temp.patch('public.gather_stop()', $a$case when (run ->> 'hits')::int > 0 then 'loot' else 'info' end$a$, $b$'work'$b$);
select pg_temp.patch('public.gather_stop_for(uuid)', $a$case when (run ->> 'hits')::int > 0 then 'loot' else 'info' end$a$, $b$'work'$b$);
select pg_temp.patch('public.cook_core(uuid, jsonb, text, integer, boolean)', $a$'loot', format('You cook$a$, $b$'work', format('You cook$b$);
select pg_temp.patch('public.home_harvest(boolean)', $a$'loot', format('You pick$a$, $b$'work', format('You pick$b$);

-- ------------------------------------------------------------------------------------------------
-- 3. Tasks of the isle that lead over the sea (before part 1: whoever finished one in the past can hand it in now)
-- ------------------------------------------------------------------------------------------------

-- Nobody who stands before Captain Brannoc, Old Mag or Sister Wren can reach these places, and nobody who has been there comes
-- back to them. They hang on the Bounty Boards near the place now: the same work and the same pay, once for each hero.
update public.quests q set npc = 'board', requires = null, land = v.land, sort = v.sort, title = v.title, intro = v.intro
  from (values
    ('mag_fen',     'lisle_fens',         401, 'Fen Lilies',         'A letter from Old Mag of Hearthmoor: "The good lilies only grow where the fen is angriest, in the Weeping Fen. Make it a little less angry."'),
    ('mag_witch',   'lisle_fens',         402, 'Rival Brewers',      'A letter from Old Mag of Hearthmoor: "The bog witches of the Weeping Fen sell bad medicine and give my trade a bad name. Close their shops."'),
    ('wren_chapel', 'lisle_fens',         403, 'The Drowned Chapel', 'A letter from Sister Wren of Hearthmoor: "My old chapel lies under the water now, and its faithful still come to prayers. Free them."'),
    ('wren_morwen', 'lisle_fens',         404, 'Morwen of the Fen',  'A letter from Sister Wren of Hearthmoor: "Morwen was a healer once. She drowned saving a child. Now she drowns children, from a lair in the Weeping Fen. End it."'),
    ('cap_warden',  'thornspire_heights', 405, 'The Thornwarden',    'A letter from Captain Brannoc of Hearthmoor: "The Thornwarden guards the Thornspire Ruins the way I guard my city. One of us has to go. I cannot leave my gate, so go for me."'),
    ('mag_heart',   'thornspire_heights', 406, 'Heartwood Sap',      'A letter from Old Mag of Hearthmoor: "Briarblood comes from the Heart of the Briars. Give me peace there long enough for somebody to tap it."'),
    ('wren_barrow', 'ashen_marches',      407, 'The Barrow Watch',   'A letter from Sister Wren of Hearthmoor: "In Hollowcrown Barrow the guards of the old kings never stopped their watch. Relieve them."'),
    ('cap_khan',    'ashen_marches',      408, 'Ash and Embers',     'A letter from Captain Brannoc of Hearthmoor: "The Charred Khan rides again on the Ashen Steppe. The steppe needs a better ruler. Fewer would do."'),
    ('mag_mire',    'ashen_marches',      409, 'Glasswater',         'A letter from Old Mag of Hearthmoor: "Glasswater Mire shows things that are not there yet. I would like to see less of them."'),
    ('wren_king',   'ashen_marches',      410, 'Uncrowned',          'A letter from Sister Wren of Hearthmoor: "The Barrow King still wears his crown, in his lair under Hollowcrown Barrow. Take it off him, and his head if it comes too."')
  ) v(id, land, sort, title, intro)
 where q.id = v.id;

-- ------------------------------------------------------------------------------------------------
-- 1. The quests of the isle end with the isle
-- ------------------------------------------------------------------------------------------------

-- Is this a quest that nobody can hand in off the isle (the giver stands only there), or that asks for a deed on the isle?
create or replace function public.isle_giver(q public.quests) returns boolean
 language sql stable set search_path to 'public'
as $f$
  select q.npc not in ('board', 'steward') and q.reward_class is null
     and not exists (select 1 from public.city_spots s join public.zones z on z.id = s.city
                      where s.npc = q.npc and not public.on_isle(z.region) and not exists (select 1 from public.quest_posts p where p.npc = q.npc))
$f$;
create or replace function public.isle_deed(q public.quests) returns boolean
 language sql stable set search_path to 'public'
as $f$
  select q.reward_class is null and coalesce(case q.kind
    when 'land' then public.on_isle(q.target)
    when 'zone' then (select public.on_isle(z.region) from public.zones z where z.id = q.target)
    when 'kill' then (select public.on_isle(z.region) from public.monsters m join public.zones z on z.id = m.zone_id where m.id = q.target) end, false)
$f$;
revoke all on function public.isle_giver(public.quests) from public, anon, authenticated;
revoke all on function public.isle_deed(public.quests) from public, anon, authenticated;

-- Pays a finished quest: the second half of claim_quest_core(), for whoever has checked that it may be paid.
create or replace function public.quest_pay(p_hero uuid, q public.quests)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare t public.item_templates; inv_id bigint; inv public.inventory; bits text[] := '{}';
begin
  update public.character_quests set status = 'claimed', claimed_at = now(), times_done = times_done + 1
   where character_id = p_hero and quest_id = q.id;
  update public.characters set gold = gold + q.reward_gold where id = p_hero;
  bits := bits || format('%s gold', q.reward_gold) || format('%s XP', q.reward_xp);
  if q.reward_item is not null then
    select * into t from public.item_templates where id = q.reward_item;
    inv_id := public.roll_item(p_hero, q.reward_item);
    select * into inv from public.inventory where id = inv_id;
    bits := bits || public.inv_name(inv, t);
  end if;
  if q.reward_consumable is not null and q.reward_qty > 0 then
    insert into public.character_consumables (character_id, consumable_id, qty)
    values (p_hero, q.reward_consumable, least(public.pouch_max(), q.reward_qty))
    on conflict (character_id, consumable_id)
      do update set qty = least(public.pouch_max(), character_consumables.qty + excluded.qty);
    bits := bits || format('%s %s', q.reward_qty, (select name from public.consumables where id = q.reward_consumable));
  end if;
  perform public.write_log(p_hero, 'level', format('Quest done: %s. Reward: %s.', q.title, array_to_string(bits, ', ')));
  perform public.give_xp(p_hero, q.reward_xp);
end $function$;
revoke all on function public.quest_pay(uuid, public.quests) from public, anon, authenticated;

create or replace function public.claim_quest_core(p_id text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare c public.characters; q public.quests; cq public.character_quests;
begin
  c := public.my_hero();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into q from public.quests where id = p_id;
  select * into cq from public.character_quests where character_id = c.id and quest_id = p_id for update;
  if cq.status is distinct from 'ready' then raise exception 'That quest is not finished yet' using detail = public.err_ev('e_that_quest_not_finished', '[]'::jsonb); end if;
  if q.reward_item is not null and public.bag_used(c.id) >= public.bag_capacity(c.id) then
    raise exception 'Make room in your bag first' using detail = public.err_ev('e_make_room_in_bag', '[]'::jsonb);
  end if;
  perform public.quest_pay(c.id, q);   /* v0400 */
end $function$;
revoke all on function public.claim_quest_core(text) from public, anon, authenticated;

-- A hero who has left the isle: finished quests of its people are paid (a full bag is no reason to lose a reward), the others
-- are struck out. Pay may finish the next one ("reach level 3"), so it goes round until nothing is ready.
create or replace function public.isle_quests_settle(p_hero uuid)
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare q public.quests; n int := 0; again boolean := true; left_n int;
begin
  perform 1 from public.characters where id = p_hero for no key update;
  while again loop
    again := false;
    for q in select x.* from public.character_quests cq join public.quests x on x.id = cq.quest_id
              where cq.character_id = p_hero and cq.status = 'ready' and public.isle_giver(x) order by x.sort, x.id loop
      perform public.quest_pay(p_hero, q);
      if q.reward_relic is not null then perform public.relic_grant(p_hero, q.reward_relic); end if;
      n := n + 1; again := true;
    end loop;
    if again then perform public.quest_state_check(p_hero); end if;
  end loop;
  with gone as (
    select cq.quest_id, cq.times_done from public.character_quests cq join public.quests x on x.id = cq.quest_id
     where cq.character_id = p_hero and cq.status = 'active' and (public.isle_giver(x) or public.isle_deed(x))
  ), d as (
    delete from public.character_quests cq using gone where cq.character_id = p_hero and cq.quest_id = gone.quest_id and gone.times_done = 0 returning 1
  ), u as (
    update public.character_quests cq set status = 'claimed' from gone where cq.character_id = p_hero and cq.quest_id = gone.quest_id and gone.times_done > 0 returning 1
  ) select (select count(*) from d) + (select count(*) from u) into left_n;
  if left_n > 0 then perform public.write_log(p_hero, 'info', 'The tasks you had not finished on Hearthmoor Isle stay behind.'); end if;
  return n;
end $function$;
revoke all on function public.isle_quests_settle(uuid) from public, anon, authenticated;

select pg_temp.patch('public.choose_side(text)', $a$  perform public.write_log(c.id, 'info', case when s.kind = 'neutral'$a$,
  $b$  perform public.isle_quests_settle(c.id);   /* v0400 */
  perform public.write_log(c.id, 'info', case when s.kind = 'neutral'$b$);

-- A finished quest can be given up as well (its reward with it).
create or replace function public.abandon_quest(p_id text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare c public.characters;
begin
  c := public.my_hero();
  delete from public.character_quests where character_id = c.id and quest_id = p_id and status in ('active', 'ready') and times_done = 0;
  update public.character_quests set status = 'claimed'
   where character_id = c.id and quest_id = p_id and status in ('active', 'ready') and times_done > 0;
end $function$;
revoke all on function public.abandon_quest(text) from public, anon;
grant execute on function public.abandon_quest(text) to authenticated;

-- Once, for the heroes who sailed before today.
do $$
declare r record; n int := 0;
begin
  for r in select cq.character_id as id from public.character_quests cq join public.characters c on c.id = cq.character_id and c.side is not null
             join public.quests q on q.id = cq.quest_id
            where cq.status in ('active', 'ready') and (public.isle_giver(q) or (cq.status = 'active' and public.isle_deed(q)))
            group by 1 loop
    begin
      perform public.isle_quests_settle(r.id);
      n := n + 1;
    exception when others then raise warning 'isle quests of %: %', r.id, sqlerrm; end;
  end loop;
  raise notice 'isle quests settled for % heroes', n;
end $$;

-- ------------------------------------------------------------------------------------------------
-- 2. A class on the mainland
-- ------------------------------------------------------------------------------------------------

-- The first trials are fought in Mossy Hollow, and no ship goes there. For a hero with a banner every win counts over a monster
-- that is at most five levels below them. Returns that lowest level; null = still on the isle, where only the Hollow counts.
create or replace function public.trial_level(p_side text, p_level int) returns int
 language sql immutable
as $f$ select case when p_side is not null then greatest(1, p_level - 5) end $f$;
revoke all on function public.trial_level(text, int) from public, anon, authenticated;

select pg_temp.patch('public.battle_quest_progress()', $a$
            or (q.kind = 'land' and q.target = rid));
    -- Avenge$a$, $b$
            or (q.kind = 'land' and q.target = rid)
            or (q.reward_class is not null and new.monster_level >= (select public.trial_level(h.side, h.level) from public.characters h where h.id = new.character_id)));   /* v0400 */
    -- Avenge$b$);
select pg_temp.patch('public.kill_credit(uuid, jsonb, text)', $a$declare tot int; r record; need int;$a$,
  $b$declare tot int; r record; need int; tl int := (select public.trial_level(h.side, h.level) from public.characters h where h.id = cid);   /* v0400 */$b$);
select pg_temp.patch('public.kill_credit(uuid, jsonb, text)', $a$or (q2.kind = 'land' and q2.target = z.region)
$a$, $b$or (q2.kind = 'land' and q2.target = z.region)
                                  or (q2.reward_class is not null and m.level >= tl)
$b$);
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', $a$or (q.kind = 'land' and q.target = z.region));
  -- Heroes$a$, $b$or (q.kind = 'land' and q.target = z.region)
          or (q.reward_class is not null and m.level >= public.trial_level(c.side, c.level)));   /* v0400 */
  -- Heroes$b$);

-- ------------------------------------------------------------------------------------------------
-- 4. The Briar King
-- ------------------------------------------------------------------------------------------------

-- He grew by 15% with every fall and never shrank, while his gold and XP stayed those of a first evening.
-- boss_strike(): what one strike of a hero of this level does, about. Measured with npm run sim's heroes (shop gear of the tier,
-- their three hardest skills and plain blows in turn): 450 at level 5, 1,070 at 10, 2,600 at 20, 14,600 at 40, 60,000 at 70.
create or replace function public.boss_strike(p_level int) returns numeric
 language sql immutable
as $f$ select 500 + 1.46 * power(greatest(1, coalesce(p_level, 1))::numeric, 2.5) $f$;
revoke all on function public.boss_strike(int) from public, anon, authenticated;

alter table public.boss_damage add column if not exists last_at timestamptz;
alter table public.world_boss add column if not exists fitted_at timestamptz not null default now();
do $$ begin
  if exists (select 1 from public.boss_damage where last_at is null) then
    alter table public.boss_damage disable trigger rt_boss;
    update public.boss_damage d set last_at = case when d.generation = w.g then coalesce(c.last_boss_hit, now()) else now() - interval '30 days' end
      from public.characters c, (select max(generation) g from public.world_boss) w where c.id = d.character_id and d.last_at is null;
    alter table public.boss_damage enable trigger rt_boss;
  end if;
end $$;
alter table public.boss_damage alter column last_at set default now();

-- The health he wakes with: 30 strikes (15 minutes) of everybody who struck in the last three days, or as many as they really
-- struck. At least 30 of the strongest of them, and never less than the 6,000 of his first day.
create or replace function public.boss_health() returns bigint
 language sql stable security definer set search_path to 'public'
as $f$
  select greatest(6000, coalesce(max(s.one) * 30, 0), coalesce(sum(s.one * least(30, s.hits)), 0))::bigint
    from (select public.boss_strike(c.level) as one, sum(d.hits) as hits
            from public.boss_damage d join public.characters c on c.id = d.character_id
           where d.last_at > now() - interval '3 days' group by c.id, c.level) s
$f$;
revoke all on function public.boss_health() from public, anon, authenticated;

-- What a hero gets for a share of him (0 to 1): never less than before, and from about level 17 on up to ten fights with a
-- monster of the hero's own level (12 x level + 6 XP and 1.5 x level + 2 gold each); one strike is worth one fight.
create or replace function public.boss_pay(p_level int, p_share numeric, out xp int, out gold int)
 language sql immutable
as $f$
  select greatest(40 + round(p_share * 2000), round((12 * p_level + 6) * (1 + 9 * p_share)))::int,
         greatest(20 + round(p_share * 800), round((1.5 * p_level + 2) * (1 + 9 * p_share)))::int
$f$;
revoke all on function public.boss_pay(int, numeric) from public, anon, authenticated;

-- The piece he leaves: to level 9 one of his own three, later a rare find of the hunting grounds of the hero's level.
create or replace function public.boss_drop(p_hero uuid) returns bigint
 language plpgsql security definer set search_path to 'public'
as $f$
declare lv int := (select level from public.characters where id = p_hero); it text; inv_id bigint;
begin
  if lv >= 10 then
    select t.id into it from public.item_templates t
     where t.rarity = 'rare' and t.min_level between lv - 5 and lv and public.gear_kind(t.slot) in ('weapon', 'armor', 'jewel')
       and exists (select 1 from public.zone_loot l where l.item_id = t.id) order by public.rnd() limit 1;
  end if;
  if it is not null then return public.roll_item(p_hero, it); end if;
  select id into it from public.item_templates where id in ('briar_crown', 'kingsthorn_blade', 'heartwood_charm') order by public.rnd() limit 1;
  insert into public.inventory (character_id, item_id) values (p_hero, it) returning id into inv_id;
  return inv_id;
end $f$;
revoke all on function public.boss_drop(uuid) from public, anon, authenticated;

-- A king that woke for a crowd which has gone home: once a day the next strike finds him as weak as those who are left can bear.
create or replace function public.boss_refit() returns void
 language plpgsql security definer set search_path to 'public'
as $f$
declare w public.world_boss; want bigint;
begin
  select * into w from public.world_boss where id = 1 for update;
  if w.id is null or w.fitted_at > now() - interval '1 day' then return; end if;
  want := public.boss_health();
  update public.world_boss set fitted_at = now(),
         max_hp = case when want < w.max_hp then want else w.max_hp end,
         hp = case when want < w.max_hp then greatest(1, ceil(w.hp::numeric * want / w.max_hp))::bigint else w.hp end
   where id = 1;
end $f$;
revoke all on function public.boss_refit() from public, anon, authenticated;

select pg_temp.patch('public.attack_boss(text)', $a$  select * into b from public.world_boss where id = 1 for update;$a$,
  $b$  perform public.boss_refit();   /* v0400 */
  select * into b from public.world_boss where id = 1 for update;$b$);
select pg_temp.patch('public.attack_boss(text)', $a$  insert into public.boss_damage (generation, character_id, name, damage, hits)
  values (b.generation, c.id, c.name, dmg, 1)
  on conflict (generation, character_id)
  do update set damage = boss_damage.damage + excluded.damage, hits = boss_damage.hits + 1;$a$,
  $b$  insert into public.boss_damage (generation, character_id, name, damage, hits, last_at)
  values (b.generation, c.id, c.name, dmg, 1, now())
  on conflict (generation, character_id)
  do update set damage = boss_damage.damage + excluded.damage, hits = boss_damage.hits + 1, last_at = now();$b$);
select pg_temp.patch('public.attack_boss(text)', $a$share numeric; xp_r int; gold_r int; top uuid; drop_item text;$a$,
  $b$share numeric; xp_r int; gold_r int; top uuid; drop_item bigint; dealt numeric; fresh bigint;$b$);
select pg_temp.patch('public.attack_boss(text)', $a$    for r in select * from public.boss_damage where generation = b.generation order by character_id loop
      share := least(1, r.damage::numeric / b.max_hp);
      xp_r := 40 + round(share * 2000)::int;
      gold_r := 20 + round(share * 800)::int;$a$,
  $b$    select greatest(b.max_hp, sum(damage)) into dealt from public.boss_damage where generation = b.generation;
    for r in select * from public.boss_damage where generation = b.generation order by character_id loop
      share := least(1, r.damage::numeric / dealt);
      select p.xp, p.gold into xp_r, gold_r from public.characters h cross join lateral public.boss_pay(h.level, share) p where h.id = r.character_id;   /* v0400 */$b$);
select pg_temp.patch('public.attack_boss(text)', $a$        select id into drop_item from public.item_templates
         where id in ('briar_crown','kingsthorn_blade','heartwood_charm') order by public.rnd() limit 1;
        insert into public.inventory (character_id, item_id) values (r.character_id, drop_item);
        perform public.write_log(r.character_id, 'loot', 'Loot from the Briar King: '
          || (select name from public.item_templates where id = drop_item) || '!');$a$,
  $b$        drop_item := public.boss_drop(r.character_id);   /* v0400 */
        perform public.write_log(r.character_id, 'boss', 'Loot from the Briar King: '
          || (select t.name from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = drop_item) || '!');$b$);
select pg_temp.patch('public.attack_boss(text)', $a$It will regrow stronger.$a$, $b$Its roots are stirring again.$b$);
select pg_temp.patch('public.attack_boss(text)', $a$    update public.world_boss w
       set generation = w.generation + 1,
           max_hp = round(w.max_hp * 1.15),
           hp = round(w.max_hp * 1.15),
           spawned_at = now()$a$,
  $b$    fresh := public.boss_health();
    update public.world_boss w
       set generation = w.generation + 1,
           max_hp = fresh,
           hp = fresh,
           spawned_at = now(), fitted_at = now()$b$);
-- The king who stands there now
update public.world_boss set fitted_at = now() - interval '2 days' where id = 1 and max_hp > 6000;
do $$ begin perform public.boss_refit(); end $$;

-- ------------------------------------------------------------------------------------------------
-- 5b. While you were away, and 8a. who played on which day
-- ------------------------------------------------------------------------------------------------

-- One row for each hero: when the player was last here, and the last time they came back after an hour or more.
create table if not exists public.hero_visits (
  character_id uuid primary key references public.characters(id) on delete cascade,
  last_at timestamptz not null default now(),
  away_from timestamptz,
  back_at timestamptz
);
alter table public.hero_visits enable row level security;     -- no policy: only the functions below
revoke all on public.hero_visits from public, anon, authenticated;
-- One row for each hero and day (UTC) they played. Nothing about the person: no address, no device. Kept for 180 days.
create table if not exists public.hero_days (
  day date not null,
  character_id uuid not null references public.characters(id) on delete cascade,
  level int not null,
  primary key (day, character_id)
);
create index if not exists hero_days_hero on public.hero_days (character_id, day);
alter table public.hero_days enable row level security;
revoke all on public.hero_days from public, anon, authenticated;

insert into public.hero_visits (character_id, last_at) select id, seen_at from public.characters where seen_at is not null on conflict do nothing;
insert into public.hero_days (day, character_id, level)
  select (c.seen_at at time zone 'utc')::date, c.id, c.level from public.characters c
   where c.seen_at is not null and not exists (select 1 from public.lab_bots b where b.character_id = c.id) on conflict do nothing;

-- Every sync asks; it writes once in ten minutes.
create or replace function public.hero_visit(p_hero uuid) returns void
 language plpgsql security definer set search_path to 'public'
as $f$
declare l timestamptz := (select v.last_at from public.hero_visits v where v.character_id = p_hero);
begin
  if l > now() - interval '10 minutes' then return; end if;
  insert into public.hero_visits as v (character_id, last_at) values (p_hero, now())
    on conflict (character_id) do update set last_at = now(),
      away_from = case when v.last_at < now() - interval '1 hour' then v.last_at else v.away_from end,
      back_at = case when v.last_at < now() - interval '1 hour' then now() else v.back_at end;
  insert into public.hero_days (day, character_id, level)
    select (now() at time zone 'utc')::date, c.id, c.level from public.characters c
     where c.id = p_hero and not exists (select 1 from public.lab_bots b where b.character_id = c.id) on conflict do nothing;
end $f$;
revoke all on function public.hero_visit(uuid) from public, anon, authenticated;
select pg_temp.patch('public.sync()', $a$      if cid is not null then perform public.ship_settle_hero(cid); end if;$a$,
  $b$      if cid is not null then perform public.hero_visit(cid); end if;   /* v0400 */
      if cid is not null then perform public.ship_settle_hero(cid); end if;$b$);

-- What happened since the hero was here last; null when they were not away for an hour, or have been back for a while.
create or replace function public.while_away() returns jsonb
 language plpgsql stable security definer set search_path to 'public'
as $f$
declare c public.characters := public.my_character(); v public.hero_visits; g uuid;
begin
  if c.id is null then return null; end if;
  select * into v from public.hero_visits where character_id = c.id;
  if v.away_from is null or v.back_at < now() - interval '15 minutes' then return null; end if;
  select m.guild_id into g from public.guild_members m where m.character_id = c.id;
  return jsonb_build_object(
    'since', v.away_from, 'back', v.back_at,
    'news', coalesce((select jsonb_agg(to_jsonb(x) order by x.id desc) from (
        select l.id, l.kind, l.body, l.created_at from public.adventure_log l
         where l.character_id = c.id and l.created_at > v.away_from and l.kind not in ('win', 'loss', 'loot') order by l.id desc limit 20) x), '[]'::jsonb),
    'guild', coalesce((select jsonb_agg(to_jsonb(x) order by x.id desc) from (
        select t.id, t.body, t.created_at from public.guild_chat t
         where t.guild_id = g and t.kind = 'system' and t.created_at > v.away_from order by t.id desc limit 5) x), '[]'::jsonb),
    'letters', (select count(*) from public.mail m where m.to_id = c.id and not m.hidden_to and m.read_at is null and m.arrives_at between v.away_from and now()),
    'quests', (select count(*) from public.character_quests q where q.character_id = c.id and q.status = 'ready'),
    'loan', (select jsonb_build_object('due', a.loan_due, 'owed', public.bank_owed(a), 'late', a.late is not null) from public.bank_accounts a
              where a.owner_id = c.id and (a.late is not null or a.loan_due < now() + interval '2 days')),
    'sieges', coalesce((select jsonb_agg(jsonb_build_object('land', r.name, 'starts_at', s.starts_at, 'mine', s.attacker = g) order by s.starts_at)
        from public.sieges s join public.regions r on r.id = s.region
       where g is not null and s.status = 'pending' and (s.attacker = g or s.defender_ref = g::text)), '[]'::jsonb));
end $f$;
revoke all on function public.while_away() from public, anon;
grant execute on function public.while_away() to authenticated;
insert into public.play_rules (fn, kind) values ('while_away', 'read') on conflict do nothing;

-- ------------------------------------------------------------------------------------------------
-- 6. A call for help
-- ------------------------------------------------------------------------------------------------

-- Party, guild and friends of a hero, without anybody who blocked or was blocked.
create or replace function public.help_circle(p_hero uuid) returns table (hero uuid)
 language sql stable security definer set search_path to 'public'
as $f$
  select x.id from (
    select o.character_id from public.party_members me join public.party_members o on o.party_id = me.party_id where me.character_id = p_hero
    union select o.character_id from public.guild_members me join public.guild_members o on o.guild_id = me.guild_id where me.character_id = p_hero
    union select f.friend from public.friends f where f.owner = p_hero) x(id)
   where x.id <> p_hero and not exists (select 1 from public.hero_blocks b where (b.owner = x.id and b.blocked = p_hero) or (b.owner = p_hero and b.blocked = x.id))
$f$;
revoke all on function public.help_circle(uuid) from public, anon, authenticated;

-- Nudges everybody of the circle who is in the game, at most once a minute for one hero, and leaves a line in the party's chat.
create or replace function public.help_send(p_hero uuid, p_fight bigint) returns void
 language plpgsql security definer set search_path to 'public'
as $f$
declare g public.party_fights; pid bigint := public.party_of(p_hero); r record;
begin
  if exists (select 1 from public.party_fights x where x.called_by = p_hero and x.id <> p_fight and x.created_at > now() - interval '1 minute') then return; end if;
  select * into g from public.party_fights where id = p_fight;
  if pid is not null and (select count(*) from public.party_members m where m.party_id = pid) > 1 then
    perform public.party_chat_note(pid, format('%s calls for help against %s (level %s) at %s.', (select c.name from public.characters c where c.id = p_hero),
      g.monster_name, g.monster_level, (select z.name from public.zones z where z.id = g.zone_id)));
  end if;
  for r in select h.hero from public.help_circle(p_hero) h join public.characters o on o.id = h.hero where o.seen_at > now() - public.nearby_window() loop
    perform public.poke(r.hero, 'help');
  end loop;
end $f$;
revoke all on function public.help_send(uuid, bigint) from public, anon, authenticated;

select pg_temp.patch('public.call_for_help()', $a$     where id = g.id;
    return public.battle_json($a$, $b$     where id = g.id;
    if not g.open_help then perform public.help_send(c.id, g.id); end if;   /* v0400 */
    return public.battle_json($b$);
select pg_temp.patch('public.call_for_help()', $a$  update public.battles set group_id = g.id, distance = 0, log = g.log where id = b.id;$a$,
  $b$  update public.battles set group_id = g.id, distance = 0, log = g.log where id = b.id;
  perform public.help_send(c.id, g.id);   /* v0400 */$b$);

-- The open calls of the hero's circle, wherever they are. Joining asks for what it always did: standing at that place.
create or replace function public.help_far() returns jsonb
 language plpgsql stable security definer set search_path to 'public'
as $f$
declare c public.characters := public.my_character();
begin
  if c.id is null then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'by', o.name, 'monster', g.monster_name, 'level', g.monster_level, 'kind', g.kind,
      'zone', g.zone_id, 'here', g.zone_id = c.location, 'n', b.n) order by g.zone_id = c.location desc, g.id desc)
    from public.party_fights g join public.characters o on o.id = g.called_by
    cross join lateral (select count(*) n, bool_or(x.character_id = c.id) mine from public.battles x where x.group_id = g.id and x.status = 'active') b
   where g.status = 'active' and g.open_help and b.n > 0 and not b.mine and g.created_at > now() - interval '1 hour'
     and g.called_by in (select h.hero from public.help_circle(c.id) h)), '[]'::jsonb);
end $f$;
revoke all on function public.help_far() from public, anon;
grant execute on function public.help_far() to authenticated;
insert into public.play_rules (fn, kind) values ('help_far', 'read') on conflict do nothing;

-- ------------------------------------------------------------------------------------------------
-- 7. Forests of Worldthorn
-- ------------------------------------------------------------------------------------------------

-- Mines, herbs and waters of tier 15 were there, a forest was not: its wood came only out of deep hoards.
insert into public.zones (id, name, description, region, min_level, hunt_seconds, sort, gather, gather_tier, roam, site)
select 'g_forest_' || r.id, v.name || ' Timberwood', 'Tall timber, good for planks and hafts. Bring a woodaxe.', r.id, m.min_level, m.hunt_seconds, v.sort, 'forest', 15, m.roam, 'wild'
  from (values ('cl_elder_first_wilds', 'Elder First Wilds', 299001), ('cl_mother_first_wilds', 'Mother First Wilds', 299002), ('cl_rootpulse', 'Rootpulse', 299003)) v(id, name, sort)
  join public.regions r on r.id = v.id join public.zones m on m.id = 'g_mine_' || r.id
on conflict (id) do nothing;
insert into public.zone_paths (a, b, seconds)
select p.a, replace(p.b, 'g_mine_', 'g_forest_'), p.seconds from public.zone_paths p
 where p.b in ('g_mine_cl_elder_first_wilds', 'g_mine_cl_mother_first_wilds', 'g_mine_cl_rootpulse') on conflict do nothing;
insert into public.place_spots (key, region, dx, dy) values   -- npx tsx scripts/placegen.ts --rows
('g_forest_cl_elder_first_wilds', 'cl_elder_first_wilds', -0.255, -0.541),
('g_forest_cl_mother_first_wilds', 'cl_mother_first_wilds', -0.555, -0.216),
('g_forest_cl_rootpulse', 'cl_rootpulse', 0.037, 0.291)
on conflict (key) do nothing;

-- ------------------------------------------------------------------------------------------------
-- 8b. The world once a day, and what the admin panel shows
-- ------------------------------------------------------------------------------------------------

create table if not exists public.world_days (
  day date primary key,
  heroes int not null, active int not null, new int not null,
  gold_purse bigint not null, gold_bank bigint not null, gold_guild bigint not null, gold_other bigint not null,
  sales int not null, sales_gold bigint not null, listings int not null,
  noted_at timestamptz not null default now()
);
alter table public.world_days enable row level security;
revoke all on public.world_days from public, anon, authenticated;

-- A part of the minute: writes yesterday down when it is not there yet (days are UTC; the gold is what is there at that moment).
create or replace function public.world_day_note() returns boolean
 language plpgsql security definer set search_path to 'public'
as $f$
declare d date := (now() at time zone 'utc')::date - 1; a timestamptz := d::timestamp at time zone 'utc'; z timestamptz := (d + 1)::timestamp at time zone 'utc';
begin
  if exists (select 1 from public.world_days where day = d) then return false; end if;
  insert into public.world_days (day, heroes, active, new, gold_purse, gold_bank, gold_guild, gold_other, sales, sales_gold, listings)
  select d, count(*), (select count(*) from public.hero_days h where h.day = d), count(*) filter (where c.created_at >= a and c.created_at < z), coalesce(sum(c.gold), 0),
         (select coalesce(sum(gold), 0) from public.bank_accounts) + (select coalesce(sum(amount), 0) from public.bank_deposits),
         (select coalesce(sum(treasury), 0) from public.guilds) + (select coalesce(sum(treasury), 0) from public.crowns),
         (select coalesce(sum(gold), 0) from public.mail where collected_at is null) + (select coalesce(sum(till), 0) from public.home_shops),
         (select count(*) from public.auction_listings where status = 'sold' and closed_at >= a and closed_at < z)
           + (select count(*) from public.resource_listings where status = 'sold' and closed_at >= a and closed_at < z),
         (select coalesce(sum(price), 0) from public.auction_listings where status = 'sold' and closed_at >= a and closed_at < z)
           + (select coalesce(sum(qty_start::bigint * unit_price), 0) from public.resource_listings where status = 'sold' and closed_at >= a and closed_at < z),
         (select count(*) from public.auction_listings where status = 'open') + (select count(*) from public.resource_listings where status = 'open')
    from public.characters c where not exists (select 1 from public.lab_bots b where b.character_id = c.id)
  on conflict (day) do nothing;
  delete from public.hero_days where day < d - 180;
  return true;
end $f$;
revoke all on function public.world_day_note() from public, anon, authenticated;
select pg_temp.patch('public.tick_parts()', $a$['sweep', 'select public.minute_sweep()']$a$, $b$['days', 'select public.world_day_note()'], ['sweep', 'select public.minute_sweep()']$b$);

-- Return: of the heroes made in a week (and old enough), how many were seen again at least 1, 7 and 30 days after their first day.
create or replace function public.admin_stats() returns jsonb
 language plpgsql stable security definer set search_path to 'public'
as $f$
declare t date := (now() at time zone 'utc')::date;
begin
  perform public.admin_check();
  return (with h as materialized (
      select c.id, c.level, c.class, c.side, (c.created_at at time zone 'utc')::date as born,
             greatest((c.seen_at at time zone 'utc')::date, (select max(d.day) from public.hero_days d where d.character_id = c.id)) as last
        from public.characters c where not exists (select 1 from public.lab_bots b where b.character_id = c.id))
    select jsonb_build_object(
      'weeks', (select coalesce(jsonb_agg(to_jsonb(x) order by x.week desc), '[]'::jsonb) from (
          select date_trunc('week', born)::date as week, count(*) as heroes,
                 count(*) filter (where born <= t - 1) as of1, count(*) filter (where born <= t - 1 and last >= born + 1) as d1,
                 count(*) filter (where born <= t - 7) as of7, count(*) filter (where born <= t - 7 and last >= born + 7) as d7,
                 count(*) filter (where born <= t - 30) as of30, count(*) filter (where born <= t - 30 and last >= born + 30) as d30
            from h group by 1 order by 1 desc limit 12) x),
      'heroes', (select count(*) from h), 'sailed', (select count(*) from h where side is not null), 'classless', (select count(*) from h where class is null),
      'story', (select coalesce(jsonb_agg(to_jsonb(x) order by x.sort, x.id), '[]'::jsonb) from (
          select q.id, q.title, q.sort, count(cq.quest_id) as taken, count(*) filter (where cq.times_done > 0) as done
            from public.quests q left join (public.character_quests cq join h on h.id = cq.character_id) on cq.quest_id = q.id
           where q.id like 'story\_%' group by q.id, q.title, q.sort) x),
      'steward', (select coalesce(jsonb_agg(to_jsonb(x) order by x.n), '[]'::jsonb) from (
          select substring(cq.quest_id from '_(\d+)$')::int as n, count(*) as taken, count(*) filter (where cq.times_done > 0) as done
            from public.character_quests cq join h on h.id = cq.character_id where cq.quest_id ~ '^first_.*_\d+$' group by 1) x),
      'levels', (select coalesce(jsonb_agg(to_jsonb(x) order by x.lo), '[]'::jsonb) from (
          select case when level >= 70 then 70 when level < 5 then 1 else level / 5 * 5 end as lo, count(*) as n, count(*) filter (where last >= t - 7) as active from h group by 1) x),
      'classes', (select coalesce(jsonb_agg(to_jsonb(x) order by x.n desc, x.class), '[]'::jsonb) from (
          select coalesce(class, '') as class, count(*) as n, count(*) filter (where last >= t - 7) as active from h group by 1) x),
      'gone', (select coalesce(jsonb_agg(to_jsonb(x) order by x.n desc, x.id), '[]'::jsonb) from (
          select l.quest_id as id, l.title, count(*) as n from h cross join lateral (
              select cq.quest_id, q.title from public.character_quests cq join public.quests q on q.id = cq.quest_id
               where cq.character_id = h.id order by greatest(cq.accepted_at, cq.claimed_at) desc limit 1) l
           where h.last < t - 7 group by 1, 2 order by 3 desc limit 10) x),
      'days', (select coalesce(jsonb_agg(to_jsonb(x) order by x.day desc), '[]'::jsonb) from (
          select w.day, w.heroes, w.active, w.new, w.gold_purse, w.gold_bank, w.gold_guild, w.gold_other, w.sales, w.sales_gold, w.listings
            from public.world_days w order by w.day desc limit 60) x)));
end $f$;
revoke all on function public.admin_stats() from public, anon;
grant execute on function public.admin_stats() to authenticated;

-- There are 34 cities, and no ship goes back to Hearthmoor.
select pg_temp.patch('public.city_require(text, text)', 'You need to be in a city for that. Travel to Hearthmoor first', 'You need to be in a city for that. Travel to one first');
select pg_temp.patch(p.oid::regprocedure, 'You need to be in a city for that. Travel to Hearthmoor first', 'You need to be in a city for that. Travel to one first')
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'craft_require';

-- ---- Ukrainian (written by scripts/l10n0308/gen.mjs) ----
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

-- Interface, patch notes and journal lines (114)
with t(k, uk, src) as (values
  ('If you think this is a mistake, write to the admins on', 'Якщо ви вважаєте, що це помилка, напишіть адміністраторам у', 'If you think this is a mistake, write to the admins on'),
  ('Discord', 'Discord', 'Discord'),
  ('Use "Forgot your password?" on the login screen to get a reset link by email. If no email arrives, ask an admin in chat or on', 'Натисніть «Забули пароль?» на екрані входу, щоб отримати поштою посилання для зміни пароля. Якщо лист не приходить, зверніться до адміністратора в чаті або в', 'Use "Forgot your password?" on the login screen to get a reset link by email. If no email arrives, ask an admin in chat or on'),
  (': they can set a new password for your hero.', ': він може задати вашому героєві новий пароль.', ': they can set a new password for your hero.'),
  ('No email arriving? Ask an admin in chat or on', 'Лист не приходить? Зверніться до адміністратора в чаті або в', 'No email arriving? Ask an admin in chat or on'),
  ('Questions or trouble? We are on', 'Питання чи негаразди? Ми є в', 'Questions or trouble? We are on'),
  ('💬 Help and ideas: Discord', '💬 Допомога й ідеї: Discord', '💬 Help and ideas: Discord'),
  ('Numbers', 'Цифри', 'Numbers'),
  ('Who comes back', 'Хто повертається', 'Who comes back'),
  ('Of the heroes made in a week, how many were seen again at least 1, 7 or 30 days after their first day. A share counts only heroes who are old enough for it. Heroes of the test lab are left out everywhere on this page.', 'Скільки героїв, створених за тиждень, з''явилися знову щонайменше через 1, 7 чи 30 днів після першого дня. Частка враховує лише героїв, для яких цей строк уже минув. Героїв випробувальної лабораторії на цій сторінці ніде не враховано.', 'Of the heroes made in a week, how many were seen again at least 1, 7 or 30 days after their first day. A share counts only heroes who are old enough for it. Heroes of the test lab are left out everywhere on this page.'),
  ('Heroes: {0} · across the sea: {1} · without a class: {2}', 'Героїв: {0} · за морем: {1} · без класу: {2}', 'Heroes: {0} · across the sea: {1} · without a class: {2}'),
  ('Week of', 'Тиждень від', 'Week of'),
  ('Day 1', 'День 1', 'Day 1'),
  ('Day 7', 'День 7', 'Day 7'),
  ('Day 30', 'День 30', 'Day 30'),
  ('How far the story goes', 'Як далеко доходять в історії', 'How far the story goes'),
  ('Heroes who finished a quest / heroes who took it. The bar is the share of all heroes who finished it.', 'Герої, які завершили завдання, і герої, які його взяли. Смуга показує, яка частка всіх героїв його завершила.', 'Heroes who finished a quest / heroes who took it. The bar is the share of all heroes who finished it.'),
  ('The steward''s quests', 'Завдання намісника', 'The steward''s quests'),
  ('The last quest of heroes who have been gone for a week', 'Останнє завдання героїв, яких немає вже тиждень', 'The last quest of heroes who have been gone for a week'),
  ('All heroes, and in brackets those seen in the last 7 days.', 'Усі герої, а в дужках ті, кого бачили за останні 7 днів.', 'All heroes, and in brackets those seen in the last 7 days.'),
  ('The world day by day', 'Світ день за днем', 'The world day by day'),
  ('Written once a day for the day before (UTC). Gold is what was there at that moment: in purses, in the bank, with guilds and kingdoms, and in letters and tills.', 'Записується раз на день за попередній день (UTC). Золото показано на мить запису: у гаманцях, у банку, у гільдій і королівств, у листах і касах.', 'Written once a day for the day before (UTC). Gold is what was there at that moment: in purses, in the bank, with guilds and kingdoms, and in letters and tills.'),
  ('Played', 'Грали', 'Played'),
  ('Purses', 'Гаманці', 'Purses'),
  ('Sales', 'Продажі', 'Sales'),
  ('For gold', 'На суму', 'For gold'),
  ('The first line comes with the next day.', 'Перший рядок з''явиться наступного дня.', 'The first line comes with the next day.'),
  ('While you were away', 'Поки вас не було', 'While you were away'),
  ('You were gone for {0}.', 'Вас не було {0}.', 'You were gone for {0}.'),
  ('Your loan is overdue: you owe {0} gold.', 'Вашу позику прострочено: ви винні {0} золота.', 'Your loan is overdue: you owe {0} gold.'),
  ('Your loan of {0} gold is due soon.', 'Скоро строк повернути позику: {0} золота.', 'Your loan of {0} gold is due soon.'),
  ('Your guild attacks {0}: {1}', 'Ваша гільдія нападає, земля «{0}»: {1}', 'Your guild attacks {0}: {1}'),
  ('Your guild''s land {0} will be attacked: {1}', 'На землю вашої гільдії «{0}» нападуть: {1}', 'Your guild''s land {0} will be attacked: {1}'),
  ('Your guild', 'Ваша гільдія', 'Your guild'),
  ('✉ New letters: {0}', '✉ Нові листи: {0}', '✉ New letters: {0}'),
  ('📜 Quests to hand in: {0}', '📜 Завдання, які можна здати: {0}', '📜 Quests to hand in: {0}'),
  ('🆘 {0} calls for help', '🆘 {0} кличе на допомогу', '🆘 {0} calls for help'),
  ('🚶 Take me there · {0}', '🚶 Відвести мене туди · {0}', '🚶 Take me there · {0}'),
  ('You call for help. Your party, your guild and your friends hear it, and heroes in this area can join you.', 'Ви кличете на допомогу. Вас чують ваш загін, гільдія та друзі, а герої в цій місцевості можуть до вас приєднатися.', 'You call for help. Your party, your guild and your friends hear it, and heroes in this area can join you.'),
  ('{0} calls for help against {1} (level {2}) at {3}.', '{0} кличе на допомогу. Ворог: {1} (рівень {2}), місце: {3}.', '{0} calls for help against {1} (level {2}) at {3}.'),
  ('The heart of the thorns. Every hero in Thornvale strikes the same king. When it falls, everyone who drew blood shares the spoils. It wakes again with health for those who struck it lately.', 'Серце терну. Усі герої Thornvale б''ють того самого короля. Коли він падає, здобич ділять усі, хто пустив йому кров. Прокидається він знову зі здоров''ям, розрахованим на тих, хто бив його останнім часом.', 'The heart of the thorns. Every hero in Thornvale strikes the same king. When it falls, everyone who drew blood shares the spoils. It wakes again with health for those who struck it lately.'),
  ('{0} landed the final blow on the {1}! Its roots are stirring again.', '{0} завдає останнього удару! Повалено ворога: {1}. Його коріння вже знову ворушиться.', '{0} landed the final blow on the {1}! Its roots are stirring again.'),
  ('The tasks you had not finished on Hearthmoor Isle stay behind.', 'Завдання, яких ви не завершили на острові Гартмур, лишаються позаду.', 'The tasks you had not finished on Hearthmoor Isle stay behind.'),
  (' in any city that has one', ' у будь-якому місті, де він є', ' in any city that has one'),
  ('Give up {0}? It is finished: its reward would be lost.', 'Відмовитися від завдання «{0}»? Його вже виконано, і нагорода пропаде.', 'Give up {0}? It is finished: its reward would be lost.'),
  ('👑 Tasks of the court', '👑 Завдання двору', '👑 Tasks of the court'),
  ('{0} to take', 'можна взяти: {0}', '{0} to take'),
  ('Your finished quests are paid as you leave: {0}.', 'За виконані завдання вам заплатять, щойно ви відпливете: {0}.', 'Your finished quests are paid as you leave: {0}.'),
  ('These stay behind unfinished: {0}.', 'Ці лишаться незавершеними: {0}.', 'These stay behind unfinished: {0}.'),
  ('The steward''s tasks lead far into the land: about {0} on foot for all of them together. A horse makes it shorter.', 'Завдання намісника ведуть далеко вглиб краю: разом це близько {0} пішки. На коні буде швидше.', 'The steward''s tasks lead far into the land: about {0} on foot for all of them together. A horse makes it shorter.'),
  ('The steward''s tasks all lie close to the city.', 'Усі завдання намісника лежать поблизу міста.', 'The steward''s tasks all lie close to the city.'),
  ('Win {0} fights against monsters of level {1} or higher, anywhere', 'Виграйте боїв: {0}, з монстрами рівня {1} чи вище, будь-де', 'Win {0} fights against monsters of level {1} or higher, anywhere'),
  ('A trial of the class hall: every monster near your level counts.', 'Випробування зали класів: зараховується кожен монстр, близький до вашого рівня.', 'A trial of the class hall: every monster near your level counts.'),
  ('Clear a dungeon: {0}', 'Пройдіть підземелля: {0}', 'Clear a dungeon: {0}'),
  ('Level {0}, {1} floors. You have not beaten its last guardian yet. Take medicine, and company if you can.', 'Рівень {0}, поверхів: {1}. Його останнього вартового ви ще не здолали. Візьміть ліки, а як можете, то й товариство.', 'Level {0}, {1} floors. You have not beaten its last guardian yet. Take medicine, and company if you can.'),
  ('Look around here', 'Роззирнутися тут', 'Look around here'),
  ('The court', 'Двір', 'The court'),
  ('Take a task at the court', 'Візьміть завдання при дворі', 'Take a task at the court'),
  ('Today for example: {0}. The court pays in gold, experience and reputation.', 'Сьогодні, наприклад: {0}. Двір платить золотом, досвідом і репутацією.', 'Today for example: {0}. The court pays in gold, experience and reputation.'),
  ('Read the tasks', 'Прочитати завдання', 'Read the tasks'),
  ('Your place on the Thornweb appears once you join a class. Trainers stand in the class hall of Hearthmoor and in the cities of the mainland: pass the trial of one of them. Your passive points wait for you until then.', 'Ваше місце в Терновій Мережі з''явиться, коли ви приєднаєтеся до класу. Наставники є в залі класів Гартмура й у містах материка: пройдіть випробування одного з них. Ваші пасивні очки чекатимуть на вас.', 'Your place on the Thornweb appears once you join a class. Trainers stand in the class hall of Hearthmoor and in the cities of the mainland: pass the trial of one of them. Your passive points wait for you until then.'),
  ('Tricks of the open road that only heroes without a class can use. Taking a class later clears them and gives their skill points back. A class trainer can start you on a class, in Hearthmoor or in a city of the mainland.', 'Хитрощі великої дороги, доступні лише героям без класу. Якщо пізніше взяти клас, вони зникнуть, а їхні очки вмінь повернуться. Почати шлях класу можна в наставника: у Гартмурі або в місті на материку.', 'Tricks of the open road that only heroes without a class can use. Taking a class later clears them and gives their skill points back. A class trainer can start you on a class, in Hearthmoor or in a city of the mainland.'),
  ('Ask before selling a rare, upgraded or enchanted item', 'Питати перед продажем рідкісного, покращеного чи зачарованого предмета', 'Ask before selling a rare, upgraded or enchanted item'),
  ('Apothecary (any city), or brew them at the Herb Garden (Alchemy)', 'Аптека (у будь-якому місті), або зваріть їх у Трав''яному саду (Алхімія)', 'Apothecary (any city), or brew them at the Herb Garden (Alchemy)'),
  ('Junk Dealer (Shops district of any city)', 'Лахмітник (квартал крамниць будь-якого міста)', 'Junk Dealer (Shops district of any city)'),
  ('Tavern (any city)', 'Шинок (у будь-якому місті)', 'Tavern (any city)'),
  ('You can close the game at any time. When you come back, a window tells you what happened meanwhile. The Journal keeps the last 50 fights and finds, and the last 50 news of every other kind.', 'Гру можна закрити будь-коли. Коли ви повернетеся, вікно розповість, що сталося за цей час. Журнал зберігає останні 50 боїв і знахідок та останні 50 усіх інших новин.', 'You can close the game at any time. When you come back, a window tells you what happened meanwhile. The Journal keeps the last 50 fights and finds, and the last 50 news of every other kind.'),
  ('Every hero starts <strong>classless</strong>. From level 1 a trainer in the <strong>Class Masters</strong> district of any city gives an initiation quest; finish it to join the class. Tap a class for its subclasses, mechanics and specializations.', 'Кожен герой починає <strong>без класу</strong>. Уже з 1 рівня наставник у кварталі <strong>майстрів класів</strong> будь-якого міста дає завдання посвяти; виконайте його, щоб приєднатися до класу. Натисніть на клас, щоб побачити його підкласи, механіку й спеціалізації.', 'Every hero starts <strong>classless</strong>. From level 1 a trainer in the <strong>Class Masters</strong> district of any city gives an initiation quest; finish it to join the class. Tap a class for its subclasses, mechanics and specializations.'),
  (', done in Mossy Hollow. The cities of the mainland have the same trainers, and guild cities can hire them: there a trial counts wins over any monster at most five levels below you, so you can take or change a class at any time.', ', його виконують у Моховій Улоговині. Такі самі наставники є в містах материка, а міста гільдій можуть їх найняти: там для випробування зараховують перемоги над будь-яким монстром, не більш як на п''ять рівнів нижчим за вас, тож узяти чи змінити клас можна будь-коли.', ', done in Mossy Hollow. The cities of the mainland have the same trainers, and guild cities can hire them: there a trial counts wins over any monster at most five levels below you, so you can take or change a class at any time.'),
  ('<strong>First days.</strong> In your capital, the <strong>Steward''s hall</strong> gives quests only to your side. There are fifteen, up to level 30. The first four are for your first days: read the war board, use the mailbox, clear the threat at the gate and look at the land next door.', '<strong>Перші дні.</strong> У вашій столиці <strong>зала намісника</strong> дає завдання лише вашій стороні. Їх п''ятнадцять, до 30 рівня. Перші чотири на ваші перші дні: прочитати дошку війни, скористатися поштою, усунути загрозу біля брами й оглянути сусідню землю.', '<strong>First days.</strong> In your capital, the <strong>Steward''s hall</strong> gives quests only to your side. There are fifteen, up to level 30. The first four are for your first days: read the war board, use the mailbox, clear the threat at the gate and look at the land next door.'),
  ('The <strong>Hall of Masters</strong> in every city sells lasting training. It has two wings, each a district of its own on the city map: <strong>Class Masters</strong> and <strong>Profession Masters</strong>. Walk to a Master, pick a lesson and pay: every lesson has ranks, each rank costs gold (the price grows 1.8 times per rank) and needs a level.', '<strong>Зала майстрів</strong> у кожному місті продає навчання, яке лишається з вами назавжди. Вона має два крила, кожне є окремим кварталом на карті міста: <strong>майстри класів</strong> і <strong>майстри професій</strong>. Підійдіть до майстра, оберіть урок і заплатіть: кожен урок має ранги, кожен ранг коштує золота (ціна щоразу зростає в 1,8 раза) і потребує рівня.', 'The <strong>Hall of Masters</strong> in every city sells lasting training. It has two wings, each a district of its own on the city map: <strong>Class Masters</strong> and <strong>Profession Masters</strong>. Walk to a Master, pick a lesson and pay: every lesson has ranks, each rank costs gold (the price grows 1.8 times per rank) and needs a level.'),
  ('Anyone can <strong>hire companions</strong> at a 🍺 <strong>tavern</strong>: one stands in the square of every city, and guilds can build their own.', 'Кожен може <strong>найняти супутників</strong> у 🍺 <strong>шинку</strong>: він стоїть на площі кожного міста, а гільдії можуть збудувати власний.', 'Anyone can <strong>hire companions</strong> at a 🍺 <strong>tavern</strong>: one stands in the square of every city, and guilds can build their own.'),
  ('Every player fights the same boss. Open the Boss tab from <strong>level 3</strong>.', 'Усі гравці б''ються з тим самим босом. Вкладка боса відкривається з <strong>3 рівня</strong>.', 'Every player fights the same boss. Open the Boss tab from <strong>level 3</strong>.'),
  ('When it falls, everyone who hit it gets XP and gold for their share of the damage. The higher your level, the more a share is worth.', 'Коли він падає, кожен, хто його бив, отримує досвід і золото за свою частку шкоди. Що вищий ваш рівень, то більше варта частка.', 'When it falls, everyone who hit it gets XP and gold for their share of the damage. The higher your level, the more a share is worth.'),
  ('The top damage dealer always gets a', 'Хто завдав найбільше шкоди, завжди отримує', 'The top damage dealer always gets a'),
  ('rare', 'рідкісний', 'rare'),
  ('item, and everyone else has a 25% chance of one. From level 10 on it is a piece for your own level.', 'предмет, а решта має на нього шанс 25%. З 10 рівня це річ для вашого рівня.', 'item, and everyone else has a 25% chance of one. From level 10 on it is a piece for your own level.'),
  ('It wakes again with health for those who struck it in the last three days: many strong heroes meet a mightier king than a few new ones. When most of them stay away, it weakens day by day.', 'Він прокидається знову зі здоров''ям, розрахованим на тих, хто бив його за останні три дні: багатьох сильних героїв чекає могутніший король, ніж кількох новачків. Коли більшість перестає приходити, він день за днем слабшає.', 'It wakes again with health for those who struck it in the last three days: many strong heroes meet a mightier king than a few new ones. When most of them stay away, it weakens day by day.'),
  ('No party? Press 📣 <strong>Call for help</strong> in a fight and your party, your guild, your friends and the heroes in the same area hear it. Whoever stands where you fight can join (see World & travel, The map).', 'Немає загону? Натисніть у бою 📣 <strong>Покликати на допомогу</strong>, і вас почують ваш загін, гільдія, друзі та герої в тій самій місцевості. Приєднатися може кожен, хто стоїть там, де ви б''єтеся (див. «Світ і подорожі», Карта).', 'No party? Press 📣 <strong>Call for help</strong> in a fight and your party, your guild, your friends and the heroes in the same area hear it. Whoever stands where you fight can join (see World & travel, The map).'),
  ('The <strong>Shops</strong> district of every city has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems, lutes, quills and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.', 'Квартал <strong>крамниць</strong> кожного міста має чотири ятки зі спорядженням: Зброяр (також коси, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом, годинникові стрілки, заступи й тризуби), Бронник (із класовими головними уборами), Лучник (луки, арбалети й стріли) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми, лютні, пера й колоди карт), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.', 'The <strong>Shops</strong> district of every city has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents too), Armorer (with the class headgear), Fletcher (bows, crossbows and arrows) and the Curio shop (wands, staves, grimoires, totems, lutes, quills and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.'),
  ('<strong>The Moot''s end and first days</strong> (v0.20.8): the Hearth Moot quest ends with the Briarsworn assassin, a level 6 boss in Mossy Hollow (use Call for help if he is too strong). Story quests open as a short scene. In your capital (or Ashcross) the Steward''s hall gives quests only to your side. Every story page you have heard is kept in the <em>Chronicle</em> tab of this guide.', '<strong>Кінець Віча й перші дні</strong> (v0.20.8): завдання Вогнищевого Віча закінчується боєм з убивцею Терноприсяжних, босом 6 рівня в Моховій Улоговині (якщо він засильний, покличте на допомогу). Завдання історії відкриваються короткою сценою. У вашій столиці (або в Ешкроссі) зала намісника дає завдання лише вашій стороні. Кожна почута сторінка історії зберігається на вкладці <em>Хроніка</em> цього довідника.', '<strong>The Moot''s end and first days</strong> (v0.20.8): the Hearth Moot quest ends with the Briarsworn assassin, a level 6 boss in Mossy Hollow (use Call for help if he is too strong). Story quests open as a short scene. In your capital (or Ashcross) the Steward''s hall gives quests only to your side. Every story page you have heard is kept in the <em>Chronicle</em> tab of this guide.'),
  ('<strong>Call for help:</strong> in a manual fight, press 📣 <strong>Call for help</strong>. Heroes standing in the same area see your fight under <strong>Here now</strong> (a 🆘 count marks the tab) and can press <strong>Join fight</strong>, up to 20 heroes. Your party, your guild and your friends who are in the game get a card, wherever they are: it says where you fight and leads them there. It then plays like a party fight: each hero who joins adds 75% of the monster''s base HP (150% past the fourth), from 3 heroes it strikes twice a turn, the turn timer applies, and everyone who wins gets full XP and 75% of the gold, less with more than four heroes (see Party & PvP, Parties). No calls on road ambushes or settlement raids.', '<strong>Клич на допомогу:</strong> у ручному бою натисніть 📣 <strong>Покликати на допомогу</strong>. Герої, що стоять у тій самій місцевості, побачать ваш бій на вкладці <strong>Зараз тут</strong> (на ній з''явиться 🆘 з кількістю) і зможуть натиснути <strong>Приєднатися до бою</strong>, усього до 20 героїв. Ваш загін, гільдія та друзі, які зараз у грі, отримають картку, де б вони не були: вона каже, де ви б''єтеся, і веде туди. Далі це звичайний бій загону: кожен, хто приєднався, додає 75% базового здоров''я монстра (після четвертого 150%), від 3 героїв монстр б''є двічі за хід, діє таймер ходу, а кожен переможець отримує повний досвід і 75% золота, або менше, коли героїв більше чотирьох (див. «Загін і PvP», Загони). Під час засідок у дорозі й нападів на поселення кликати не можна.', '<strong>Call for help:</strong> in a manual fight, press 📣 <strong>Call for help</strong>. Heroes standing in the same area see your fight under <strong>Here now</strong> (a 🆘 count marks the tab) and can press <strong>Join fight</strong>, up to 20 heroes. Your party, your guild and your friends who are in the game get a card, wherever they are: it says where you fight and leads them there. It then plays like a party fight: each hero who joins adds 75% of the monster''s base HP (150% past the fourth), from 3 heroes it strikes twice a turn, the turn timer applies, and everyone who wins gets full XP and 75% of the gold, less with more than four heroes (see Party & PvP, Parties). No calls on road ambushes or settlement raids.'),
  ('Travel has two scales. The world is made of <strong>lands</strong>. The home continent holds levels 1 to 40: quiet around the capitals, harder toward the crater in the middle and toward the coasts. The islands and continents across the sea go on from there, up to level 100. Each land looks like what lives there: a volcano means fire monsters, so dress for it. Each land holds one or more <strong>places</strong>. The map is big: drag it to look around, zoom with ＋/－, the mouse wheel or two fingers, and press Whole map to see everything.', 'Подорожі мають два масштаби. Світ складається із <strong>земель</strong>. Рідний континент має рівні від 1 до 40: біля столиць спокійно, а що ближче до кратера посередині чи до узбережжя, то важче. Далі йдуть острови й континенти за морем, аж до 100 рівня. Кожна земля схожа на тих, хто в ній живе: вулкан означає вогняних монстрів, тож вдягайтеся відповідно. Кожна земля має одне або кілька <strong>місць</strong>. Карта велика: перетягуйте її, щоб роззирнутися, змінюйте масштаб кнопками ＋/－, коліщатком миші чи двома пальцями, а щоб побачити все, натисніть «Уся карта».', 'Travel has two scales. The world is made of <strong>lands</strong>. The home continent holds levels 1 to 40: quiet around the capitals, harder toward the crater in the middle and toward the coasts. The islands and continents across the sea go on from there, up to level 100. Each land looks like what lives there: a volcano means fire monsters, so dress for it. Each land holds one or more <strong>places</strong>. The map is big: drag it to look around, zoom with ＋/－, the mouse wheel or two fingers, and press Whole map to see everything.'),
  ('<strong>Horses</strong> (Stables in every city, worn in the Mount slot) make all travel faster: city walks, paths and long roads. A horse''s bonus is real speed: <strong>+400%</strong> means five times as fast, so a journey takes a fifth of the time. Hill Pony (level 5) +75%, Vale Cob (12) +150%, Fen Courser (20) +250%, Thornbred Charger (30) +400%. On the <strong>long roads between lands</strong> a horse counts <strong>five times</strong> its bonus: a road takes about 6 to 13 minutes on a Hill Pony, 3.5 to 7 on a Vale Cob, 2 to 4.5 on a Fen Courser and 1.5 to 3 on a Thornbred. This stacks with skill tree travel bonuses; long roads still take at least 1 minute and paths at least 10 seconds.', '<strong>Коні</strong> (Стайні в кожному місті, займають слот верхівця) пришвидшують усі подорожі: ходу містом, стежки й довгі дороги. Бонус коня це справжня швидкість: <strong>+400%</strong> означає вп''ятеро швидше, тож подорож триває п''яту частину часу. {{Hill Pony}} (рівень 5) +75%, {{Vale Cob}} (12) +150%, {{Fen Courser}} (20) +250%, {{Thornbred Charger}} (30) +400%. На <strong>довгих дорогах між землями</strong> бонус коня рахується <strong>уп''ятеро</strong>: дорога триває приблизно 6-13 хвилин на першому з них, 3,5-7 на другому, 2-4,5 на третьому й 1,5-3 на четвертому. Це додається до бонусів подорожі з дерева вмінь; довга дорога все одно триває щонайменше 1 хвилину, а стежка щонайменше 10 секунд.', '<strong>Horses</strong> (Stables in every city, worn in the Mount slot) make all travel faster: city walks, paths and long roads. A horse''s bonus is real speed: <strong>+400%</strong> means five times as fast, so a journey takes a fifth of the time. Hill Pony (level 5) +75%, Vale Cob (12) +150%, Fen Courser (20) +250%, Thornbred Charger (30) +400%. On the <strong>long roads between lands</strong> a horse counts <strong>five times</strong> its bonus: a road takes about 6 to 13 minutes on a Hill Pony, 3.5 to 7 on a Vale Cob, 2 to 4.5 on a Fen Courser and 1.5 to 3 on a Thornbred. This stacks with skill tree travel bonuses; long roads still take at least 1 minute and paths at least 10 seconds.'),
  ('<strong>Tier:</strong> a place gives materials of its land''s tier: Copper in lands of level 1-4, Iron (5-9), Silver (10-14), Blackiron (15-19), Starsilver (20-24), Emberite (25-29), Thornheart (30-34), and so on, a new tier every five levels up to Vaelsteel (70). Godmarrow''s tier (item level 75) lies on Whalefall and nowhere else. Gloomsilver''s (item level 80) lies on the Sunless Coast. The highest, Worldsteel (90), lies at Worldsend. A floor guardian of level 65 or more in a dungeon also lies on a hoard of one raw material of Vaelsteel''s tier. You find it when you beat it.', '<strong>Ранг:</strong> місце дає матеріали рангу своєї землі: Мідь у землях рівня 1-4, Залізо (5-9), Срібло (10-14), Чорнозалізо (15-19), Зоресрібло (20-24), Жарит (25-29), Тернове серце (30-34) і так далі, новий ранг кожні п''ять рівнів до рангу «Ваельська сталь» (70). Ранг «Божа кістка» (рівень предмета 75) лежить на Китовому Кладовищі й більше ніде. Ранг «Морочне срібло» (рівень предмета 80) лежить на Безсонячному Березі. Найвищий, «Світова сталь» (90), лежить на Краю Світу. Вартовий поверху підземелля рівня 65 чи вище теж лежить на схованці сировини одного виду, рангу «Ваельська сталь». Ви знаходите її, коли здолаєте вартового.', '<strong>Tier:</strong> a place gives materials of its land''s tier: Copper in lands of level 1-4, Iron (5-9), Silver (10-14), Blackiron (15-19), Starsilver (20-24), Emberite (25-29), Thornheart (30-34), and so on, a new tier every five levels up to Vaelsteel (70). Godmarrow''s tier (item level 75) lies on Whalefall and nowhere else. Gloomsilver''s (item level 80) lies on the Sunless Coast. The highest, Worldsteel (90), lies at Worldsend. A floor guardian of level 65 or more in a dungeon also lies on a hoard of one raw material of Vaelsteel''s tier. You find it when you beat it.'),
  ('<strong>Ingredients</strong> are a new kind of material (they go in the Resource Bag) for <strong>Cooking</strong>. They come from six places: <strong>fishing</strong>; <strong>beasts</strong>, which leave meat 30% of the time (+0.2% per Skinning level) and sometimes fat, bones, eggs, honeycomb or a venom gland (people, the dead, spirits and constructs leave none); <strong>herb glades</strong> (culinary herbs, spices and berries, 12% a find); <strong>timberwoods</strong> (nuts, mushrooms, fruit, sap and honey, 12% a find); <strong>mines</strong> (salt, 6% a find); and the <strong>Grocer</strong> in every city''s market, who sells grain, vegetables, milk, eggs and cheese (up to the Silver tier in Hearthmoor, Thornheart in the kingdoms, Duskiron to Heartstone in the ports across the sea) and gives well water for nothing.', '<strong>Інгредієнти</strong> є матеріалами для <strong>кулінарії</strong> (вони йдуть до Сумки ресурсів). Вони походять із шести місць: <strong>рибальство</strong>; <strong>звірі</strong>, що лишають м''ясо в 30% випадків (+0,2% за рівень свіжування), а іноді жир, кістки, яйця, стільники чи отруйну залозу (люди, мерці, духи й конструкти нічого не лишають); <strong>трав''яні галявини</strong> (кулінарні трави, прянощі й ягоди, 12% за знахідку); <strong>лісосіки</strong> (горіхи, гриби, фрукти, сік і мед, 12% за знахідку); <strong>шахти</strong> (сіль, 6% за знахідку); і <strong>Бакалійник</strong> на ринку кожного міста, що продає зерно, овочі, молоко, яйця й сир (до рангу «Срібло» у Гартмурі, «Тернове серце» у королівствах, від «Сутінкове залізо» до «Серцекамінь» у портах за морем) і дає колодязну воду задарма.', '<strong>Ingredients</strong> are a new kind of material (they go in the Resource Bag) for <strong>Cooking</strong>. They come from six places: <strong>fishing</strong>; <strong>beasts</strong>, which leave meat 30% of the time (+0.2% per Skinning level) and sometimes fat, bones, eggs, honeycomb or a venom gland (people, the dead, spirits and constructs leave none); <strong>herb glades</strong> (culinary herbs, spices and berries, 12% a find); <strong>timberwoods</strong> (nuts, mushrooms, fruit, sap and honey, 12% a find); <strong>mines</strong> (salt, 6% a find); and the <strong>Grocer</strong> in every city''s market, who sells grain, vegetables, milk, eggs and cheese (up to the Silver tier in Hearthmoor, Thornheart in the kingdoms, Duskiron to Heartstone in the ports across the sea) and gives well water for nothing.'),
  ('Every city has', 'Кожне місто має', 'Every city has'),
  ('<strong>Herb Garden</strong> (in Hearthmoor it is Old Mag''s bench, under her quests): every alchemy recipe.', '<strong>Трав''яний сад</strong> (у Гартмурі це верстат Старої Меґ, під її завданнями): усі алхімічні рецепти.', '<strong>Herb Garden</strong> (in Hearthmoor it is Old Mag''s bench, under her quests): every alchemy recipe.'),
  ('(Enhancement Center, ✧ Enchanting tab, in any city): pick a piece of gear (weapons, armour, shields, jewellery, artifacts, belts).', '(Центр покращень, вкладка ✧ «Зачарування», у будь-якому місті): оберіть річ зі спорядження (зброя, обладунки, щити, прикраси, артефакти, пояси).', '(Enhancement Center, ✧ Enchanting tab, in any city): pick a piece of gear (weapons, armour, shields, jewellery, artifacts, belts).'),
  ('<strong>Training from the Master</strong>: the lesson <em>Fine Finish</em>, taught by the Master of each of the six item-making crafts in the Profession Masters district of any city. <strong>+6% a rank, 5 ranks, +30%</strong> in all. The first rank needs profession level 10 and each further rank 12 levels more (10, 22, 34, 46, 58). It costs 300 gold for the first rank and 1.8 times more for each next one (300, 540, 972, 1,750, 3,149). A lesson counts only for its own craft: the Master Smith''s Fine Finish does nothing for a ring you cut as a Gemcutter.', '<strong>Навчання в майстра</strong>: урок <em>Тонке оздоблення</em>, його дає майстер кожного з шести ремесел, що виготовляють речі, у кварталі майстрів професій будь-якого міста. <strong>+6% за ранг, 5 рангів, +30%</strong> разом. Перший ранг потребує 10 рівня професії, кожен наступний ще 12 рівнів (10, 22, 34, 46, 58). Перший ранг коштує 300 золота, кожен наступний у 1,8 раза більше (300, 540, 972, 1 750, 3 149). Урок діє лише для свого ремесла: Тонке оздоблення майстра-коваля нічого не дає персню, який ви ограновуєте як гранувальник.', '<strong>Training from the Master</strong>: the lesson <em>Fine Finish</em>, taught by the Master of each of the six item-making crafts in the Profession Masters district of any city. <strong>+6% a rank, 5 ranks, +30%</strong> in all. The first rank needs profession level 10 and each further rank 12 levels more (10, 22, 34, 46, 58). It costs 300 gold for the first rank and 1.8 times more for each next one (300, 540, 972, 1,750, 3,149). A lesson counts only for its own craft: the Master Smith''s Fine Finish does nothing for a ring you cut as a Gemcutter.'),
  ('Hearthmoor is a <strong>place in Hearthmoor Vale</strong>, next to Mossy Hollow (45 s) and the Old Mill Road (90 s). New heroes wash ashore at the Wreck of the Gull and walk up to it. Whoever has sailed from its harbour does not come back: the cities of the mainland have everything it has. To use anything in it you have to be there.', 'Гартмур є <strong>місцем у своїй долині</strong>, поряд із Моховою Улоговиною (45 с) та Старою млиновою дорогою (90 с). Нових героїв море викидає біля Уламків «Чайки», і вони піднімаються до міста. Хто відплив із його гавані, уже не повертається: міста материка мають усе, що є тут. Щоб чимось у ньому скористатися, треба бути там.', 'Hearthmoor is a <strong>place in Hearthmoor Vale</strong>, next to Mossy Hollow (45 s) and the Old Mill Road (90 s). New heroes wash ashore at the Wreck of the Gull and walk up to it. Whoever has sailed from its harbour does not come back: the cities of the mainland have everything it has. To use anything in it you have to be there.'),
  ('On the Vale''s region map Hearthmoor is five areas, its <strong>districts</strong>: <strong>Central Square</strong> ⛲ (the gate, the bounty board, the guild hall, the tavern and townsfolk), <strong>Shops</strong> 🏪, <strong>Workshops</strong> ⚒ (the five workshops, the Herb Garden with its alchemy bench, and the Enhancement Center) and the two wings of the Hall of Masters: <strong>Class Masters</strong> 🏛 (the class trainers) and <strong>Profession Masters</strong> 🎓 (the twelve gathering and crafting Masters). Tap a district for its banner and a tile for every building in it, with who works there and the walk time. The district you stand in opens by default. You stand at one spot; tap a place to <strong>walk</strong> there: a few seconds across town (about 30 s from the gate to the class hall). Every service only works where it stands: hand quests to the person who gave them, buy at the apothecary, repair and upgrade at the Enhancement Center, craft at the workshop for that kind of item (jewelry at the Jewelry Workshop, brews at the Herb Garden), trade at the auction house.', 'На карті долини Гартмур має п''ять ділянок, своїх <strong>кварталів</strong>: <strong>Центральна площа</strong> ⛲ (брама, дошка нагород, дім гільдій, шинок і містяни), <strong>крамниці</strong> 🏪, <strong>майстерні</strong> ⚒ (п''ять майстерень, Трав''яний сад з алхімічним верстатом і Центр покращень) та два крила Зали майстрів: <strong>майстри класів</strong> 🏛 (наставники класів) і <strong>майстри професій</strong> 🎓 (дванадцять майстрів збирання й ремесла). Натисніть на квартал, щоб побачити його стяг і плитку кожної будівлі: хто там працює і скільки туди йти. Квартал, у якому ви стоїте, відкривається сам. Ви стоїте в одному місці; натисніть на інше, щоб <strong>піти</strong> туди: кілька секунд через місто (від брами до зали класів близько 30 с). Кожна послуга діє лише там, де вона стоїть: завдання здавайте тому, хто їх дав, купуйте в аптеці, лагодьте й покращуйте в Центрі покращень, виготовляйте в майстерні для такого виду речей (прикраси в Ювелірній майстерні, варива в Трав''яному саду), торгуйте на аукціоні.', 'On the Vale''s region map Hearthmoor is five areas, its <strong>districts</strong>: <strong>Central Square</strong> ⛲ (the gate, the bounty board, the guild hall, the tavern and townsfolk), <strong>Shops</strong> 🏪, <strong>Workshops</strong> ⚒ (the five workshops, the Herb Garden with its alchemy bench, and the Enhancement Center) and the two wings of the Hall of Masters: <strong>Class Masters</strong> 🏛 (the class trainers) and <strong>Profession Masters</strong> 🎓 (the twelve gathering and crafting Masters). Tap a district for its banner and a tile for every building in it, with who works there and the walk time. The district you stand in opens by default. You stand at one spot; tap a place to <strong>walk</strong> there: a few seconds across town (about 30 s from the gate to the class hall). Every service only works where it stands: hand quests to the person who gave them, buy at the apothecary, repair and upgrade at the Enhancement Center, craft at the workshop for that kind of item (jewelry at the Jewelry Workshop, brews at the Herb Garden), trade at the auction house.'),
  ('<strong>Junk Dealer</strong> (Magpie Venn, Shops): the <strong>only place to sell</strong> items and materials for gold, in any city. Tick several items to sell them at once, or sell all trash. One sale takes <strong>as much as you like</strong>: tick any number of bag items, type how many of each material to sell (or <em>all</em>, or <em>Pick all shown</em>), and add spare consumables from your pouch (he pays a quarter of the Apothecary price), then press <strong>Sell</strong> once for everything. Tap an item''s name in the sell list, or <strong>All details</strong> on a lot, to see its tier, every stat and what it needs. His cart of odd things (3 strange curios, 2 pawned finds, one of them a high-end piece, a crafted piece, a tool, a bundle of brews and one of materials) changes every hour. <strong>Every city''s dealer has his own cart</strong>: everyone in that city bids on the same cart, but the cart in another city is a different one, and a guild city''s dealer leans towards finds and materials for his land''s level. Everything is settled the same way, and <strong>everything on it is auctioned</strong>: the first bid must meet the starting price (much higher for high-level pieces), each new bid must beat the last by 5%, and when nobody outbids for <strong>5 minutes</strong> the top bidder wins. Your gold is held while you lead and comes back if you are outbid; you get what you win even while away: ended auctions are settled by the server every minute, whether or not anyone has the game open. Lots nobody bid on leave at the top of the hour. <strong>Buyer beware</strong>: a curio has about a 35% chance and a find about 25% to carry a <strong>hidden curse</strong> (lower attributes, a harmful passive, or worse). A curse shows itself only after your first fight wearing the item. Lift it at the Enhancement Center for five times the item''s value (at least 200 gold).', '<strong>Лахмітник</strong> (квартал крамниць): <strong>єдине місце, де можна продати</strong> речі й матеріали за золото, у будь-якому місті. Позначте кілька речей, щоб продати їх разом, або продайте весь мотлох. За один продаж можна здати <strong>скільки завгодно</strong>: позначте будь-скільки речей із сумки, впишіть, скільки продати кожного матеріалу (або <em>усе</em>, або <em>Вибрати всі показані</em>), додайте зайві припаси з торбинки (він платить чверть ціни аптеки) і натисніть <strong>Продати</strong> один раз за все. Натисніть на назву речі у списку або <strong>Усі подробиці</strong> на лоті, щоб побачити її ранг, усі характеристики й вимоги. Його віз із дивами (3 дивні дрібнички, 2 заставлені знахідки, одна з них високого класу, ремісничий виріб, інструмент, в''язка варива й в''язка матеріалів) змінюється щогодини. <strong>У лахмітника кожного міста свій віз</strong>: у місті всі торгуються за той самий віз, але в іншому місті він інший, а лахмітник міста гільдії більше тримається знахідок і матеріалів рівня своєї землі. Усе вирішується однаково: <strong>усе на возі йде з торгів</strong>. Перша ставка має бути не нижчою за початкову ціну (для речей високого рівня вона значно вища), кожна наступна мусить перебити попередню на 5%, а коли <strong>5 хвилин</strong> ніхто не перебиває, перемагає остання. Поки ви попереду, ваше золото відкладено, а якщо вас переб''ють, воно повернеться; вигране ви отримаєте, навіть коли вас немає: сервер щохвилини завершує торги, хоч би й ніхто не тримав гру відкритою. Лоти без ставок зникають на початку години. <strong>Пильнуйте</strong>: дрібничка приблизно в 35% випадків, а знахідка у 25% несе <strong>приховане прокляття</strong> (нижчі характеристики, шкідлива властивість або щось гірше). Прокляття виявляє себе лише після першого бою з цією річчю. Зняти його можна в Центрі покращень за п''ятикратну вартість речі (щонайменше 200 золота).', '<strong>Junk Dealer</strong> (Magpie Venn, Shops): the <strong>only place to sell</strong> items and materials for gold, in any city. Tick several items to sell them at once, or sell all trash. One sale takes <strong>as much as you like</strong>: tick any number of bag items, type how many of each material to sell (or <em>all</em>, or <em>Pick all shown</em>), and add spare consumables from your pouch (he pays a quarter of the Apothecary price), then press <strong>Sell</strong> once for everything. Tap an item''s name in the sell list, or <strong>All details</strong> on a lot, to see its tier, every stat and what it needs. His cart of odd things (3 strange curios, 2 pawned finds, one of them a high-end piece, a crafted piece, a tool, a bundle of brews and one of materials) changes every hour. <strong>Every city''s dealer has his own cart</strong>: everyone in that city bids on the same cart, but the cart in another city is a different one, and a guild city''s dealer leans towards finds and materials for his land''s level. Everything is settled the same way, and <strong>everything on it is auctioned</strong>: the first bid must meet the starting price (much higher for high-level pieces), each new bid must beat the last by 5%, and when nobody outbids for <strong>5 minutes</strong> the top bidder wins. Your gold is held while you lead and comes back if you are outbid; you get what you win even while away: ended auctions are settled by the server every minute, whether or not anyone has the game open. Lots nobody bid on leave at the top of the hour. <strong>Buyer beware</strong>: a curio has about a 35% chance and a find about 25% to carry a <strong>hidden curse</strong> (lower attributes, a harmful passive, or worse). A curse shows itself only after your first fight wearing the item. Lift it at the Enhancement Center for five times the item''s value (at least 200 gold).'),
  ('A <strong>guild</strong> is a company of adventurers. The <strong>Guild hall</strong> of any city is where you found one or ask to join one, once you have chosen your side: walk there first.', '<strong>Гільдія</strong> це товариство шукачів пригод. Заснувати її чи попроситися до неї можна в <strong>домі гільдій</strong> будь-якого міста, коли ви вже обрали свою сторону: спершу підійдіть туди.', 'A <strong>guild</strong> is a company of adventurers. The <strong>Guild hall</strong> of any city is where you found one or ask to join one, once you have chosen your side: walk there first.'),
  ('Light Boots', 'Легкі чоботи', 'Light Boots'),
  ('The very first start downloads less than half of what it did. Every other screen comes quietly while you play, or at the moment you open it.', 'Найперший запуск завантажує менш ніж половину того, що раніше. Решта екранів надходить непомітно, поки ви граєте, або тоді, коли ви їх відкриваєте.', 'The very first start downloads less than half of what it did. Every other screen comes quietly while you play, or at the moment you open it.'),
  ('From the next update on, a new version downloads only the parts that changed, not the whole game again.', 'Починаючи з наступного оновлення, нова версія завантажує лише те, що змінилося, а не всю гру заново.', 'From the next update on, a new version downloads only the parts that changed, not the whole game again.'),
  ('If you play in another language, a corrected translation no longer makes the game download its whole world again.', 'Якщо ви граєте не англійською, виправлений переклад більше не змушує гру завантажувати весь свій світ заново.', 'If you play in another language, a corrected translation no longer makes the game download its whole world again.'),
  ('The patch notes open with the latest versions. The older ones come when you ask for them.', '«Що нового» відкривається з останніми версіями. Старіші з''являться, коли ви їх попросите.', 'The patch notes open with the latest versions. The older ones come when you ask for them.'),
  ('The map keeps the shapes of its seas and lands on your device, so it is ready sooner when you start the game again.', 'Мапа зберігає обриси морів і земель на вашому пристрої, тож після наступного запуску гри вона готова швидше.', 'The map keeps the shapes of its seas and lands on your device, so it is ready sooner when you start the game again.'),
  ('The Road Goes On', 'Шлях триває', 'The Road Goes On'),
  ('Your hero always knows what comes next. After the first thirty levels too, the card "Next step" names a dungeon you have not beaten, a task of the court or a place for your level.', 'Ваш герой завжди знає, що робити далі. Картка «Наступний крок» і після перших тридцяти рівнів називає підземелля, якого ви ще не здолали, завдання двору або місце для вашого рівня.', 'Your hero always knows what comes next. After the first thirty levels too, the card "Next step" names a dungeon you have not beaten, a task of the court or a place for your level.'),
  ('Leaving Hearthmoor Isle leaves nothing hanging: the ship pays the quests you have finished and strikes out the rest, and tells you so before you sail. Heroes who are already across get the same, once.', 'Після відплиття з острова Гартмур нічого не висить: за виконані завдання вам заплатять, решту викреслять, і про це ви дізнаєтеся ще до відплиття. Для героїв, які вже за морем, це зроблено один раз.', 'Leaving Hearthmoor Isle leaves nothing hanging: the ship pays the quests you have finished and strikes out the rest, and tells you so before you sail. Heroes who are already across get the same, once.'),
  ('You can join a class on the mainland. For a trainer''s trial every win counts over a monster at most five levels below you, wherever you fight.', 'До класу можна приєднатися й на материку. Для випробування наставника зараховується кожна перемога над монстром, не більш як на п''ять рівнів нижчим за вас, хоч би де ви билися.', 'You can join a class on the mainland. For a trainer''s trial every win counts over a monster at most five levels below you, wherever you fight.'),
  ('Ten quests that nobody could take now hang on the boards of the mainland.', 'Десять завдань, яких ніхто не міг узяти, тепер висять на дошках материка.', 'Ten quests that nobody could take now hang on the boards of the mainland.'),
  ('The Briar King measures himself by those who fought him in the last three days, so he can be beaten again. His gold, XP and finds follow your level; nobody gets less than before.', 'Терновий Король тепер рівняється на тих, хто бився з ним за останні три дні, тож його знову можна здолати. Золото, досвід і здобич залежать від вашого рівня; менше, ніж раніше, не отримає ніхто.', 'The Briar King measures himself by those who fought him in the last three days, so he can be beaten again. His gold, XP and finds follow your level; nobody gets less than before.'),
  ('While you were away: one window at the start tells you what was sold, which letters came, what was finished, and what waits for you.', 'Поки вас не було: одне вікно на початку розповідає, що продано, які листи прийшли, що завершено й що на вас чекає.', 'While you were away: one window at the start tells you what was sold, which letters came, what was finished, and what waits for you.'),
  ('The Journal has a page "News" of its own, so a long hunt no longer pushes your sales, letters and guild news out.', 'У Журналі є окрема сторінка «Новини», тож довге полювання більше не витісняє продажів, листів і новин гільдії.', 'The Journal has a page "News" of its own, so a long hunt no longer pushes your sales, letters and guild news out.'),
  ('A call for help reaches your party, your guild and your friends wherever they are. A card says where you fight and leads them there.', 'Клич на допомогу чують ваш загін, гільдія та друзі, де б вони не були. Картка каже, де ви б''єтеся, і веде туди.', 'A call for help reaches your party, your guild and your friends wherever they are. A card says where you fight and leads them there.'),
  ('The tasks of the court stand in your Quest log, wherever you are.', 'Завдання двору видно у вашому списку завдань, де б ви не були.', 'The tasks of the court stand in your Quest log, wherever you are.'),
  ('The game asks before you sell a rare, upgraded or enchanted item. You can switch this off in Settings.', 'Гра питає, перш ніж ви продасте рідкісний, покращений чи зачарований предмет. Це можна вимкнути в Налаштуваннях.', 'The game asks before you sell a rare, upgraded or enchanted item. You can switch this off in Settings.'),
  ('Three forests in Worldthorn, for woodcutters and hunters of level 70 to 74.', 'Три ліси у Світовому Терені, для лісорубів і мисливців 70-74 рівнів.', 'Three forests in Worldthorn, for woodcutters and hunters of level 70 to 74.'),
  ('Statements of the Guide that no longer fitted the game are put right.', 'У Довіднику виправлено твердження, які вже не відповідали грі.', 'Statements of the Guide that no longer fitted the game are put right.'),
  ('Questions, trouble or ideas? The way to our Discord is on the login page, in the Guide and in Settings.', 'Питання, негаразди чи ідеї? Шлях до нашого Discord є на сторінці входу, у Довіднику та в Налаштуваннях.', 'Questions, trouble or ideas? The way to our Discord is on the login page, in the Guide and in Settings.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.40.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (1)
with t(k, uk, src) as (values
  ('e_need_be_in_city', 'Для цього треба бути в місті. Спершу вирушайте до одного з них', 'You need to be in a city for that. Travel to one first')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.40.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (13)
with t(k, uk, src) as (values
  ('Elder First Wilds Timberwood', 'Лісосіка Предковічних Перших Хащ', 'Elder First Wilds Timberwood'),
  ('Mother First Wilds Timberwood', 'Лісосіка Материнських Перших Хащ', 'Mother First Wilds Timberwood'),
  ('Rootpulse Timberwood', 'Лісосіка Кореневого Пульсу', 'Rootpulse Timberwood'),
  ('A letter from Old Mag of Hearthmoor: "The good lilies only grow where the fen is angriest, in the Weeping Fen. Make it a little less angry."', 'Стара Меґ з Гартмура пише вам: «Добрі лілії ростуть лише там, де болото найлютіше. Зробіть його трохи менш лютим». Місце: {{The Weeping Fen}}.', 'A letter from Old Mag of Hearthmoor: "The good lilies only grow where the fen is angriest, in the Weeping Fen. Make it a little less angry."'),
  ('A letter from Old Mag of Hearthmoor: "The bog witches of the Weeping Fen sell bad medicine and give my trade a bad name. Close their shops."', 'Стара Меґ з Гартмура пише вам: «Тамтешні відьми продають кепські ліки й ганьблять моє ремесло. Позачиняйте їм крамнички». Ворог: {{Bog Witch}}, місце: {{The Weeping Fen}}.', 'A letter from Old Mag of Hearthmoor: "The bog witches of the Weeping Fen sell bad medicine and give my trade a bad name. Close their shops."'),
  ('A letter from Sister Wren of Hearthmoor: "My old chapel lies under the water now, and its faithful still come to prayers. Free them."', 'Сестра Рен з Гартмура пише вам: «Моя стара каплиця лежить тепер під водою, а її вірні досі приходять молитися. Звільніть їх».', 'A letter from Sister Wren of Hearthmoor: "My old chapel lies under the water now, and its faithful still come to prayers. Free them."'),
  ('A letter from Sister Wren of Hearthmoor: "Morwen was a healer once. She drowned saving a child. Now she drowns children, from a lair in the Weeping Fen. End it."', 'Сестра Рен з Гартмура пише вам: «Колись вона була цілителькою. Потонула, рятуючи дитину. Тепер топить дітей сама. Покладіть цьому край». Ворог: {{Morwen the Fen Hag}}, лігво в місці «{{The Weeping Fen}}».', 'A letter from Sister Wren of Hearthmoor: "Morwen was a healer once. She drowned saving a child. Now she drowns children, from a lair in the Weeping Fen. End it."'),
  ('A letter from Captain Brannoc of Hearthmoor: "The Thornwarden guards the Thornspire Ruins the way I guard my city. One of us has to go. I cannot leave my gate, so go for me."', 'Капітан Браннок з Гартмура пише вам: «Він стереже ті руїни так, як я своє місто. Один із нас зайвий. Я не можу лишити браму, тож ідіть замість мене». Ворог: {{The Thornwarden}}, місце: {{Thornspire Ruins}}.', 'A letter from Captain Brannoc of Hearthmoor: "The Thornwarden guards the Thornspire Ruins the way I guard my city. One of us has to go. I cannot leave my gate, so go for me."'),
  ('A letter from Old Mag of Hearthmoor: "Briarblood comes from the Heart of the Briars. Give me peace there long enough for somebody to tap it."', 'Стара Меґ з Гартмура пише вам: «Тернова кров тече із самого серця терну. Подбайте, щоб там стало тихо, поки хтось її націдить». Місце: {{Heart of the Briars}}.', 'A letter from Old Mag of Hearthmoor: "Briarblood comes from the Heart of the Briars. Give me peace there long enough for somebody to tap it."'),
  ('A letter from Sister Wren of Hearthmoor: "In Hollowcrown Barrow the guards of the old kings never stopped their watch. Relieve them."', 'Сестра Рен з Гартмура пише вам: «У тому кургані сторожа давніх королів і досі стоїть на варті. Змініть її». Місце: {{Hollowcrown Barrow}}.', 'A letter from Sister Wren of Hearthmoor: "In Hollowcrown Barrow the guards of the old kings never stopped their watch. Relieve them."'),
  ('A letter from Captain Brannoc of Hearthmoor: "The Charred Khan rides again on the Ashen Steppe. The steppe needs a better ruler. Fewer would do."', 'Капітан Браннок з Гартмура пише вам: «Хан знову скаче степом. Степові потрібен кращий володар. Хоча вистачить і жодного». Ворог: {{The Charred Khan}}, місце: {{The Ashen Steppe}}.', 'A letter from Captain Brannoc of Hearthmoor: "The Charred Khan rides again on the Ashen Steppe. The steppe needs a better ruler. Fewer would do."'),
  ('A letter from Old Mag of Hearthmoor: "Glasswater Mire shows things that are not there yet. I would like to see less of them."', 'Стара Меґ з Гартмура пише вам: «Та трясовина показує те, чого ще немає. Хотіла б я бачити цього менше». Місце: {{Glasswater Mire}}.', 'A letter from Old Mag of Hearthmoor: "Glasswater Mire shows things that are not there yet. I would like to see less of them."'),
  ('A letter from Sister Wren of Hearthmoor: "The Barrow King still wears his crown, in his lair under Hollowcrown Barrow. Take it off him, and his head if it comes too."', 'Сестра Рен з Гартмура пише вам: «Він досі носить свою корону. Зніміть її з нього, а як піде разом із головою, то й голову». Ворог: {{The Barrow King}}, лігво в місці «{{Hollowcrown Barrow}}».', 'A letter from Sister Wren of Hearthmoor: "The Barrow King still wears his crown, in his lair under Hollowcrown Barrow. Take it off him, and his head if it comes too."')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.40.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
