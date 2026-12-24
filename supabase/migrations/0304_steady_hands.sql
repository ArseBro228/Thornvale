-- v0.39.6: Steady Hands. Every trade, sale and craft counts once, whatever arrives at the same moment.
--
--  1. One queue per account: what one account asks for runs one request after another (before_request, account_queue).
--  2. The functions hold by themselves too: the hero's row first, then the item, then the work; what leaves a bag leaves it once.
--  3. Auctions and trades: no pieces with runes inside, both heroes locked in one order, a trade closes only on the offer both have seen.
--  4. Orders of a guild that ends, medicine that does not fit a belt and materials that do not fit a bag are no longer lost.
--  5. A net under it all (constraints), and a one-time repair, written down in eco_repairs.
--
-- Lock order, everywhere: the ship, then a trade or an order or a lot, then heroes by id, then items by id.
-- Functions that start with the hero (city_require and its kin) take the other hero of the deal in the same step (heroes_lock).
-- Safe to run again.
--
-- To switch the queue off in an emergency (everything else keeps working):
--   alter role authenticator reset pgrst.db_pre_request;  notify pgrst, 'reload config';
-- Never drop before_request() while the setting names it: the API calls it before every request.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------ 1. one queue per account

-- The account's place in its own queue, held to the end of the request. Nobody waits for another account.
-- At most four requests of one account wait at a time, five seconds at the longest: a waiting request holds one of the API's few
-- connections, and those belong to everybody. The rest hear e_play_busy at once, and the client asks again by itself (net.ts).
create or replace function public.account_queue() returns void
language plpgsql security definer set search_path = '' set lock_timeout = '5s' as $$
declare u text := coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''), nullif(current_setting('request.jwt.claims', true), '')::json ->> 'sub');
  me bigint; seat boolean := false;
begin
  if u is null then return; end if;
  me := hashtextextended('hero:' || u, 0);
  if pg_try_advisory_xact_lock(me) then return; end if;
  for i in 1 .. 4 loop
    seat := pg_try_advisory_xact_lock(hashtextextended('hero:' || u, i));
    exit when seat;
  end loop;
  if seat then
    begin
      perform pg_advisory_xact_lock(me);
      return;
    exception when lock_not_available or deadlock_detected then null;
    end;
  end if;
  raise exception 'Another request of yours is still running. Try again.' using detail = public.err_ev('e_play_busy', '[]'::jsonb);
end $$;
revoke all on function public.account_queue() from public;
grant execute on function public.account_queue() to authenticated, service_role;   -- play() runs with the rights of its caller

-- PostgREST calls this before every request, as its own statement: the function that follows sees what the one before it left.
-- It must stay tiny and never fail. What does not queue: tables, requests without an account, functions that cannot write
-- (stable, immutable), the 'read' calls of play_rules, screens (*_state), and the tools of the admins and of the test lab.
-- sync() is a 'read' that writes, so it queues. play() is asked for here only by name: it looks at its calls and queues itself.
create or replace function public.before_request() returns void
language plpgsql security definer set search_path = '' as $$
declare f text := substring(current_setting('request.path', true) from '/rpc/([^/]+)$');
begin
  if f is null or f = 'play' then return; end if;
  if f <> 'sync' then
    if f like '%\_state' or f like 'admin\_%' or f like 'lab\_%' then return; end if;
    if exists (select 1 from public.play_rules r where r.fn = f and r.kind = 'read') then return; end if;
    if exists (select 1 from pg_catalog.pg_proc p where p.proname = f and p.pronamespace = 'public'::regnamespace)
       and not exists (select 1 from pg_catalog.pg_proc p where p.proname = f and p.pronamespace = 'public'::regnamespace and p.provolatile = 'v') then return; end if;
  end if;
  perform public.account_queue();
exception
  when raise_exception then raise;      -- "still running": the player's own answer
  when others then return;              -- the game must not stop because of its queue
end $$;
revoke all on function public.before_request() from public;
grant execute on function public.before_request() to anon, authenticated, service_role;

-- A batch queues when it does something. A batch of plain questions does not wait behind a long catch-up.
select pg_temp.patch('public.play(jsonb)', $a$has_act boolean := false;$a$, $b$has_act boolean := false; turn boolean := false;$b$);
select pg_temp.patch('public.play(jsonb)', $a$    if kind = 'act' then has_act := true; end if;
  end loop;$a$, $b$    if kind = 'act' then has_act := true; end if;
    if kind = 'act' or calls -> i ->> 'f' = 'sync' then turn := true; end if;
  end loop;$b$);
select pg_temp.patch('public.play(jsonb)', $a$  fp := md5(calls::text);$a$, $b$  if turn then perform public.account_queue(); end if;   /* v0396: one account, one thing at a time */
  fp := md5(calls::text);$b$);

-- The switch itself. A database without the API's role, or an owner who may not change it, keeps everything else of this file.
do $$
declare cur text;
begin
  select split_part(x, '=', 2) into cur from pg_db_role_setting s join pg_roles r on r.oid = s.setrole, unnest(s.setconfig) x
   where r.rolname = 'authenticator' and x like 'pgrst.db\_pre\_request=%' limit 1;
  if nullif(cur, '') is not null and cur <> 'public.before_request' then
    raise warning 'The API already calls % before each request. Call public.before_request() from there.', cur;
    return;
  end if;
  alter role authenticator set pgrst.db_pre_request = 'public.before_request';
exception when others then
  raise warning 'The queue is not switched on (%). Run by hand: alter role authenticator set pgrst.db_pre_request = ''public.before_request''; notify pgrst, ''reload config'';', sqlerrm;
end $$;
notify pgrst, 'reload config';

-- ------------------------------------------------------------------ 2. hero first, then the item, then the work

-- "for no key update" is what an UPDATE takes itself: it stops a second writer, not a letter or a log line to this hero.
create or replace function public.heroes_lock(ids uuid[]) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform 1 from public.characters where id = any(ids) order by id for no key update;
end $$;

-- my_character() for functions that change the hero: nobody else changes it until the end of the request.
create or replace function public.my_hero() returns public.characters
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is not null then select * into c from public.characters where id = c.id for no key update; end if;
  return c;
end $$;

-- Takes these pieces out of a bag, all of them or none. p_locked: locked ones may go too (the vault, a chest, a tome that is read).
create or replace function public.inv_take(cid uuid, ids bigint[], p_locked boolean default false) returns void
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  delete from public.inventory where id = any(ids) and character_id = cid and not equipped and (p_locked or not locked);
  get diagnostics n = row_count;
  if n <> (select count(distinct x) from unnest(ids) x) then
    raise exception 'An item in your bag has changed. Look at it again.' using detail = public.err_ev('e_bag_changed', '[]'::jsonb);
  end if;
end $$;

-- Puts a stored piece (auction, parcel, ground, vault, chest) into a bag. Only the columns it was stored with: one that a later
-- update added gets its default. What comes back is not a find, so nothing is rolled anew, and it has the stats of the runes in it.
create or replace function public.inv_restore(j jsonb, cid uuid) returns void
language plpgsql security definer set search_path = public as $$
declare cols text; was text := coalesce(current_setting('tv.restore', true), '');
begin
  j := j || jsonb_build_object('character_id', cid, 'equipped', false, 'equip_slot', null);
  select string_agg(quote_ident(a.attname), ', ' order by a.attnum) into cols
    from pg_attribute a where a.attrelid = 'public.inventory'::regclass and a.attnum > 0 and not a.attisdropped and j ? a.attname::text;
  perform set_config('tv.restore', 'on', true);
  execute format('insert into public.inventory (%1$s) overriding system value select %1$s from jsonb_populate_record(null::public.inventory, $1)', cols) using j;
  perform set_config('tv.restore', was, true);
  if coalesce(j -> 'rune_bonus', '{}'::jsonb) not in ('{}'::jsonb, 'null'::jsonb) then perform public.rune_sync((j ->> 'id')::bigint); end if;
end $$;
revoke all on function public.heroes_lock(uuid[]), public.my_hero(), public.inv_take(uuid, bigint[], boolean), public.inv_restore(jsonb, uuid) from public, anon, authenticated;

-- The people of a city, the workshops, the quest givers and the trade posts deal with a hero whose row is theirs.
select pg_temp.patch('public.city_require(text, text)', $a$select * into c from public.characters where id = c.id;$a$, $b$select * into c from public.characters where id = c.id for no key update;  /* v0396 */$b$);
select pg_temp.patch('public.craft_require(text)', $a$select * into c from public.characters where id = c.id;$a$, $b$select * into c from public.characters where id = c.id for no key update;  /* v0396 */$b$);
select pg_temp.patch('public.trade_here(boolean)', $a$select * into ch from public.characters where id = ch.id;$a$, $b$select * into ch from public.characters where id = ch.id for no key update;  /* v0396 */$b$);

-- Functions that read their hero with my_character() and then pay, take or give. Each named one starts with the locked row now.
do $$
declare f regprocedure; src text;
begin
  foreach f in array array['public.allocate_stat_v0215(text, integer)', 'public.learn_perk_core(text)', 'public.learn_skill(text)', 'public.refund_perk(text)', 'public.reset_perks()',
      'public.choose_race(text)', 'public.choose_role(text)', 'public.choose_subclass_core(text)', 'public.change_side(text)', 'public.claim_quest_core(text)', 'public.use_relic(text)',
      'public.companion_learn(bigint, text)', 'public.companion_dismiss(bigint)', 'public.equip_item_v0206(bigint, text)', 'public.equip_item_v0110(bigint, text)', 'public.unequip_item(bigint)',
      'public.camp_pack(bigint)', 'public.lock_item(bigint, boolean)', 'public.dismantle_items_v0215(bigint[])', 'public.drop_item(bigint)', 'public.pick_up(bigint)', 'public.gather_stop()',
      'public.cook(jsonb, text, integer)', 'public.contract_drop()', 'public.mail_send_v0206(text, text, text, text, bigint[], jsonb, integer)', 'public.mail_collect(bigint)',
      'public.auction_list_core(bigint, integer)', 'public.auction_cancel_core(bigint)', 'public.order_post(text, text, integer, bigint)', 'public.order_cancel(bigint)',
      'public.sync_core_v0166()']::regprocedure[] loop
    src := pg_get_functiondef(f);
    continue when position('public.my_hero()' in src) > 0;
    if position('public.my_character()' in src) = 0 then raise exception 'patch: % does not read its hero', f; end if;
    execute replace(src, 'public.my_character()', 'public.my_hero()');
  end loop;
end $$;

-- Selling, dismantling, drawing out magic.
select pg_temp.patch('public.sell_item_v0206(bigint)', $a$where id = p_inventory_id and character_id = c.id and not equipped;$a$, $b$where id = p_inventory_id and character_id = c.id and not equipped for update;  /* v0396 */$b$);
select pg_temp.patch('public.sell_item_v0206(bigint)', $a$delete from public.inventory where id = p_inventory_id;$a$, $b$perform public.inv_take(c.id, array[i.id]);$b$);
select pg_temp.patch('public.sell_items_v0206(bigint[])', $a$  select count(*), coalesce(sum(public.junk_pay(i, t)), 0) into n, g$a$, $b$  /* v0396: these pieces, and only they, are paid for */
  p_ids := array(select i.id from public.inventory i where i.character_id = c.id and i.id = any(p_ids) and not i.equipped and not i.locked order by i.id for update);
  select count(*), coalesce(sum(public.junk_pay(i, t)), 0) into n, g$b$);
select pg_temp.patch('public.sell_items_v0206(bigint[])', $a$  delete from public.inventory
   where character_id = c.id and id = any(p_ids) and not equipped and not locked;$a$, $b$  perform public.inv_take(c.id, p_ids);$b$);
select pg_temp.patch('public.junk_sell_bulk_v0206(bigint[], jsonb, jsonb)', $a$    select count(*), coalesce(sum(public.junk_pay(i, t)), 0) into n_i, g_i$a$, $b$    /* v0396: these pieces, and only they, are paid for */
    p_items := array(select i.id from public.inventory i where i.character_id = c.id and i.id = any(p_items) and not i.equipped and i.equip_slot is null and not i.locked order by i.id for update);
    select count(*), coalesce(sum(public.junk_pay(i, t)), 0) into n_i, g_i$b$);
select pg_temp.patch('public.junk_sell_bulk_v0206(bigint[], jsonb, jsonb)', $a$    delete from public.inventory
     where character_id = c.id and id = any(p_items) and not equipped and equip_slot is null and not locked;$a$, $b$    perform public.inv_take(c.id, p_items);$b$);
select pg_temp.patch('public.dismantle_core(uuid, bigint, boolean)', $a$where id = p_inv and character_id = cid;$a$, $b$where id = p_inv and character_id = cid for update;  /* v0396 */$b$);
select pg_temp.patch('public.dismantle_core(uuid, bigint, boolean)', $a$delete from public.inventory where id = i.id;$a$, $b$perform public.inv_take(cid, array[i.id]);$b$);
select pg_temp.patch('public.disenchant(bigint)', $a$where id = p_inv and character_id = c.id;$a$, $b$where id = p_inv and character_id = c.id for update;  /* v0396 */$b$);
select pg_temp.patch('public.disenchant(bigint)', $a$delete from public.inventory where id = i.id;$a$, $b$perform public.inv_take(c.id, array[i.id]);$b$);

-- What leaves the bag for another place: a parcel, the ground, the vault, the chest at home.
select pg_temp.patch('public.mail_send_v0206(text, text, text, text, bigint[], jsonb, integer)', $a$  select string_agg(coalesce(tt.name, x::text), ', ') into bad$a$, $b$  perform 1 from public.inventory where id = any(ids) and character_id = c.id order by id for update;  /* v0396 */
  select string_agg(coalesce(tt.name, x::text), ', ') into bad$b$);
select pg_temp.patch('public.mail_send_v0206(text, text, text, text, bigint[], jsonb, integer)', $a$delete from public.inventory where id = any(ids);$a$, $b$perform public.inv_take(c.id, ids);$b$);
select pg_temp.patch('public.drop_item(bigint)', $a$delete from public.inventory where id = i.id;$a$, $b$perform public.inv_take(c.id, array[i.id]);  /* v0396 */$b$);
select pg_temp.patch('public.bank_store(bigint[], jsonb)', $a$    select string_agg(coalesce(t.name, x::text), ', ') into bad$a$, $b$    perform 1 from public.inventory where id = any(ids) and character_id = c.id order by id for update;  /* v0396 */
    select string_agg(coalesce(t.name, x::text), ', ') into bad$b$);
select pg_temp.patch('public.bank_store(bigint[], jsonb)', $a$delete from public.inventory where id = any(ids);$a$, $b$perform public.inv_take(c.id, ids, true);$b$);
select pg_temp.patch('public.home_store(bigint[], jsonb)', $a$    select string_agg(coalesce(t.name, x::text), ', ') into bad$a$, $b$    perform 1 from public.inventory where id = any(ids) and character_id = c.id order by id for update;  /* v0396 */
    select string_agg(coalesce(t.name, x::text), ', ') into bad$b$);
select pg_temp.patch('public.home_store(bigint[], jsonb)', $a$delete from public.inventory where id = any(ids);$a$, $b$perform public.inv_take(c.id, ids, true);$b$);

-- And back: every door uses inv_restore().
create or replace function public.auction_restore(l public.auction_listings, cid uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.inv_restore(l.item || jsonb_build_object('locked', false, 'acquired_at', now()), cid);  /* v0396 */
end $$;
select pg_temp.patch('public.mail_collect(bigint)', $a$  insert into public.inventory overriding system value
  select (jsonb_populate_record(null::public.inventory, e || jsonb_build_object('character_id', c.id, 'equipped', false))).*
    from jsonb_array_elements(m.items) e;$a$, $b$  perform public.inv_restore(e, c.id) from jsonb_array_elements(m.items) e;  /* v0396 */$b$);
select pg_temp.patch('public.pick_up(bigint)', $a$  r := jsonb_populate_record(null::public.inventory, g.item);
  r.character_id := c.id; r.equipped := false; r.equip_slot := null; r.locked := false;
  perform set_config('tv.restore', 'on', true);
  insert into public.inventory overriding system value select r.*;
  perform set_config('tv.restore', 'off', true);$a$, $b$  perform public.inv_restore(g.item || '{"locked": false}'::jsonb, c.id);  /* v0396 */$b$);
select pg_temp.patch('public.pick_up(bigint)', $a$g public.ground_items; r public.inventory;$a$, $b$g public.ground_items;  /* v0396 */$b$);
select pg_temp.patch(f, $a$      j := x.item || jsonb_build_object('character_id', c.id, 'equipped', false, 'equip_slot', null);
      -- Only the columns the item was stored with: one that a later update added gets its default.
      select string_agg(quote_ident(a.attname), ', ' order by a.attnum) into cols
        from pg_attribute a where a.attrelid = 'public.inventory'::regclass and a.attnum > 0 and not a.attisdropped and j ? a.attname::text;
      execute format('insert into public.inventory (%1$s) overriding system value select %1$s from jsonb_populate_record(null::public.inventory, $1)', cols) using j;$a$,
$b$      perform public.inv_restore(x.item, c.id);  /* v0396 */$b$)
  from unnest(array['public.bank_fetch(bigint[], jsonb)', 'public.home_take(bigint[], jsonb)']::regprocedure[]) f;
select pg_temp.patch('public.bank_fetch(bigint[], jsonb)', $a$x public.bank_items; cols text; j jsonb;$a$, $b$x public.bank_items;  /* v0396 */$b$);
select pg_temp.patch('public.home_take(bigint[], jsonb)', $a$x public.home_items; cols text; j jsonb;$a$, $b$x public.home_items;  /* v0396 */$b$);

-- Tomes and the Master's Trial.
select pg_temp.patch('public.learn_skill(text)', $a$     where character_id = c.id and item_id = 'ancient_tome' and not equipped order by id limit 1;$a$, $b$     where character_id = c.id and item_id = 'ancient_tome' and not equipped order by id limit 1 for update;  /* v0396 */$b$);
select pg_temp.patch('public.learn_skill(text)', $a$delete from public.inventory where id = tome_id;$a$, $b$perform public.inv_take(c.id, array[tome_id], true);$b$);
select pg_temp.patch('public.charter_unlock(text)', $a$delete from public.inventory where id = item;$a$, $b$perform public.inv_take(c.id, array[item]);  /* v0396 */$b$);

-- Runes: three go in, one comes out; a socket belongs to a piece that stays put.
select pg_temp.patch('public.rune_combine(bigint)', $a$best int; nid bigint;$a$, $b$best int; nid bigint; n int;$b$);
select pg_temp.patch('public.rune_combine(bigint)', $a$  select max(refine) into best from public.character_runes where id = any(ids);$a$, $b$  perform 1 from public.character_runes where id = any(ids) order by id for update;  /* v0396 */
  select max(refine) into best from public.character_runes where id = any(ids);$b$);
select pg_temp.patch('public.rune_combine(bigint)', $a$  delete from public.character_runes where id = any(ids);$a$, $b$  delete from public.character_runes where id = any(ids) and character_id = c.id and socketed_in is null;
  get diagnostics n = row_count;
  if n <> 3 then raise exception 'You need 3 loose runes of the same kind and rank' using detail = public.err_ev('e_need_3_loose_runes', '[]'::jsonb); end if;$b$);
select pg_temp.patch('public.rune_socket(bigint, bigint)', $a$  if not exists (select 1 from public.inventory where id = p_inv and character_id = c.id) then$a$, $b$  perform 1 from public.inventory where id = p_inv and character_id = c.id for update;  /* v0396 */
  if not found then$b$);

-- A merchant's contract is paid once.
select pg_temp.patch('public.contract_deliver()', $a$  update public.merchant_contracts set done_at = now() where id = k.id;$a$, $b$  update public.merchant_contracts set done_at = now() where id = k.id and done_at is null and not dropped;  /* v0396 */
  if not found then raise exception 'You have no open contract' using detail = public.err_ev('e_contract_none', '[]'::jsonb); end if;$b$);

-- The price of a trade post moves with every deal: whoever asks for it holds that good at that post until the deal is done.
create or replace function public.trade_stock_hold(p_zone text, p_res text) returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into public.trade_stock (zone, res) values (p_zone, p_res) on conflict (zone, res) do nothing;
  perform 1 from public.trade_stock where zone = p_zone and res = p_res for update;
end $$;
revoke all on function public.trade_stock_hold(text, text) from public, anon, authenticated;
select pg_temp.patch(f, $a$  select * into q from public.trade_quote(zid, p_res, n, public.trade_my_spread(c.id));$a$, $b$  perform public.trade_stock_hold(zid, p_res);  /* v0396 */
  select * into q from public.trade_quote(zid, p_res, n, public.trade_my_spread(c.id));$b$)
  from unnest(array['public.trade_buy(text, integer)', 'public.trade_sell(text, integer)']::regprocedure[]) f;
select pg_temp.patch('public.trade_buy_max(text)', $a$  sp := public.trade_my_spread(c.id);$a$, $b$  perform public.trade_stock_hold(zid, p_res);  /* v0396 */
  sp := public.trade_my_spread(c.id);$b$);

-- The Briar King: one blow per breath. The boss first and then the hero, as his rewards do it.
select pg_temp.patch('public.attack_boss(text)', $a$  select * into b from public.world_boss where id = 1 for update;$a$, $b$  select * into b from public.world_boss where id = 1 for update;
  /* v0396: the hero as they are now, after the wait for the boss */
  select * into c from public.characters where id = c.id for no key update;
  if c.last_boss_hit is not null and now() - c.last_boss_hit < cooldown then
    raise exception 'Catch your breath (% s)', ceil(extract(epoch from cooldown - (now() - c.last_boss_hit))) using detail = public.err_ev('e_catch_breath', jsonb_build_array(ceil(extract(epoch from cooldown - (now() - c.last_boss_hit)))));
  end if;
  my_hp := public.current_hp(c.id);
  if my_hp < 1 then raise exception 'You are too wounded. Rest a moment.' using detail = public.err_ev('e_are_too_wounded_rest', '[]'::jsonb); end if;$b$);
select pg_temp.patch('public.attack_boss(text)', $a$select * from public.boss_damage where generation = b.generation loop$a$, $b$select * from public.boss_damage where generation = b.generation order by character_id loop$b$);

-- ------------------------------------------------------------------ time away is worked out once

select pg_temp.patch('public.sync_core()', $a$  if c.id is not null then perform public.night_watch(c.id); end if;   /* v0271 */$a$, $b$  if c.id is not null then
    perform public.heroes_lock(array[c.id]);   /* v0396: one replay at a time; the second one finds the work done */
    perform public.night_watch(c.id);   /* v0271 */
  end if;$b$);
select pg_temp.patch('public.gather_finish(uuid)', $a$begin
  select coalesce((ch.gather_run$a$, $b$begin
  perform public.heroes_lock(array[cid]);   /* v0396 */
  select coalesce((ch.gather_run$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)', $a$begin
  select * into c from public.characters where id = cid;$a$, $b$begin
  select * into c from public.characters where id = cid for no key update;   /* v0396 */$b$);
select pg_temp.patch('public.gather_stop_for(uuid)', $a$begin
  if not exists$a$, $b$begin
  perform public.heroes_lock(array[cid]);   /* v0396 */
  if not exists$b$);
-- The heartbeat keeps the night watch too. It looks without a lock and takes the hero only when something is about to happen.
select pg_temp.patch('public.night_watch(uuid)', $a$public.hp_at(cid, now()) <= 0 then
    if c.action = 'gather' then  /* v0277 */$a$, $b$public.hp_at(cid, now()) <= 0 then
    select * into c from public.characters where id = cid for no key update;   /* v0396 */
    if public.hero_gloom(c) <= 0 or coalesce(c.action, '') not in ('', 'hunt', 'gather') or public.hp_at(cid, now()) > 0 then return; end if;
    if c.action = 'gather' then  /* v0277 */$b$);
select pg_temp.patch('public.night_watch(uuid)', $a$  if now() < c.prowl_at then return; end if;
$a$, $b$  if now() < c.prowl_at then return; end if;
  select * into c from public.characters where id = cid for no key update;   /* v0396 */
  if c.prowl_at is null or now() < c.prowl_at or c.action is not null or c.auto_monster is not null then return; end if;
$b$);

-- ------------------------------------------------------------------ points are spent once

select pg_temp.patch('public.allocate_stat_v0215(text, integer)', $a$declare c public.characters;$a$, $b$declare c public.characters; n int;$b$);
select pg_temp.patch('public.allocate_stat_v0215(text, integer)', $a$  if p_stat not in$a$, $b$  if p_stat is null or p_stat not in$b$);
select pg_temp.patch('public.allocate_stat_v0215(text, integer)', $a$  if p_amount < 1 or p_amount > c.stat_points then$a$, $b$  if p_amount is null or p_amount < 1 or p_amount > c.stat_points then$b$);
select pg_temp.patch('public.allocate_stat_v0215(text, integer)', $a$stat_points = stat_points - $1 where id = $2',
                 p_stat, p_stat)
    using p_amount, c.id;$a$, $b$stat_points = stat_points - $1 where id = $2 and stat_points >= $1',
                 p_stat, p_stat)
    using p_amount, c.id;
  get diagnostics n = row_count;  /* v0396 */
  if n = 0 then raise exception 'Not enough stat points' using detail = public.err_ev('e_not_enough_stat_points', '[]'::jsonb); end if;$b$);

-- ------------------------------------------------------------------ 3. auctions and trades

-- A piece with runes inside is not for sale: the runes are the hero's own (mail, vault and chest refuse it already).
select pg_temp.patch('public.auction_list_core(bigint, integer)', $a$  select * into t from public.item_templates where id = i.item_id;
  fee :=$a$, $b$  if exists (select 1 from public.character_runes where socketed_in = i.id) then  /* v0396 */
    raise exception 'Take the runes out first' using detail = public.err_ev('e_item_has_runes', '[]'::jsonb);
  end if;
  select * into t from public.item_templates where id = i.item_id;
  fee :=$b$);
select pg_temp.patch('public.auction_list_core(bigint, integer)', $a$delete from public.inventory where id = i.id;$a$, $b$perform public.inv_take(c.id, array[i.id]);$b$);

-- Buyer and seller are locked together, by id, before the listing. The seller's purse has the same ceiling as everywhere.
create or replace function public.auction_buy(p_listing bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); g0 bigint;
begin
  perform public.heroes_lock(array[c.id, (select seller_id from public.auction_listings where id = p_listing)]);  /* v0396 */
  perform public.city_gate_check(c.id);
  g0 := (select gold from public.characters where id = c.id);
  perform public.auction_buy_untaxed(p_listing);
  perform public.city_tax(c.id, g0 - (select gold from public.characters where id = c.id), 'auction_tax');
end $$;
select pg_temp.patch('public.auction_buy_core(bigint)', $a$  c := public.my_character();
  if c.id is null then$a$, $b$  perform public.heroes_lock(array[(public.my_character()).id, (select seller_id from public.auction_listings where id = p_listing)]);  /* v0396 */
  c := public.my_character();
  if c.id is null then$b$);
select pg_temp.patch('public.auction_buy_core(bigint)', $a$set gold = gold + (l.price - cut) where id = l.seller_id;$a$, $b$set gold = least(2147483647, gold::bigint + (l.price - cut))::int where id = l.seller_id;  /* v0396 */$b$);
select pg_temp.patch('public.auction_buy_resource(bigint, integer)', $a$  perform public.city_gate_check(c.id);
  g0 := c.gold;$a$, $b$  perform public.heroes_lock(array[c.id, (select seller_id from public.resource_listings where id = p_listing)]);  /* v0396 */
  perform public.city_gate_check(c.id);
  g0 := (select gold from public.characters where id = c.id);$b$);

-- An outbid hero gets the gold back in the same step: both are locked before the lot.
create or replace function public.junk_bid_hero(p_hour bigint, p_slot int) returns public.characters
language plpgsql security definer set search_path = public as $$
declare me uuid := (public.my_character()).id;
begin
  perform public.heroes_lock(array[me, (select bidder from public.junk_stock where city = public.junk_city(me) and hour = p_hour and slot = p_slot)]);
  return public.city_require('junk');
end $$;
revoke all on function public.junk_bid_hero(bigint, int) from public, anon, authenticated;
select pg_temp.patch('public.junk_bid(bigint, integer, integer)', $a$declare
  c public.characters := public.city_require('junk');$a$, $b$declare
  c public.characters := public.junk_bid_hero(p_hour, p_slot);  /* v0396 */$b$);

-- From here on this file changes tables. Every request of the game reads its hero first, so whoever holds this table waits for nobody
-- else later on. It takes a fraction of a second.
do $$ begin lock table public.characters in access exclusive mode; end $$;

-- A trade closes on the offer that both have seen. Each side's offer has a stamp: what lies in it, and in what state every piece is.
alter table public.trades add column if not exists a_stamp text, add column if not exists b_stamp text,
  add column if not exists a_moved timestamptz not null default '-infinity', add column if not exists b_moved timestamptz not null default '-infinity';

create or replace function public.trade_side_stamp(p_items bigint[], p_gold int, p_goods jsonb) returns text
language plpgsql stable security definer set search_path = public as $$
begin
  return md5(concat_ws('|', p_gold, p_goods::text, p_items::text, (select string_agg(to_jsonb(i)::text, '|' order by i.id) from public.inventory i where i.id = any(p_items))));
end $$;
-- The stamp of the whole table, as it lies there now. The client shows an offer and says with "accept" which one it showed.
create or replace function public.trade_stamp(t public.trades) returns text
language plpgsql stable security definer set search_path = public as $$
begin
  return left(md5(t.id || public.trade_side_stamp(t.a_items, t.a_gold, t.a_goods) || public.trade_side_stamp(t.b_items, t.b_gold, t.b_goods)), 16);
end $$;
-- Compares the offers with what was written down last. Anything new clears both accepts and starts that side's clock.
create or replace function public.trade_touch(t public.trades) returns public.trades
language plpgsql security definer set search_path = public as $$
declare sa text := public.trade_side_stamp(t.a_items, t.a_gold, t.a_goods); sb text := public.trade_side_stamp(t.b_items, t.b_gold, t.b_goods); none text := public.trade_side_stamp('{}', 0, '{}'); r public.trades;
begin
  if sa = coalesce(t.a_stamp, none) and sb = coalesce(t.b_stamp, none) then return t; end if;
  update public.trades set a_stamp = sa, b_stamp = sb, a_ok = false, b_ok = false, updated_at = now(),
         a_moved = case when sa <> coalesce(t.a_stamp, none) then now() else a_moved end,
         b_moved = case when sb <> coalesce(t.b_stamp, none) then now() else b_moved end
   where id = t.id and status = 'open' returning * into r;
  return case when r.id is null then t else r end;
end $$;
revoke all on function public.trade_side_stamp(bigint[], int, jsonb), public.trade_stamp(public.trades), public.trade_touch(public.trades) from public, anon, authenticated;

select pg_temp.patch('public.trade_json(trades, uuid)', $a$    'updated_at', t.updated_at,$a$, $b$    'stamp', public.trade_stamp(t),  /* v0396 */
    'updated_at', t.updated_at,$b$);
select pg_temp.patch(f, $a$  return public.trade_json(t, c.id);
end $a$, $b$  t := public.trade_touch(t);  /* v0396 */
  return public.trade_json(t, c.id);
end $b$)
  from unnest(array['public.trade_set(bigint, bigint[], integer)', 'public.trade_set_goods(bigint, jsonb)']::regprocedure[]) f;
select pg_temp.patch('public.trade_set(bigint, bigint[], integer)', $a$   where i.id is null or i.character_id <> c.id or i.equipped or i.locked;$a$, $b$   where i.id is null or i.character_id <> c.id or i.equipped or i.locked
      or exists (select 1 from public.character_runes cr where cr.socketed_in = i.id);  /* v0396 */$b$);
select pg_temp.patch('public.trade_set(bigint, bigint[], integer)', $a$'You can''t trade these (worn, locked or gone): %', bad using detail = public.err_ev('e_can_t_trade_these',$a$, $b$'You can''t trade these (worn, locked, holding runes or gone): %', bad using detail = public.err_ev('e_trade_bad_items',$b$);
-- The open window asks every few seconds: a piece that was changed while it lies on the table shows up here, and clears the accepts.
select pg_temp.patch('public.trade_state()', $a$  return json_build_object($a$, $b$  if t.id is not null then  /* v0396 */
    perform 1 from public.trades where id = t.id and status = 'open' for update skip locked;
    if found then select * into t from public.trades where id = t.id; t := public.trade_touch(t); end if;
  end if;
  return json_build_object($b$);
-- A trade that somebody works on right now has not expired.
create or replace function public.trade_expire() returns void
language sql security definer set search_path = public as $$
  update public.trades set status = 'cancelled', closed_at = now()
   where id in (select id from public.trades where status = 'open' and updated_at < now() - public.trade_ttl() for update skip locked)
$$;

-- p_seen: the stamp of the offer on the player's screen. A client from before 0.39.6 does not send one; its window may be a few
-- seconds behind, so its accept counts only when the other side has left their offer alone for that long.
drop function if exists public.trade_accept(bigint);
create or replace function public.trade_accept(p_trade bigint, p_seen text default null) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.trades; t0 public.trades; ca public.characters; cb public.characters; n int;
begin
  c := public.my_character();
  select * into t from public.trades where id = p_trade and status = 'open' and (a = c.id or b = c.id) for update;
  if t.id is null then raise exception 'That trade is gone' using detail = public.err_ev('e_that_trade_gone', '[]'::jsonb); end if;
  if not t.b_joined then raise exception 'Wait for them to join the trade' using detail = public.err_ev('e_wait_for_them_join', '[]'::jsonb); end if;
  -- From here on nobody else touches the two heroes or the pieces on the table.
  perform public.heroes_lock(array[t.a, t.b]);
  perform 1 from public.inventory where id = any(t.a_items || t.b_items) order by id for update;
  t0 := t; t := public.trade_touch(t);
  if p_seen is null and (t.a_stamp, t.b_stamp) is not distinct from (t0.a_stamp, t0.b_stamp) then
    if (case when t.a = c.id then t.b_moved else t.a_moved end) > now() - interval '8 seconds' then
      raise exception 'The offer has just changed. Look at it again before you accept.' using detail = public.err_ev('e_trade_changed', '[]'::jsonb);
    end if;
  elsif p_seen is distinct from public.trade_stamp(t) then
    -- Not an error: what trade_touch() cleared must stay cleared. The answer carries the offer as it is now, and why.
    return (public.trade_json(t, c.id)::jsonb || jsonb_build_object('refused', jsonb_build_object('message', 'The offer has just changed. Look at it again before you accept.',
      'details', public.err_ev('e_trade_changed', '[]'::jsonb))))::json;
  end if;
  if t.a = c.id then t.a_ok := true; else t.b_ok := true; end if;
  update public.trades set a_ok = t.a_ok, b_ok = t.b_ok, updated_at = now() where id = t.id;
  if not (t.a_ok and t.b_ok) then return public.trade_json(t, c.id); end if;

  -- Both said yes: check everything again, then swap.
  select * into ca from public.characters where id = t.a;
  select * into cb from public.characters where id = t.b;
  if ca.location is distinct from cb.location then raise exception 'You must stand in the same place to trade' using detail = public.err_ev('e_must_stand_in_same', '[]'::jsonb); end if;
  if ca.gold < t.a_gold or cb.gold < t.b_gold then raise exception 'Not enough gold on one side' using detail = public.err_ev('e_not_enough_gold_on', '[]'::jsonb); end if;
  if (select count(*) from public.inventory i where i.id = any(t.a_items) and i.character_id = t.a and not i.equipped and not i.locked
        and not exists (select 1 from public.character_runes cr where cr.socketed_in = i.id)) <> cardinality(t.a_items)
     or (select count(*) from public.inventory i where i.id = any(t.b_items) and i.character_id = t.b and not i.equipped and not i.locked
        and not exists (select 1 from public.character_runes cr where cr.socketed_in = i.id)) <> cardinality(t.b_items) then
    update public.trades set a_ok = false, b_ok = false, updated_at = now() where id = t.id returning * into t;
    return (public.trade_json(t, c.id)::jsonb || jsonb_build_object('refused', jsonb_build_object('message', 'An item changed (worn, locked or gone). Check the offer again.',
      'details', public.err_ev('e_item_changed_worn_locked', '[]'::jsonb))))::json;
  end if;
  n := public.bag_used(t.a) - cardinality(t.a_items) + cardinality(t.b_items);
  if n > public.bag_capacity(t.a) then raise exception '%''s bag is too full', ca.name using detail = public.err_ev('e_bag_too_full', jsonb_build_array(ca.name)); end if;
  n := public.bag_used(t.b) - cardinality(t.b_items) + cardinality(t.a_items);
  if n > public.bag_capacity(t.b) then raise exception '%''s bag is too full', cb.name using detail = public.err_ev('e_bag_too_full', jsonb_build_array(cb.name)); end if;

  perform public.trade_goods_swap(t);  /* v0327 goods */
  update public.inventory set character_id = case when character_id = t.a then t.b else t.a end
   where (id = any(t.a_items) and character_id = t.a) or (id = any(t.b_items) and character_id = t.b);
  get diagnostics n = row_count;
  if n <> cardinality(t.a_items) + cardinality(t.b_items) then
    raise exception 'An item changed (worn, locked or gone). Check the offer again.' using detail = public.err_ev('e_item_changed_worn_locked', '[]'::jsonb);
  end if;
  update public.characters set gold = gold - t.a_gold + t.b_gold where id = t.a;
  update public.characters set gold = gold - t.b_gold + t.a_gold where id = t.b;
  update public.trades set status = 'done', closed_at = now() where id = t.id returning * into t;
  perform public.write_log(t.a, 'loot', format('Trade with %s done: you gave %s item(s), %s stack(s) of goods and %s gold, got %s item(s), %s stack(s) of goods and %s gold.',
    cb.name, cardinality(t.a_items), (select count(*) from jsonb_object_keys(t.a_goods)), t.a_gold,
    cardinality(t.b_items), (select count(*) from jsonb_object_keys(t.b_goods)), t.b_gold));  /* v0327 */
  perform public.write_log(t.b, 'loot', format('Trade with %s done: you gave %s item(s), %s stack(s) of goods and %s gold, got %s item(s), %s stack(s) of goods and %s gold.',
    ca.name, cardinality(t.b_items), (select count(*) from jsonb_object_keys(t.b_goods)), t.b_gold,
    cardinality(t.a_items), (select count(*) from jsonb_object_keys(t.a_goods)), t.a_gold));  /* v0327 */
  return public.trade_json(t, c.id);
end $$;
revoke all on function public.trade_accept(bigint, text) from public, anon;
grant execute on function public.trade_accept(bigint, text) to authenticated;

-- ------------------------------------------------------------------ 4. nothing gets lost on the way

-- A guild that ends gives back the gold of its open orders (disbanded, or left by its last member).
create or replace function public.guild_orders_refund() returns trigger
language plpgsql security definer set search_path = public as $$
declare x record;
begin
  perform public.heroes_lock(array(select poster from public.guild_orders where guild_id = old.id and status = 'open'));
  perform 1 from public.guild_orders where guild_id = old.id and status = 'open' order by id for update;
  for x in select poster, sum(gold - paid) back from public.guild_orders where guild_id = old.id and status = 'open' group by poster order by poster loop
    update public.characters set gold = least(2147483647, gold::bigint + x.back)::int where id = x.poster;
    if x.back > 0 then perform public.write_log(x.poster, 'info', format('The guild is gone. The %s gold you had put aside for your orders is back.', x.back)); end if;
  end loop;
  update public.guild_orders set status = 'cancelled', closed_at = now() where guild_id = old.id and status = 'open';
  return old;
end $$;
revoke all on function public.guild_orders_refund() from public, anon, authenticated;
drop trigger if exists guild_orders_refund on public.guilds;
create trigger guild_orders_refund before delete on public.guilds for each row execute function public.guild_orders_refund();

-- How many more of this medicine fit on a hero's belt (pouch_clamp cuts off the rest without a word).
create or replace function public.belt_room(cid uuid, p_cons text) returns int
language sql stable security definer set search_path = public as $$
  select case when exists (select 1 from public.characters ch join public.admins a on a.user_id = ch.user_id where ch.id = cid) then 1000000
    else greatest(0, (select carry from public.belt_stats(cid)) - coalesce((select qty from public.character_consumables where character_id = cid and consumable_id = p_cons), 0)) end
$$;
revoke all on function public.belt_room(uuid, text) from public, anon, authenticated;

-- An order for medicine takes what the poster can carry now, and pays for that. The rest of the order stays open.
select pg_temp.patch('public.order_fill(bigint, integer)', $a$  c := public.my_character();
  if c.id is null then$a$, $b$  perform public.heroes_lock(array[(public.my_character()).id, (select poster from public.guild_orders where id = p_id)]);  /* v0396 */
  c := public.my_character();
  if c.id is null then$b$);
select pg_temp.patch('public.order_fill(bigint, integer)', $a$  if public.order_have(c.id, o) < q then$a$, $b$  if o.kind = 'consumable' then  /* v0396 */
    q := least(q, public.belt_room(o.poster, o.what));
    if q < 1 then raise exception 'The belt of % is full. They must use some of it first', o.poster_name using detail = public.err_ev('e_order_belt_full', jsonb_build_array(o.poster_name)); end if;
  end if;
  if public.order_have(c.id, o) < q then$b$);
select pg_temp.patch('public.order_fill(bigint, integer)', $a$       order by (i.maker_id = c.id) desc, i.quality_mult desc, i.id limit q) t;$a$, $b$       order by (i.maker_id = c.id) desc, i.quality_mult desc, i.id limit q for update of i) t;
    if coalesce(cardinality(ids), 0) <> q then  /* v0396 */
      raise exception 'You have % of %', coalesce(cardinality(ids), 0), o.what_name using detail = public.err_ev('e_order_short', jsonb_build_array(coalesce(cardinality(ids), 0), o.what_name));
    end if;$b$);
select pg_temp.patch('public.order_fill(bigint, integer)', $a$delete from public.inventory where id = any(ids);$a$, $b$perform public.inv_take(c.id, ids);$b$);

-- The Junk Dealer: what does not fit is not paid for. A winner who is busy at this very moment gets the lot with the next look.
create or replace function public.junk_settle() returns integer
language plpgsql security definer set search_path = public as $$
declare s public.junk_stock; iid bigint; n int := 0; got int; back int;
begin
  for s in select * from public.junk_stock
            where bidder is not null and not settled and ends_at <= now()
            order by ends_at for update skip locked loop
    perform 1 from public.characters where id = s.bidder for no key update skip locked;  /* v0396: never wait for a hero with a lot in hand */
    continue when not found;
    got := s.qty; back := 0;
    if s.kind in ('oddity', 'find', 'crafted', 'tool') then
      iid := public.roll_item(s.bidder, s.ref);
      if iid is not null and s.kind in ('oddity', 'find') and public.rnd() < (case when s.kind = 'oddity' then 0.35 else 0.25 end) then
        perform public.curse_item(iid);
      end if;
    elsif s.kind = 'consumable' then
      got := least(s.qty, public.belt_room(s.bidder, s.ref));  /* v0396 */
      if got > 0 then
        insert into public.character_consumables (character_id, consumable_id, qty) values (s.bidder, s.ref, got)
        on conflict (character_id, consumable_id) do update set qty = public.character_consumables.qty + excluded.qty;
      end if;
    else
      got := public.res_add(s.bidder, s.ref, s.qty);
    end if;
    update public.junk_stock set settled = true where city = s.city and hour = s.hour and slot = s.slot;
    perform public.write_log(s.bidder, 'loot',
      format('You win %s at the Junk Dealer''s auction in %s for %s gold.', public.junk_lot_name(s),
        coalesce((select name from public.zones where id = s.city), 'Hearthmoor'), s.bid));
    if got < s.qty then  /* v0396 */
      back := floor(s.bid::numeric * (s.qty - got) / s.qty)::int;
      update public.characters set gold = least(2147483647, gold::bigint + back)::int where id = s.bidder;
      perform public.write_log(s.bidder, 'info', format('You had room for %s of %s. The Junk Dealer keeps the rest and gives you %s gold back.', got, s.qty, back));
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;

-- An order of the town takes the pieces it counted.
select pg_temp.patch('public.town_order_fill(bigint)', $a$delete from public.inventory where id = any(ids) and character_id = c.id;$a$, $b$perform public.inv_take(c.id, ids);  /* v0396 */$b$);

-- Shipyards: the old parts must fit into the bag, or nothing is taken apart.
create or replace function public.res_back(cid uuid, p_res text, p_n int) returns void
language plpgsql security definer set search_path = public as $$
declare room int := public.res_cap(cid) - public.res_used(cid);
begin
  if p_n is null or p_n <= 0 then return; end if;
  if room < p_n then raise exception 'Your resource bag needs room for % more', p_n using detail = public.err_ev('e_mail_res_full', jsonb_build_array(p_n)); end if;
  perform public.res_add(cid, p_res, p_n);
end $$;
revoke all on function public.res_back(uuid, text, int) from public, anon, authenticated;
select pg_temp.patch('public.ship_break(bigint)', $a$n int; early boolean;
begin$a$, $b$n int; early boolean; back int := 0; room int := public.res_cap(c.id) - public.res_used(c.id);
begin$b$);
select pg_temp.patch('public.ship_break(bigint)', $a$elsif n > 0 then perform public.res_add(c.id, r, n); end if;
  end loop;
  if s.guns is not null then perform public.res_add(c.id, s.gun_metal,$a$, $b$elsif n > 0 then back := back + n; perform public.res_add(c.id, r, n); end if;
  end loop;
  if s.guns is not null then back := back + floor(public.ship_gun_count(s.hull, s.guns) * public.ct('ship_gun_bars') / 2)::int; perform public.res_add(c.id, s.gun_metal,$b$);
select pg_temp.patch('public.ship_break(bigint)', $a$  perform set_config('tv.restore', '', true);
  if early and$a$, $b$  perform set_config('tv.restore', '', true);
  if back > room then raise exception 'Your resource bag needs room for % more', back using detail = public.err_ev('e_mail_res_full', jsonb_build_array(back)); end if;  /* v0396 */
  if early and$b$);
select pg_temp.patch('public.ship_refit(bigint, text, text)', $a$perform public.res_add(c.id, old, back);$a$, $b$perform public.res_back(c.id, old, back);  /* v0396 */$b$);
select pg_temp.patch('public.ship_arm(bigint, text, text)', $a$perform public.res_add(c.id, s.gun_metal, back);$a$, $b$perform public.res_back(c.id, s.gun_metal, back);  /* v0396 */$b$);

-- ------------------------------------------------------------------ 5. one-time repair, and the net

-- What a repair changed, and what it was before. For the keepers only.
create table if not exists public.eco_repairs (
  id bigint generated always as identity primary key, at timestamptz not null default now(), version text not null, what text not null, ref text not null, before jsonb, after jsonb);
alter table public.eco_repairs enable row level security;
revoke all on public.eco_repairs from public, anon, authenticated;

do $$
declare x record; j jsonb; k text; v numeric;
begin
  -- Runes in a piece that now belongs to somebody else go back to their owner's bag of runes.
  for x in select r.id, r.character_id, r.socketed_in, i.character_id holder from public.character_runes r join public.inventory i on i.id = r.socketed_in where i.character_id <> r.character_id order by r.id for update of r loop
    update public.character_runes set socketed_in = null, pos = null where id = x.id;
    insert into public.eco_repairs (version, what, ref, before) values ('0.39.6', 'rune_home', x.id::text, to_jsonb(x));
  end loop;
  -- A piece has the stats of the runes that are in it, no others.
  for x in select i.id, i.character_id, i.bonus, i.rune_bonus from public.inventory i
            where coalesce(i.rune_bonus, '{}'::jsonb) <> '{}'::jsonb and not exists (select 1 from public.character_runes r where r.socketed_in = i.id and r.character_id = i.character_id) order by i.id loop
    perform public.rune_sync(x.id);
    insert into public.eco_repairs (version, what, ref, before, after) select '0.39.6', 'item_runes', x.id::text, to_jsonb(x), jsonb_build_object('bonus', i.bonus, 'rune_bonus', i.rune_bonus) from public.inventory i where i.id = x.id;
  end loop;
  -- The same for pieces that lie in an open auction: the buyer must see what they get.
  for x in select l.id, l.item from public.auction_listings l where l.status = 'open' and jsonb_typeof(l.item -> 'rune_bonus') = 'object' and l.item -> 'rune_bonus' <> '{}'::jsonb order by l.id for update loop
    j := case when jsonb_typeof(x.item -> 'bonus') = 'object' then x.item -> 'bonus' else '{}'::jsonb end;
    for k, v in select key, value::numeric from jsonb_each_text(x.item -> 'rune_bonus') loop
      continue when not j ? k;
      if abs((j ->> k)::numeric - v) < 0.00005 then j := j - k; else j := j || jsonb_build_object(k, round((j ->> k)::numeric - v, 4)); end if;
    end loop;
    update public.auction_listings set item = item || jsonb_build_object('bonus', j, 'rune_bonus', '{}'::jsonb) where id = x.id;
    insert into public.eco_repairs (version, what, ref, before, after) values ('0.39.6', 'listing_runes', x.id::text, x.item, jsonb_build_object('bonus', j));
  end loop;
  -- Free points never go below none. What was short is written down and forgiven: the keepers may decide otherwise for a hero.
  for x in select id, name, level, stat_points from public.characters where stat_points < 0 order by id for update loop
    update public.characters set stat_points = 0 where id = x.id;
    insert into public.eco_repairs (version, what, ref, before) values ('0.39.6', 'points', x.id::text, to_jsonb(x));
  end loop;
end $$;

-- (bonus_perk_points has none: the game only ever adds to it, and a keeper may take a point back by hand.)
-- "not valid": old rows are not read now (no long lock); every write from here on is checked.
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'characters_stat_points_ok' and conrelid = 'public.characters'::regclass) then
    alter table public.characters add constraint characters_stat_points_ok check (stat_points >= 0) not valid;
  end if;
end $$;

-- ---- Ukrainian (written by scripts/l10n0304/gen.mjs) ----
-- Interface, patch notes and journal lines (12)
with t(k, uk, src) as (values
  ('. The swap happens when you both accept the same offer; any change clears both accepts. When their offer changes, Accept rests for two seconds, so that you can look first.', '. Обмін відбувається, коли обоє погодилися на ту саму пропозицію; будь-яка зміна скасовує обидві згоди. Коли змінюється чужа пропозиція, кнопка згоди на дві секунди завмирає, щоб ви встигли все роздивитися.', '. The swap happens when you both accept the same offer; any change clears both accepts. When their offer changes, Accept rests for two seconds, so that you can look first.'),
  ('You are the last member. Leaving disbands {0}: its treasury and everything in the storehouse are gone. Leave?', 'Ви останній учасник. Якщо ви вийдете, гільдії {0} не стане, а її скарбниця й усе, що є на складі, пропадуть. Вийти?', 'You are the last member. Leaving disbands {0}: its treasury and everything in the storehouse are gone. Leave?'),
  ('Disband {0} for good? Every member is let go. The treasury, everything in the storehouse and the founding fee are gone; gold set aside for open orders goes back to those who posted them.', 'Розпустити гільдію {0} назавжди? Усі учасники залишаться без гільдії. Скарбниця, усе, що є на складі, і плата за заснування пропадуть; золото, відкладене на відкриті замовлення, повернеться тим, хто їх розмістив.', 'Disband {0} for good? Every member is let go. The treasury, everything in the storehouse and the founding fee are gone; gold set aside for open orders goes back to those who posted them.'),
  ('The guild is gone. The {0} gold you had put aside for your orders is back.', 'Гільдії більше немає. Золото, яке ви відклали на свої замовлення, повернулося до вас: {0}.', 'The guild is gone. The {0} gold you had put aside for your orders is back.'),
  ('You had room for {0} of {1}. The Junk Dealer keeps the rest and gives you {2} gold back.', 'Вам вистачило місця лише на {0} з {1}. Решту Лахмітник лишає собі й повертає вам золото: {2}.', 'You had room for {0} of {1}. The Junk Dealer keeps the rest and gives you {2} gold back.'),
  ('Steady Hands', 'Певна рука', 'Steady Hands'),
  ('Every sale, trade, craft and spent point counts exactly once now, also when the connection stutters or the game is open in two windows. If two of your actions arrive together, the second one waits its turn for a moment.', 'Кожен продаж, обмін, виріб і кожне витрачене очко тепер рахуються рівно один раз, навіть коли зв''язок переривається або гра відкрита у двох вікнах. Якщо дві ваші дії надходять разом, друга трохи зачекає на свою чергу.', 'Every sale, trade, craft and spent point counts exactly once now, also when the connection stutters or the game is open in two windows. If two of your actions arrive together, the second one waits its turn for a moment.'),
  ('A trade closes only on the offer you have seen. When the other side changes theirs, both accepts are cleared, and Accept rests for two seconds so that you can look first.', 'Обмін відбувається лише за тією пропозицією, яку ви бачили. Коли інша сторона змінює свою, обидві згоди скасовуються, а кнопка згоди на дві секунди завмирає, щоб ви встигли все роздивитися.', 'A trade closes only on the offer you have seen. When the other side changes theirs, both accepts are cleared, and Accept rests for two seconds so that you can look first.'),
  ('Take the runes out of a piece before you list it at the auction or put it into a trade. Runes that had stayed in a piece somebody else owns are back with the hero they belong to, and gear shows only the stats of the runes that are really in it.', 'Перш ніж виставити річ на аукціон або запропонувати її на обмін, вийміть із неї руни. Руни, що лишилися в чужих речах, повернулися до своїх господарів, а спорядження показує лише властивості тих рун, які в ньому справді є.', 'Take the runes out of a piece before you list it at the auction or put it into a trade. Runes that had stayed in a piece somebody else owns are back with the hero they belong to, and gear shows only the stats of the runes that are really in it.'),
  ('When a guild ends, the gold set aside for its open orders goes back to those who posted them. The question before you disband a guild says what is lost.', 'Коли гільдія припиняє існувати, золото, відкладене на її відкриті замовлення, повертається тим, хто їх розмістив. Перш ніж розпустити гільдію, гра скаже, що саме пропаде.', 'When a guild ends, the gold set aside for its open orders goes back to those who posted them. The question before you disband a guild says what is lost.'),
  ('Medicine that does not fit on the belt is no longer lost: an order takes and pays for what fits, and the Junk Dealer gives back the gold for the rest.', 'Ліки, що не вміщаються на пояс, більше не пропадають: замовлення бере й оплачує лише те, що влізло, а Лахмітник повертає золото за решту.', 'Medicine that does not fit on the belt is no longer lost: an order takes and pays for what fits, and the Junk Dealer gives back the gold for the rest.'),
  ('Breaking up a ship, or giving it other parts or guns, waits until your Resource Bag has room for the materials that come back.', 'Розібрати корабель або замінити його частини чи гармати можна лише тоді, коли в Сумці ресурсів є місце для матеріалів, що повертаються.', 'Breaking up a ship, or giving it other parts or guns, waits until your Resource Bag has room for the materials that come back.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.39.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (5)
with t(k, uk, src) as (values
  ('e_bag_changed', 'Річ у вашій сумці змінилася. Погляньте на неї ще раз.', 'An item in your bag has changed. Look at it again.'),
  ('e_item_has_runes', 'Спершу вийміть руни', 'Take the runes out first'),
  ('e_trade_bad_items', 'Цим не можна обмінюватися (одягнене, замкнене, з рунами всередині або вже зникло): {0}', 'You can''t trade these (worn, locked, holding runes or gone): {0}'),
  ('e_trade_changed', 'Пропозиція щойно змінилася. Перегляньте її, перш ніж погоджуватися.', 'The offer has just changed. Look at it again before you accept.'),
  ('e_order_belt_full', 'Пояс героя {0} повний. Спершу треба щось із нього використати', 'The belt of {0} is full. They must use some of it first')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.39.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
