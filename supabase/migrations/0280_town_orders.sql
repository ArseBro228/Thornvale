-- v0.37.1 "Orders of the Town": the craftsmen of every city ask a hero for a few pieces and pay well for them.
-- Orders are the hero's own: they are made when the hero comes into a city workshop, ask only for what that hero can make,
-- stay until the end of the next day (Kyiv) and are refilled the day after they were filled.
-- Pay = what the goods are worth at the Junk Dealer + 8 / 12 / 18 ordinary fights of the goods' level, more with every rank.

create table if not exists public.town_orders (
  id bigint generated always as identity primary key,
  character_id uuid not null references public.characters(id) on delete cascade,
  city text not null references public.zones(id) on delete cascade,
  station text not null,
  slot int not null check (slot between 1 and 3),       -- 1 plain work in numbers, 2 their best, 3 special work (from rank 1)
  recipe text not null references public.recipes(id) on delete cascade,
  kind text not null check (kind in ('item', 'resource', 'consumable')),
  what text not null,
  qty int not null check (qty > 0),
  temper text references public.tempers(id) on delete cascade,
  rarity text,
  quality text,
  prof text not null,
  tier int not null,
  gold int not null,
  xp int not null,
  day date not null,
  done_at timestamptz,
  unique (character_id, city, station, slot)
);
alter table public.town_orders enable row level security;
revoke all on public.town_orders from public, anon, authenticated;

-- How many orders a hero has filled in all (the rank comes from it).
create table if not exists public.town_fame (
  character_id uuid primary key references public.characters(id) on delete cascade,
  filled int not null default 0
);
alter table public.town_fame enable row level security;
revoke all on public.town_fame from public, anon, authenticated;

-- New here 0, Known 5, Trusted 20, Sought after 60, Master of the town 150. Mirrored in src/lib/townorders.svelte.ts.
create or replace function public.town_rank(p_filled int) returns int language sql immutable set search_path = public as $$
  select case when p_filled >= 150 then 4 when p_filled >= 60 then 3 when p_filled >= 20 then 2 when p_filled >= 5 then 1 else 0 end
$$;
-- How many orders a hero may fill in a day.
create or replace function public.town_order_limit(p_rank int) returns int language sql immutable set search_path = public as $$ select 6 + p_rank $$;
create or replace function public.quality_rank(p text) returns int language sql immutable set search_path = public as $$
  select coalesce(array_position(array['crude', 'normal', 'fine', 'superior', 'masterwork'], p), 2) - 1
$$;

-- What one piece of an order is worth without the craftsman's extra.
create or replace function public.town_order_worth(r public.recipes, p_temper text, p_rarity text, p_quality text) returns numeric
  language plpgsql stable set search_path = public as $$
declare t public.item_templates; v numeric; m public.tempers;
begin
  if r.out_kind = 'resource' then return (select value from public.resources where id = r.out_id); end if;
  if r.out_kind = 'consumable' then
    select (coalesce(sum(e.v::int * public.material_worth(s.kind, s.tier)), 0) + r.gold) / 0.78 / greatest(1, r.out_qty) into v
      from jsonb_each_text(r.inputs) e(k, v) join public.resources s on s.id = e.k;
    return least(v, (select price from public.consumables where id = r.out_id));
  end if;
  select * into t from public.item_templates where id = r.out_id;
  v := t.made_value;
  if p_rarity is not null then v := v * power(1.5, greatest(0, public.rarity_rank(p_rarity) - public.rarity_rank(t.rarity))); end if;
  if p_quality is not null then v := v * 1.15; end if;
  if p_temper is not null then
    select * into m from public.tempers where id = p_temper;
    v := v + public.temper_units(t) * public.material_worth(m.family, m.tier) / 0.78;
  end if;
  return v;
end $$;

-- What can be ordered: finished work, no raw materials, nothing that needs what the deepest guardians keep.
create or replace function public.town_order_goods(p_station text, p_special boolean) returns setof public.recipes language sql stable set search_path = public as $$
  select r.* from public.recipes r
    left join public.resources s on r.out_kind = 'resource' and s.id = r.out_id
    left join public.item_templates t on r.out_kind = 'item' and t.id = r.out_id
   where r.station = p_station and r.prof is not null and r.kind <> 'ammo' and r.tier <= 15
     and (r.out_kind <> 'resource' or s.kind in ('ingot', 'plank', 'leather', 'cutgem')) and coalesce(t.slot, '') not in ('tome', case when p_special then 'camp' else 'tome' end)
$$;

-- Writes one new order into a slot. Does nothing when the hero can make nothing for this workshop.
create or replace function public.town_order_roll(c public.characters, p_city text, p_station text, p_slot int, p_rank int) returns void
  language plpgsql set search_path = public as $$
declare pr text; lv int; best int; r public.recipes; t public.item_templates; n int; w numeric; xw numeric; bulk boolean;
  tmp text; rar text; q text; want text; pay numeric; carry int;
begin
  -- The craft: the one the hero is best at comes most often.
  select x.prof, x.lv into pr, lv from (
    select p.prof, public.prof_level(c.id, p.prof) lv
      from (select prof, min(prof_level) need from public.town_order_goods(p_station, p_slot = 3) group by prof) p
     where public.prof_level(c.id, p.prof) >= p.need) x
   order by -ln(1 - public.rnd()::numeric) / power(x.lv + 5, 2) limit 1;
  if pr is null then return; end if;
  -- Plain work leans to materials and medicine, special work is a piece of gear. Where a craft makes only one of the two, that one it is.
  bulk := public.rnd() < (array[0.7, 0.3, 0])[p_slot];
  if not exists (select 1 from public.town_order_goods(p_station, p_slot = 3) g where g.prof = pr and g.prof_level <= lv and (g.out_kind <> 'item') = bulk) then bulk := not bulk; end if;
  select max(tier) into best from public.town_order_goods(p_station, p_slot = 3) g where g.prof = pr and g.prof_level <= lv and (g.out_kind <> 'item') = bulk;
  select x.* into r from public.town_order_goods(p_station, p_slot = 3) x
   where x.prof = pr and x.prof_level <= lv and (x.out_kind <> 'item') = bulk
     and x.tier between best - case p_slot when 1 then 2 else 1 end and case p_slot when 1 then greatest(1, best - 1) else best end
     and not exists (select 1 from public.town_orders o where o.character_id = c.id and o.what = x.out_id and o.done_at is null)
   order by public.rnd() limit 1;
  if r.id is null then return; end if;

  w := (array[8, 12, 18])[p_slot]; xw := (array[8, 12, 20])[p_slot];
  if r.out_kind = 'resource' then
    n := (case p_slot when 3 then 16 else 6 end) + floor(public.rnd() * 7)::int;
  elsif r.out_kind = 'consumable' then
    select b.carry into carry from public.belt_stats(c.id) b;
    n := greatest(1, least(coalesce(carry, 20), (case p_slot when 3 then 12 else 5 end) + floor(public.rnd() * 6)::int));
  else
    select * into t from public.item_templates where id = r.out_id;
    n := case when p_slot = 1 then 2 + floor(public.rnd() * 2)::int when p_slot = 2 and r.tier < best then 2 else 1 end;
    if p_slot = 3 then
      select m.id into tmp from public.tempers m
       where m.family = public.temper_family(t) and m.tier between r.tier - 2 and r.tier
         and public.prof_need(m.tier) <= public.prof_level(c.id, public.temper_trade(m.family)) order by public.rnd() limit 1;
      select x.w into want from unnest(array[case when tmp is not null then 'temper' end,
        case when public.rarity_rank(t.rarity) between 1 and 4 then 'rarity' end, 'quality']) x(w) where x.w is not null order by public.rnd() limit 1;
      if want is distinct from 'temper' then tmp := null; end if;
      if want = 'rarity' then rar := public.rarity_next(t.rarity); elsif want = 'quality' then q := 'fine'; end if;
    end if;
  end if;

  pay := n * public.town_order_worth(r, tmp, rar, q)
       + w * public.fight_income(public.tier_level(r.tier)) * (1 + 0.1 * p_rank) * (0.9 + 0.2 * public.rnd()::numeric);
  insert into public.town_orders (character_id, city, station, slot, recipe, kind, what, qty, temper, rarity, quality, prof, tier, gold, xp, day)
  values (c.id, p_city, p_station, p_slot, r.id, r.out_kind, r.out_id, n, tmp, rar, q, pr, r.tier,
          greatest(5, 5 * round(pay / 5))::int, greatest(5, round(xw * public.tier_xp(r.tier)))::int, public.court_day())
  on conflict (character_id, city, station, slot) do nothing;
end $$;

-- The pieces that would go for an order, plainest first: made by hand, not worn, not locked, never upgraded, enchanted or socketed.
create or replace function public.town_order_pick(o public.town_orders) returns bigint[] language sql stable set search_path = public as $$
  select coalesce(array_agg(x.id order by x.n), '{}') from (
    select i.id, row_number() over (order by public.rarity_rank(coalesce(i.rarity, t.rarity)), (i.temper is not null and o.temper is null), i.quality_mult, i.id) n
      from public.inventory i join public.item_templates t on t.id = i.item_id
     where o.kind = 'item' and i.character_id = o.character_id and i.item_id = o.what and i.maker is not null
       and not i.equipped and not i.locked and i.upgrade = 0 and not i.enchanted and i.ench_count = 0 and i.curse is null
       and i.quality_mult > 0.7   -- a spoiled piece is worth 0.6 of a plain one
       and not exists (select 1 from public.character_runes cr where cr.socketed_in = i.id)
       and public.rarity_rank(coalesce(i.rarity, t.rarity)) >= public.rarity_rank(coalesce(o.rarity, t.rarity))
       and (o.temper is null or i.temper = o.temper)
       and (o.quality is null or public.quality_rank(i.quality) >= public.quality_rank(o.quality))) x
   where x.n <= o.qty
$$;
create or replace function public.town_order_have(o public.town_orders) returns int language sql stable set search_path = public as $$
  select case o.kind
    when 'resource' then (select least(coalesce(sum(qty), 0), 2000000000)::int from public.character_resources where character_id = o.character_id and resource_id = o.what)
    when 'consumable' then coalesce((select qty from public.character_consumables where character_id = o.character_id and consumable_id = o.what), 0)
    else cardinality(public.town_order_pick(o)) end
$$;

-- The workshop the hero stands in, when its craftsman gives orders (a job of the hero's own may run there).
create or replace function public.town_order_place(c public.characters) returns public.city_spots language sql stable set search_path = public as $$
  select s.* from public.city_spots s
   where s.id = c.city_spot and s.city = c.location and s.kind = 'craft' and s.station is not null and (c.action is null or c.action = 'craft')
$$;

-- Everything the panels show. Standing in a workshop, the empty slots of that workshop are filled first.
create or replace function public.town_orders_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.city_spots; f int; rk int; d date := public.court_day(); sl int;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select coalesce((select filled from public.town_fame where character_id = c.id), 0) into f;
  rk := public.town_rank(f);
  delete from public.town_orders where character_id = c.id and (day < d - 1 or (done_at at time zone 'Europe/Kyiv')::date < d);
  s := public.town_order_place(c);
  if s.id is not null then
    for sl in 1 .. case when rk > 0 then 3 else 2 end loop
      if not exists (select 1 from public.town_orders where character_id = c.id and city = s.city and station = s.station and slot = sl) then
        perform public.town_order_roll(c, s.city, s.station, sl, rk);
      end if;
    end loop;
  end if;
  return jsonb_build_object(
    'rank', rk, 'filled', f, 'limit', public.town_order_limit(rk),
    'today', (select count(*) from public.town_orders where character_id = c.id and done_at is not null),
    'city', s.city, 'station', s.station,
    'day_ends', (d + 1)::timestamp at time zone 'Europe/Kyiv',
    'orders', coalesce((select jsonb_agg(jsonb_build_object(
        'id', o.id, 'city', o.city, 'station', o.station, 'spot', (select id from public.city_spots where city = o.city and station = o.station and kind = 'craft' order by sort limit 1),
        'slot', o.slot, 'recipe', o.recipe, 'kind', o.kind, 'what', o.what, 'qty', o.qty,
        'temper', o.temper, 'rarity', o.rarity, 'quality', o.quality, 'prof', o.prof, 'tier', o.tier, 'gold', o.gold, 'xp', o.xp,
        'until', (o.day + 2)::timestamp at time zone 'Europe/Kyiv', 'done', o.done_at is not null,
        'have', case when o.done_at is null then public.town_order_have(o) else 0 end,
        'take', case when o.done_at is null and o.kind = 'item' then to_jsonb(public.town_order_pick(o)) else '[]'::jsonb end)
        order by o.city, o.station, o.slot)
      from public.town_orders o where o.character_id = c.id), '[]'::jsonb));
end $$;

-- Hands the goods over: gold at once, and experience in the craft.
create or replace function public.town_order_fill(p_id bigint) returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.characters; o public.town_orders; s public.city_spots; ids bigint[]; h int; f int; rk int; lim int; own boolean := true; nm text; sp text; zn text;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id for update;
  select * into o from public.town_orders where id = p_id and character_id = c.id for update;
  if o.id is null or o.done_at is not null or o.day < public.court_day() - 1 then
    raise exception 'That order is gone' using detail = public.err_ev('e_order_gone', '[]'::jsonb);
  end if;
  s := public.town_order_place(c);
  if s.id is null or s.city <> o.city or s.station <> o.station then
    select x.name into sp from public.city_spots x where x.city = o.city and x.station = o.station and x.kind = 'craft' order by x.sort limit 1;
    select z.name into zn from public.zones z where z.id = o.city;
    raise exception 'Hand it in at the workshop that asked for it: % in %', sp, zn using detail = public.err_ev('e_town_order_place', jsonb_build_array(sp, zn));
  end if;
  select coalesce((select filled from public.town_fame where character_id = c.id), 0) into f;
  rk := public.town_rank(f); lim := public.town_order_limit(rk);
  if (select count(*) from public.town_orders where character_id = c.id and (done_at at time zone 'Europe/Kyiv')::date = public.court_day()) >= lim then
    raise exception 'You have filled % orders of the towns today. The craftsmen take more tomorrow', lim using detail = public.err_ev('e_town_order_day', jsonb_build_array(lim));
  end if;
  nm := case o.kind when 'item' then (select name from public.item_templates where id = o.what)
                    when 'resource' then (select name from public.resources where id = o.what)
                    else (select name from public.consumables where id = o.what) end;
  h := public.town_order_have(o);
  if h < o.qty then 
    raise exception 'They ask for % × %, and you have % that will do', o.qty, nm, h using detail = public.err_ev('e_town_order_short', jsonb_build_array(o.qty, nm, h));
  end if;
  if o.kind = 'resource' then
    perform public.res_take(c.id, o.what, o.qty);
  elsif o.kind = 'consumable' then
    update public.character_consumables set qty = qty - o.qty where character_id = c.id and consumable_id = o.what;
  else
    ids := public.town_order_pick(o);
    select bool_and(maker_id = c.id) into own from public.inventory where id = any(ids);
    delete from public.inventory where id = any(ids) and character_id = c.id;
  end if;
  update public.town_orders set done_at = now() where id = o.id;
  insert into public.town_fame (character_id, filled) values (c.id, 1) on conflict (character_id) do update set filled = town_fame.filled + 1;
  update public.characters set gold = least(2000000000, gold::bigint + o.gold)::int where id = c.id;
  perform public.write_log(c.id, 'info', format('You fill an order of the town, %s × %s, and earn %s gold.', o.qty, nm, o.gold));
  if coalesce(own, false) then perform public.prof_gain(c.id, o.prof, o.xp); end if;   -- somebody else's work teaches nothing
  if public.town_rank(f + 1) > rk then
    perform public.write_log(c.id, 'info', format('The craftsmen of the towns know you better now: %s orders filled.', f + 1));
  end if;
  return public.town_orders_state() || jsonb_build_object('paid', o.gold, 'taught', case when coalesce(own, false) then o.xp else 0 end, 'up', public.town_rank(f + 1) > rk);
end $$;

revoke all on function public.town_order_goods(text, boolean), public.town_rank(int), public.town_order_limit(int), public.quality_rank(text), public.town_order_worth(public.recipes, text, text, text),
  public.town_order_roll(public.characters, text, text, int, int), public.town_order_pick(public.town_orders), public.town_order_have(public.town_orders),
  public.town_order_place(public.characters) from public, anon, authenticated;
revoke all on function public.town_orders_state(), public.town_order_fill(bigint) from public, anon;
grant execute on function public.town_orders_state(), public.town_order_fill(bigint) to authenticated;
insert into public.play_rules (fn, kind) values ('town_orders_state', 'read'), ('town_order_fill', 'act') on conflict (fn) do update set kind = excluded.kind;
-- ---- Ukrainian (written by scripts/l10n0280/gen.mjs) ----
-- Interface, patch notes and journal lines (70)
with t(k, uk, src) as (values
  ('Quests and bounties pay the most. After them come gathering, refining and crafting to sell: first for the orders in the city workshops, then at the auction house or the Junk Dealer. Fights bring XP and materials, but few coins. There are also trade posts, the Briar King and a guild''s lands.', 'Найбільше платять завдання й нагороди за голови. Далі йдуть збиральництво, обробка й ремесло на продаж: спершу на замовлення в міських майстернях, потім на аукціоні чи в Лахмітника. Бої дають досвід і матеріали, але мало монет. Є ще торгові пости, Терновий король і землі гільдії.', 'Quests and bounties pay the most. After them come gathering, refining and crafting to sell: first for the orders in the city workshops, then at the auction house or the Junk Dealer. Fights bring XP and materials, but few coins. There are also trade posts, the Briar King and a guild''s lands.'),
  ('🧾 Orders of the town', '🧾 Замовлення міста', '🧾 Orders of the town'),
  ('Walk into any city workshop, the Herb Garden included, and its craftsman has <strong>two orders</strong> for you: two swords, a dozen planks, six healing draughts. They ask only for what your own skill can make, mostly in the craft you are best at.', 'Зайдіть до будь-якої міської майстерні чи до Трав''яного саду, і майстер матиме для вас <strong>два замовлення</strong>: два мечі, дюжину дощок, шість цілющих настоїв. Просять лише те, на що вистачає вашої навички, і найчастіше в ремеслі, яке ви знаєте найкраще.', 'Walk into any city workshop, the Herb Garden included, and its craftsman has <strong>two orders</strong> for you: two swords, a dozen planks, six healing draughts. They ask only for what your own skill can make, mostly in the craft you are best at.'),
  ('<strong>The pay</strong> is what the Junk Dealer would give for the goods, and on top of it as much as 8 ordinary fights of that tier''s level bring for plain work, 12 for a better piece and 18 for special work. You also get experience in the craft.', '<strong>Платять</strong> стільки, скільки дав би за товар Лахмітник, а понад те ще стільки, скільки приносять 8 звичайних боїв рівня цього рангу за просту роботу, 12 за кращу річ і 18 за особливу роботу. До того ж ви отримуєте досвід у ремеслі.', '<strong>The pay</strong> is what the Junk Dealer would give for the goods, and on top of it as much as 8 ordinary fights of that tier''s level bring for plain work, 12 for a better piece and 18 for special work. You also get experience in the craft.'),
  ('<strong>Special work</strong> comes from the rank Known on: a piece with one certain temper, of a higher rarity, or of Fine quality or better. An alchemist gets one very large order instead.', '<strong>Особлива робота</strong> з''являється від звання «Знайоме обличчя»: річ із певним гартом, вищої рідкості або якості «Добра» чи кращої. Алхіміки натомість отримують одне дуже велике замовлення.', '<strong>Special work</strong> comes from the rank Known on: a piece with one certain temper, of a higher rarity, or of Fine quality or better. An alchemist gets one very large order instead.'),
  ('<strong>What they take:</strong> pieces made by hand, by you or by another player. For somebody else''s work you get the gold, but it teaches you nothing. Worn, locked, upgraded, enchanted, socketed and spoiled pieces are never taken, and the plainest one goes first.', '<strong>Що беруть:</strong> речі, зроблені вручну вами або іншим гравцем. За чужу роботу ви отримаєте золото, але вона нічого вас не навчить. Вдягнені, замкнені, покращені, зачаровані, зіпсовані речі й речі з рунами ніколи не беруть, а першою йде найпростіша.', '<strong>What they take:</strong> pieces made by hand, by you or by another player. For somebody else''s work you get the gold, but it teaches you nothing. Worn, locked, upgraded, enchanted, socketed and spoiled pieces are never taken, and the plainest one goes first.'),
  ('<strong>Make it</strong> on an order opens the pattern in the same workshop, with the temper, the rarity and the number already picked. The Quests tab lists all your orders and leads you back to the right workshop.', 'Кнопка <strong>Виготовити</strong> на замовленні відкриває креслення в тій самій майстерні, де вже вибрано гарт, рідкість і кількість. На вкладці завдань є список усіх ваших замовлень, і звідти можна дійти до потрібної майстерні.', '<strong>Make it</strong> on an order opens the pattern in the same workshop, with the temper, the rarity and the number already picked. The Quests tab lists all your orders and leads you back to the right workshop.'),
  ('<strong>Time:</strong> an order waits until the end of the day after you got it (Kyiv time). A filled one is replaced the next day. Every city and every workshop has orders of its own.', '<strong>Час:</strong> замовлення чекає до кінця наступного дня після того, як ви його отримали (за київським часом). Замість виконаного нове з''являється наступного дня. У кожному місті й у кожній майстерні замовлення свої.', '<strong>Time:</strong> an order waits until the end of the day after you got it (Kyiv time). A filled one is replaced the next day. Every city and every workshop has orders of its own.'),
  ('Orders filled in all', 'Виконано замовлень загалом', 'Orders filled in all'),
  ('Orders a day', 'Замовлень на день', 'Orders a day'),
  ('Pay on top of the goods', 'Платня понад ціну товару', 'Pay on top of the goods'),
  ('{0} or rarer', 'рідкість від: {0}', '{0} or rarer'),
  ('{0} work or better', 'якість від: {0}', '{0} work or better'),
  ('and {0} XP in {1}', 'і {0} досвіду: {1}', 'and {0} XP in {1}'),
  ('Handed in ✓', 'Здано ✓', 'Handed in ✓'),
  ('📜 Orders of the towns', '📜 Замовлення міст', '📜 Orders of the towns'),
  ('Craftsmen in city workshops asked you for these. Make the pieces and hand them in at the workshop that asked. You can fill {0} a day, and today you filled {1}. An order waits until the end of the day after it was given.', 'Про це вас попросили майстри в міських майстернях. Виготовте речі й здайте їх у майстерні, яка просила. За день можна виконати стільки замовлень: {0}, сьогодні виконано: {1}. Замовлення чекає до кінця наступного дня після того, як його дали.', 'Craftsmen in city workshops asked you for these. Make the pieces and hand them in at the workshop that asked. You can fill {0} a day, and today you filled {1}. An order waits until the end of the day after it was given.'),
  ('Go to the workshop', 'До майстерні', 'Go to the workshop'),
  ('Show the first 5', 'Показати перші 5', 'Show the first 5'),
  ('Show all {0} orders', 'Показати всі замовлення ({0})', 'Show all {0} orders'),
  ('📜 Orders of the town', '📜 Замовлення міста', '📜 Orders of the town'),
  ('Orders of the town', 'Замовлення міста', 'Orders of the town'),
  ('The craftsmen of every city ask you for pieces you know how to make, and pay well above what the Junk Dealer gives. An order waits until the end of the next day. A filled one is replaced the day after.', 'Майстри кожного міста просять у вас речі, які ви вмієте робити, і платять значно більше, ніж дає Лахмітник. Замовлення чекає до кінця наступного дня. Замість виконаного нове з''являється наступного дня.', 'The craftsmen of every city ask you for pieces you know how to make, and pay well above what the Junk Dealer gives. An order waits until the end of the next day. A filled one is replaced the day after.'),
  ('The pieces must be made by hand, by you or by another player. Only your own work teaches you the craft. Worn, locked, upgraded, enchanted and socketed pieces are never taken, and the plainest one goes first.', 'Речі мають бути зроблені вручну вами або іншим гравцем. Ремесла навчає лише власна робота. Вдягнені, замкнені, покращені, зачаровані речі й речі з рунами ніколи не беруть, а першою йде найпростіша.', 'The pieces must be made by hand, by you or by another player. Only your own work teaches you the craft. Worn, locked, upgraded, enchanted and socketed pieces are never taken, and the plainest one goes first.'),
  ('You can fill {0} orders a day in all cities together. The better they know you, the more they pay (10% with every rank) and the more they take in a day (one more with every rank). From the rank "Known" on they also ask for special work.', 'За день у всіх містах разом можна виконати стільки замовлень: {0}. Що краще вас знають, то більше платять (на 10% з кожним званням) і то більше беруть за день (на одне з кожним званням). Від звання «Знайоме обличчя» просять і про особливу роботу.', 'You can fill {0} orders a day in all cities together. The better they know you, the more they pay (10% with every rank) and the more they take in a day (one more with every rank). From the rank "Known" on they also ask for special work.'),
  ('filled', 'виконано', 'filled'),
  (', more in {0}', ', ще можна через {0}', ', more in {0}'),
  ('Today {0}/{1}{2}', 'Сьогодні {0}/{1}{2}', 'Today {0}/{1}{2}'),
  ('Make it', 'Виготовити', 'Make it'),
  ('Fill {0} orders in any city, and they will ask you for special work too.', 'Виконайте стільки замовлень у будь-яких містах: {0}, і вас проситимуть і про особливу роботу.', 'Fill {0} orders in any city, and they will ask you for special work too.'),
  ('Orders of the Town', 'Замовлення міста', 'Orders of the Town'),
  ('The craftsmen of the cities ask you for work now. Walk into any city workshop, and its craftsman has two orders for you: a few swords, a dozen planks, some healing draughts. They ask only for what your own skill can make.', 'Міські майстри тепер дають вам роботу. Зайдіть до будь-якої міської майстерні, і майстер матиме для вас два замовлення: кілька мечів, дюжину дощок, трохи цілющих настоїв. Просять лише те, на що вистачає вашої навички.', 'The craftsmen of the cities ask you for work now. Walk into any city workshop, and its craftsman has two orders for you: a few swords, a dozen planks, some healing draughts. They ask only for what your own skill can make.'),
  ('Orders pay well: what the Junk Dealer would give for the goods, and on top of it as much as 8 to 18 ordinary fights of that level bring. They also teach you the craft.', 'За замовлення платять добре: стільки, скільки дав би за товар Лахмітник, а понад те ще стільки, скільки приносять від 8 до 18 звичайних боїв цього рівня. До того ж вони навчають ремесла.', 'Orders pay well: what the Junk Dealer would give for the goods, and on top of it as much as 8 to 18 ordinary fights of that level bring. They also teach you the craft.'),
  ('You can fill 6 orders a day in all cities together. The more you have filled, the better the craftsmen know you: five ranks, from New here to Master of the towns. Each rank pays 10% more and allows one more order a day.', 'За день у всіх містах разом можна виконати 6 замовлень. Що більше їх виконано, то краще вас знають майстри: п''ять звань, від «Нове обличчя» до «Золоті руки». Кожне звання додає 10% до платні й одне замовлення на день.', 'You can fill 6 orders a day in all cities together. The more you have filled, the better the craftsmen know you: five ranks, from New here to Master of the towns. Each rank pays 10% more and allows one more order a day.'),
  ('From the second rank on they also ask for special work: a piece with one certain temper, of a higher rarity or of better quality.', 'Від другого звання просять і про особливу роботу: річ із певним гартом, вищої рідкості або кращої якості.', 'From the second rank on they also ask for special work: a piece with one certain temper, of a higher rarity or of better quality.'),
  ('"Make it" on an order opens the right pattern in the workshop, with the temper, the rarity and the number already picked. Pieces another player made are welcome too, but only your own work teaches you.', 'Кнопка «Виготовити» на замовленні відкриває в майстерні потрібне креслення, де вже вибрано гарт, рідкість і кількість. Речі, зроблені іншим гравцем, теж беруть, але навчає лише власна робота.', '"Make it" on an order opens the right pattern in the workshop, with the temper, the rarity and the number already picked. Pieces another player made are welcome too, but only your own work teaches you.'),
  ('The Quests tab lists your open orders and leads you back to the workshop that asked.', 'На вкладці завдань є список ваших відкритих замовлень, і звідти можна дійти до майстерні, яка просила.', 'The Quests tab lists your open orders and leads you back to the workshop that asked.'),
  ('The guide has a new page under Gathering & crafting: Orders of the town.', 'У довіднику з''явилася нова сторінка в розділі «Збиральництво й ремесла»: «Замовлення міста».', 'The guide has a new page under Gathering & crafting: Orders of the town.'),
  ('New here', 'Нове обличчя', 'New here'),
  ('Known', 'Знайоме обличчя', 'Known'),
  ('Trusted', 'Надійні руки', 'Trusted'),
  ('Sought after', 'Нарозхват', 'Sought after'),
  ('Master of the towns', 'Золоті руки', 'Master of the towns'),
  ('The watch is taking on new people, and they cannot all share one kit.', 'До варти беруть нових людей, а один обладунок на всіх не поділиш.', 'The watch is taking on new people, and they cannot all share one kit.'),
  ('A caravan leaves at dawn. I promised them steel, and I have two hands.', 'На світанку вирушає караван. Сталь їм обіцяно, а сама вона не викується.', 'A caravan leaves at dawn. I promised them steel, and I have two hands.'),
  ('My apprentice burned a whole batch. Nobody needs to know.', 'Підмайстер зіпсував цілу партію. Нікому про це не треба знати.', 'My apprentice burned a whole batch. Nobody needs to know.'),
  ('The hunters go out for a week, and half of them lost their gear in the last rain.', 'Мисливці йдуть на тиждень, а половина згубила спорядження в останню зливу.', 'The hunters go out for a week, and half of them lost their gear in the last rain.'),
  ('The wall wants archers, and archers want gear that does not creak.', 'На мур потрібні стрільці, а стрільцям потрібне спорядження, яке не рипить.', 'The wall wants archers, and archers want gear that does not creak.'),
  ('I had it all ready. Then somebody paid double and took it.', 'Усе вже було готове. А тоді хтось заплатив удвічі й забрав.', 'I had it all ready. Then somebody paid double and took it.'),
  ('The students are back, and they break everything.', 'Учні повернулися, і вони ламають усе.', 'The students are back, and they break everything.'),
  ('A scholar needs it before the new moon. Do not ask what for.', 'Одному вченому це потрібно до нового місяця. Не питайте навіщо.', 'A scholar needs it before the new moon. Do not ask what for.'),
  ('Three buyers and one of me. You see the problem.', 'Покупців троє, а рук лише дві. Самі бачите, у чому клопіт.', 'Three buyers and one of me. You see the problem.'),
  ('There is a wedding in the upper street, and the whole family wants to shine.', 'На горішній вулиці весілля, і сяяти хоче вся родина.', 'There is a wedding in the upper street, and the whole family wants to shine.'),
  ('A trader takes it to the coast. Nobody there has seen good work in years.', 'Один торговець повезе це на узбережжя. Доброї роботи там не бачили роками.', 'A trader takes it to the coast. Nobody there has seen good work in years.'),
  ('Small work, and my eyes are not what they were.', 'Робота дрібна, а очі в мене вже не ті.', 'Small work, and my eyes are not what they were.'),
  ('The builders eat through my stock faster than I can fill the shelves.', 'Будівельники спустошують полиці швидше, ніж я встигаю їх заповнити.', 'The builders eat through my stock faster than I can fill the shelves.'),
  ('Everybody wants it today. Nobody asked yesterday.', 'Сьогодні це потрібно всім. А вчора ніхто й не питав.', 'Everybody wants it today. Nobody asked yesterday.'),
  ('The road crews leave tomorrow and have nothing in the wagon.', 'Дорожні робітники вирушають завтра, а у возі порожньо.', 'The road crews leave tomorrow and have nothing in the wagon.'),
  ('Half the street is coughing, and the other half is about to.', 'Половина вулиці кашляє, а друга половина от-от почне.', 'Half the street is coughing, and the other half is about to.'),
  ('The watch came by and emptied the shelf.', 'Приходила варта й забрала з полиці все.', 'The watch came by and emptied the shelf.'),
  ('A party goes down into the deep places tomorrow. They had better take this along.', 'Завтра один загін іде в глибини. Краще їм узяти це з собою.', 'A party goes down into the deep places tomorrow. They had better take this along.'),
  ('A buyer came in who knows exactly what to ask for, and pays for it.', 'Приходив покупець, який точно знає, чого просить, і платить за це.', 'A buyer came in who knows exactly what to ask for, and pays for it.'),
  ('This one is for a name you would know. It has to be right.', 'Це для людини, чиє ім''я ви знаєте. Усе має бути як слід.', 'This one is for a name you would know. It has to be right.'),
  ('I could do it myself. I would rather see if you can.', 'Це можна зробити й без вас. Але цікаво, чи зможете ви.', 'I could do it myself. I would rather see if you can.'),
  ('Handed in: {0} gold. The craftsmen know you better now: {1}.', 'Здано: {0} золота. Майстри знають вас краще: {1}.', 'Handed in: {0} gold. The craftsmen know you better now: {1}.'),
  ('Handed in: {0} gold.', 'Здано: {0} золота.', 'Handed in: {0} gold.'),
  ('This hands in a piece that is {0}. They pay the same for a plain one. Hand it in?', 'Ви віддасте річ, рідкість якої: {0}. За просту платять стільки ж. Здати?', 'This hands in a piece that is {0}. They pay the same for a plain one. Hand it in?'),
  ('This hands in a tempered piece. They pay the same for a plain one. Hand it in?', 'Ви віддасте загартовану річ. За просту платять стільки ж. Здати?', 'This hands in a tempered piece. They pay the same for a plain one. Hand it in?'),
  ('The craftsmen of the towns know you better now: {0} orders filled.', 'Майстри міст знають вас краще: виконано замовлень {0}.', 'The craftsmen of the towns know you better now: {0} orders filled.'),
  ('You fill an order of the town, {0} × {1}, and earn {2} gold.', 'Ви виконуєте замовлення міста, {0} × {1}, і заробляєте {2} золота.', 'You fill an order of the town, {0} × {1}, and earn {2} gold.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.37.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (3)
with t(k, uk, src) as (values
  ('e_town_order_day', 'Сьогодні ви вже виконали стільки замовлень міст: {0}. Завтра майстри візьмуть ще', 'You have filled {0} orders of the towns today. The craftsmen take more tomorrow'),
  ('e_town_order_place', 'Здайте це в майстерні, яка просила: {0}, {1}', 'Hand it in at the workshop that asked for it: {0} in {1}'),
  ('e_town_order_short', 'Просять {0} × {1}, а у вас підходить: {2}', 'They ask for {0} × {1}, and you have {2} that will do')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.37.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
