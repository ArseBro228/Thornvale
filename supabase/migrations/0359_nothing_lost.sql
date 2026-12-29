-- Nothing a hero made or earned is thrown away for lack of room.
--
-- A workshop job checked for room a second time when it ended. A piece that arrived in between (a lot won at the Junk
-- Dealer, a parcel, a purchase) made that check fail, and the whole job was thrown away. Now the job always comes out:
--   1. what does not fit waits in pending_goods (pieces whole, materials and pouch things by number);
--   2. it arrives by itself at the next look at the hero with room for it (sync), oldest first;
--   3. the state says how many bag slots are spoken for and what is waiting.
-- A Royal task's reward waits the same way. What monsters and gathering drop is as before.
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

-- ---- 1. Where it waits
create table if not exists public.pending_goods (
  id bigint generated always as identity primary key,
  character_id uuid not null references public.characters(id) on delete cascade,
  kind text not null check (kind in ('item', 'resource', 'consumable')),
  item jsonb not null default '{}'::jsonb,  -- a whole row of inventory, for a piece ({} otherwise: "Download my data" reads into it)
  ref text,                            -- the material or pouch thing
  qty integer not null default 1 check (qty > 0),
  source text not null,
  fresh boolean not null default false,  -- a material that still counts as the hero's own work when it arrives
  prof text,
  created_at timestamptz not null default now(),
  constraint pending_goods_what check (case when kind = 'item' then item ? 'id' else ref is not null end)
);
create index if not exists pending_goods_hero on public.pending_goods (character_id, id);
alter table public.pending_goods enable row level security;     -- no rule: players see it through their state
revoke all on public.pending_goods from public, anon, authenticated;

create or replace function public.goods_keep(cid uuid, p_kind text, p_ref text, p_qty integer, p_source text, p_fresh boolean default false, p_prof text default null)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if coalesce(p_qty, 0) <= 0 then return; end if;
  update public.pending_goods set qty = qty + p_qty
   where character_id = cid and kind = p_kind and ref = p_ref and source = p_source and fresh = p_fresh and prof is not distinct from p_prof;
  if not found then
    insert into public.pending_goods (character_id, kind, ref, qty, source, fresh, prof) values (cid, p_kind, p_ref, p_qty, p_source, p_fresh, p_prof);
  end if;
end $$;

-- A piece leaves the bag for the waiting list, with everything it has.
create or replace function public.goods_keep_item(cid uuid, p_inv bigint, p_source text)
returns boolean language plpgsql security definer set search_path to 'public' as $$
declare j jsonb;
begin
  perform public.heroes_lock(array[cid]);
  select to_jsonb(i) into j from public.inventory i where i.id = p_inv and i.character_id = cid and not i.equipped;
  if j is null then return false; end if;
  insert into public.pending_goods (character_id, kind, item, source) values (cid, 'item', j, p_source);
  perform public.inv_take(cid, array[p_inv], true);
  return true;
end $$;

-- Of the pieces just made, as many as the bag is over by.
create or replace function public.goods_keep_over(cid uuid, p_ids bigint[], p_source text)
returns integer language plpgsql security definer set search_path to 'public' as $$
declare over integer := public.bag_used(cid) - public.bag_capacity(cid); x bigint; n integer := 0;
begin
  if over <= 0 then return 0; end if;
  for x in select u from unnest(p_ids) u order by u desc limit over loop
    if public.goods_keep_item(cid, x, p_source) then n := n + 1; end if;
  end loop;
  return n;
end $$;

-- Materials: into the Resource Bag as far as it goes, the rest waits. Answers how many went in.
create or replace function public.goods_res(cid uuid, p_res text, p_qty integer, p_source text, p_fresh boolean default false, p_prof text default null)
returns integer language plpgsql security definer set search_path to 'public' as $$
declare got integer;
begin
  if p_fresh then got := public.res_gain(cid, p_res, p_qty, p_prof);
  else got := public.res_add(cid, p_res, p_qty); end if;
  if got < p_qty then perform public.goods_keep(cid, 'resource', p_res, p_qty - got, p_source, p_fresh, p_prof); end if;
  return got;
end $$;

-- ---- 2. It arrives when there is room
create or replace function public.goods_deliver(cid uuid)
returns integer language plpgsql security definer set search_path to 'public' as $$
declare g public.pending_goods; i public.inventory; t public.item_templates; room integer; got integer; n integer := 0; names text[] := '{}';
begin
  if not exists (select 1 from public.pending_goods where character_id = cid) then return 0; end if;
  perform public.heroes_lock(array[cid]);
  room := public.bag_capacity(cid) - public.bag_used(cid);
  for g in select * from public.pending_goods where character_id = cid order by id for update loop
    if g.kind = 'item' then
      continue when room <= 0;
      delete from public.pending_goods where id = g.id;   -- first, so that one piece can never arrive twice
      perform public.inv_restore(g.item, cid);
      room := room - 1;
      select * into i from public.inventory where id = (g.item ->> 'id')::bigint;
      select * into t from public.item_templates where id = i.item_id;
      names := names || public.inv_name(i, t);
    else
      if g.kind = 'consumable' then
        got := least(g.qty, public.belt_room(cid, g.ref));
        if got > 0 then
          insert into public.character_consumables (character_id, consumable_id, qty) values (cid, g.ref, got)
          on conflict (character_id, consumable_id) do update set qty = public.character_consumables.qty + excluded.qty;
        end if;
      elsif g.fresh then got := public.res_gain(cid, g.ref, g.qty, g.prof);
      else got := public.res_add(cid, g.ref, g.qty);
      end if;
      continue when got <= 0;
      if got >= g.qty then delete from public.pending_goods where id = g.id;
      else update public.pending_goods set qty = qty - got where id = g.id; end if;
      names := names || format('%s × %s', got, coalesce((select name from public.consumables where g.kind = 'consumable' and id = g.ref),
                                                        (select name from public.resources where g.kind = 'resource' and id = g.ref)));
    end if;
    n := n + 1;
  end loop;
  if n > 0 then
    perform public.write_log(cid, 'loot', format('There is room now. Arrived: %s.',
      (select string_agg(case when x.c > 1 then format('%s × %s', x.c, x.name) else x.name end, ', ' order by x.name)
         from (select u as name, count(*) c from unnest(names) u group by u) x)));
  end if;
  return n;
end $$;

-- ---- 3. What the state says
-- Bag slots that something already on the way will need: the pieces of the running job, and the lots the hero leads in.
create or replace function public.bag_reserved(cid uuid)
returns integer language sql stable security definer set search_path to 'public' as $$
  select coalesce((select (c.craft_job ->> 'n')::int from public.characters c join public.recipes r on r.id = c.craft_job ->> 'recipe'
                    where c.id = cid and c.action = 'craft' and r.out_kind = 'item' and r.kind <> 'ammo'), 0)
       + (select count(*)::int from public.junk_stock s where s.bidder = cid and not s.settled and s.kind in ('oddity', 'find', 'crafted', 'tool'))
$$;

create or replace function public.goods_list(cid uuid)
returns json language sql stable security definer set search_path to 'public' as $$
  select coalesce(json_agg(json_build_object('id', g.id, 'kind', g.kind, 'qty', g.qty,
           'name', case g.kind when 'item' then public.inv_name(i, t) when 'consumable' then k.name else r.name end,
           'rarity', case when g.kind = 'item' then coalesce(i.rarity, t.rarity) end) order by g.id), '[]'::json)
    from public.pending_goods g
    left join lateral jsonb_populate_record(null::public.inventory, g.item) i on true
    left join public.item_templates t on t.id = i.item_id
    left join public.consumables k on g.kind = 'consumable' and k.id = g.ref
    left join public.resources r on g.kind = 'resource' and r.id = g.ref
   where g.character_id = cid
$$;

revoke all on function public.goods_keep(uuid, text, text, integer, text, boolean, text), public.goods_keep_item(uuid, bigint, text),
  public.goods_keep_over(uuid, bigint[], text), public.goods_res(uuid, text, integer, text, boolean, text), public.goods_deliver(uuid),
  public.bag_reserved(uuid), public.goods_list(uuid) from public, anon, authenticated;

select pg_temp.patch('public.sync_core()', 'perform public.stats_keep(true);',
  'perform public.goods_deliver(c.id);   /* v0431: what waited for room */
  perform public.stats_keep(true);');
select pg_temp.patch('public.get_my_state_core()', '''from_str'', st.str / 5) as bag,',
  '''from_str'', st.str / 5, ''reserved'', public.bag_reserved(c.id), ''waiting'', public.goods_list(c.id)) as bag,');
select pg_temp.patch('public.export_tables()', '[''items'', ''inventory'', ''character_id''], ',
  '[''items'', ''inventory'', ''character_id''], [''waiting_goods'', ''pending_goods'', ''character_id''], ');

-- ---- 4. A workshop job always comes out
select pg_temp.patch('public.craft_finish(uuid, boolean)', 'made := public.craft_now(j ->> ''recipe'', done);',
  'perform set_config(''tv.craft_finishing'', ''1'', true);   -- v0431: the work was accepted when it began
      made := public.craft_now(j ->> ''recipe'', done);
      perform set_config(''tv.craft_finishing'', '''', true);');

select pg_temp.patch('public.craft_untaxed(text, integer)', 'declare c public.characters; r public.recipes;',
  'declare late boolean := coalesce(current_setting(''tv.craft_finishing'', true), '''') = ''1''; mine bigint[] := ''{}''; fit int; held_back int := 0;  /* v0431 */
  c public.characters; r public.recipes;');
select pg_temp.patch('public.craft_untaxed(text, integer)', 'if r.out_kind = ''item'' and r.kind <> ''ammo'' and public.bag_used(c.id) + n',
  'if not late and r.out_kind = ''item'' and r.kind <> ''ammo'' and public.bag_used(c.id) + n');
select pg_temp.patch('public.craft_untaxed(text, integer)', 'if held + r.out_qty * n > v_carry', 'if not late and held + r.out_qty * n > v_carry');
select pg_temp.patch('public.craft_untaxed(text, integer)', 'if cardinality(made) < 20 then made := made || inv_id; end if;',
  'mine := mine || inv_id;
        if cardinality(made) < 20 then made := made || inv_id; end if;');
select pg_temp.patch('public.craft_untaxed(text, integer)', 'if r.kind <> ''ammo'' and cardinality(made) < 20 then made := made || inv_id; end if;',
  'if r.kind <> ''ammo'' then mine := mine || inv_id; end if;
      if r.kind <> ''ammo'' and cardinality(made) < 20 then made := made || inv_id; end if;');
select pg_temp.patch('public.craft_untaxed(text, integer)', 'if bundles > 0 then',
  'if late and cardinality(mine) > 0 then held_back := public.goods_keep_over(c.id, mine, ''craft''); end if;  /* v0431 */
  if bundles > 0 then');
select pg_temp.patch('public.craft_untaxed(text, integer)', 'perform public.res_gain(c.id, r.out_id, units, r.prof);',
  'held_back := held_back + units - public.goods_res(c.id, r.out_id, units, ''craft'', true, r.prof);');
select pg_temp.patch('public.craft_untaxed(text, integer)', 'insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, r.out_id, units)
    on conflict (character_id, consumable_id) do update set qty = character_consumables.qty + units;',
  'fit := case when late then least(units, public.belt_room(c.id, r.out_id)) else units end;
    if fit > 0 then
      insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, r.out_id, fit)
      on conflict (character_id, consumable_id) do update set qty = character_consumables.qty + excluded.qty;
    end if;
    perform public.goods_keep(c.id, ''consumable'', r.out_id, units - fit, ''craft'');
    held_back := held_back + units - fit;');
select pg_temp.patch('public.craft_untaxed(text, integer)', 'perform public.res_add(c.id, k, v * saved);',
  'perform public.goods_res(c.id, k, v * saved, ''craft'');');
select pg_temp.patch('public.craft_untaxed(text, integer)', '''made'', to_jsonb(made),', '''made'', to_jsonb(made), ''waiting'', held_back,');
select pg_temp.patch('public.craft_untaxed(text, integer)', 'format('' Materials kept: %s.'', saved) else '''' end);',
  'format('' Materials kept: %s.'', saved) else '''' end
      || case when held_back > 0 then format('' Waiting for room: %s.'', held_back) else '''' end);');

select pg_temp.patch('public.craft_now(text, integer)', 'perform public.res_add(c.id, k, v * kept);', 'perform public.goods_res(c.id, k, v * kept, ''craft'');');
select pg_temp.patch('public.craft_now(text, integer)', 'then perform public.res_gain(c.id, r.out_id, extra, r.prof);',
  'then perform public.goods_res(c.id, r.out_id, extra, ''craft'', true, r.prof);');

select pg_temp.patch('public.alchemy_bonus(uuid, text, integer)', 'extra := least(extra, greatest(0, cap - held));
    if extra = 0 then return 0; end if;
    insert into public.character_consumables (character_id, consumable_id, qty) values (cid, r.out_id, extra)
    on conflict (character_id, consumable_id) do update set qty = public.character_consumables.qty + excluded.qty;',
  'i := least(extra, greatest(0, cap - held));   /* v0431: the rest waits */
    if i > 0 then
      insert into public.character_consumables (character_id, consumable_id, qty) values (cid, r.out_id, i)
      on conflict (character_id, consumable_id) do update set qty = public.character_consumables.qty + excluded.qty;
    end if;
    perform public.goods_keep(cid, ''consumable'', r.out_id, extra - i, ''craft'');');
select pg_temp.patch('public.alchemy_bonus(uuid, text, integer)', 'extra := public.res_gain(cid, r.out_id, extra, r.prof);
    if extra = 0 then return 0; end if;',
  'perform public.goods_res(cid, r.out_id, extra, ''craft'', true, r.prof);');

select pg_temp.patch('public.cook_core(uuid, jsonb, text, integer, boolean)', 'perform public.res_add(c.id, k, kk); kept := kept + kk;',
  'perform public.goods_res(c.id, k, kk, ''craft''); kept := kept + kk;');

-- ---- 5. A Royal task's reward
select pg_temp.patch('public.court_claim(text)', 'got := public.res_add(c.id, r.key, r.n);
    if got > 0 then bits := bits || format(''%s %s'', got, (select name from public.resources where id = r.key)); end if;
    if got < r.n then bits := array_append(bits, ''no room in your Resource Bag for the rest''); end if;',
  'got := public.goods_res(c.id, r.key, r.n, ''court'');
    bits := bits || format(''%s %s'', r.n, (select name from public.resources where id = r.key));
    if got < r.n then bits := array_append(bits, ''what does not fit waits for room''); end if;   /* v0431 */');
select pg_temp.patch('public.court_claim(text)', 'got := public.res_add(c.id, ''charter_3'', 1);
    if got > 0 then bits := bits || format(''%s %s'', got, (select name from public.resources where id = ''charter_3'')); end if;',
  'got := public.goods_res(c.id, ''charter_3'', 1, ''court'');
    bits := bits || format(''%s %s'', 1, (select name from public.resources where id = ''charter_3''));');
select pg_temp.patch('public.court_claim(text)', 'if item is not null and public.bag_used(c.id) < public.bag_capacity(c.id) then
      inv_id := public.roll_item(c.id, item);',
  'if item is not null then   /* v0431: rolled also when the bag is full */
      inv_id := public.roll_item(c.id, item);');
select pg_temp.patch('public.court_claim(text)', 'bits := bits || public.inv_name(inv, tpl);
    elsif item is not null then
      bits := array_append(bits, ''your bag was too full for the item'');
    end if;',
  'bits := bits || public.inv_name(inv, tpl);
      if public.bag_used(c.id) > public.bag_capacity(c.id) and public.goods_keep_item(c.id, inv_id, ''court'') then   /* v0431 */
        bits := array_append(bits, ''what does not fit waits for room'');
      end if;
    end if;');

-- ---- Ukrainian (written by npm run l10n -- 0359) ----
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

-- Interface, patch notes and journal lines (13)
with t(k, uk, src) as (values
  ('Free bag slots: {0}', 'Вільних місць у сумці: {0}', 'Free bag slots: {0}'),
  ('Held for your Junk Dealer bids: {0}', 'Залишено під твої ставки в Лахмітника: {0}', 'Held for your Junk Dealer bids: {0}'),
  ('What does not fit will wait for room.', 'Що не вміститься, зачекає, поки звільниться місце.', 'What does not fit will wait for room.'),
  ('Reserved: slots that the job at a workbench and the Junk Dealer lots you lead in will need.', 'Зарезервовано: місця, що знадобляться для роботи на верстаті та для лотів Лахмітника, де твоя ставка найвища.', 'Reserved: slots that the job at a workbench and the Junk Dealer lots you lead in will need.'),
  ('Free: {0} · Taken: {1}', 'Вільно: {0} · Зайнято: {1}', 'Free: {0} · Taken: {1}'),
  ('Reserved: {0}', 'Зарезервовано: {0}', 'Reserved: {0}'),
  ('Waiting for room', 'Чекає на місце', 'Waiting for room'),
  ('It arrives by itself as soon as there is room.', 'З''явиться само, щойно звільниться місце.', 'It arrives by itself as soon as there is room.'),
  ('{0} waiting for room', 'чекає на місце: {0}', '{0} waiting for room'),
  ('Not everything fitted. The rest waits and arrives by itself when you have room.', 'Вмістилося не все. Решта чекає й прийде сама, коли буде місце.', 'Not everything fitted. The rest waits and arrives by itself when you have room.'),
  ('There is room now. Arrived: {0}.', 'З''явилося місце. Прибуло: {0}.', 'There is room now. Arrived: {0}.'),
  ('Waiting for room: {0}.', 'Чекає на місце: {0}.', 'Waiting for room: {0}.'),
  ('what does not fit waits for room', 'що не вмістилося, чекає на місце', 'what does not fit waits for room')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0359 migration'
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
