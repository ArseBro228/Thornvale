-- 0111 (v0.16.3): aiming for a higher rarity takes more materials and gold.
-- Re-runnable; needs 0110. Arsen: "higher rarity levels require more resources".
-- Every piece of an aimed job costs the pattern's materials and fee times
--     craft_aim_cost(steps) = 1 + 0.5 x steps above the pattern's rarity   (x1.5, x2, x2.5, x3, x3.5, x4),
-- each material rounded up. Thrift gives back what the piece really cost. Unaimed work is unchanged.
-- The number is a first guess.

create or replace function public.craft_aim_cost(p_steps int) returns numeric
language sql immutable as $$ select 1 + 0.5 * greatest(0, coalesce(p_steps, 0)) $$;
grant execute on function public.craft_aim_cost(int) to authenticated;

CREATE OR REPLACE FUNCTION public.craft_untaxed(p_recipe text, p_times integer DEFAULT 1)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare c public.characters; r public.recipes; n int := greatest(1, least(public.craft_batch_max(), coalesce(p_times, 1))); k text; v int; have int;
  v_carry int; held int; pl int := 0; pf numeric := 0; pe numeric := 0; ps numeric := 0;
  ok int := 0; failed int := 0; junk int := 0; exc int := 0; saved int := 0; units int := 0; xp numeric := 0; xp1 numeric;
  inv_id bigint; inv public.inventory; base text; roll numeric;
  aim text := nullif(current_setting('tv.craft_aim', true), ''); pa numeric := 1; up int := 0;   -- v0162
  cm numeric := 1; gold1 bigint;   -- v0163
begin
  select * into r from public.recipes where id = p_recipe;
  if r.id is null then raise exception 'No workshop has a pattern for that'; end if;
  c := public.craft_require(r.station);
  if r.prof is not null then
    pl := public.prof_level(c.id, r.prof);
    pf := public.craft_fail_chance(pl, r.prof_level, public.train_bonus(c.id, 'craft_safe', r.prof));
    pe := public.craft_exc_chance(pl, r.prof_level, public.train_bonus(c.id, 'craft_exc', r.prof));
    ps := least(0.5, public.train_bonus(c.id, 'craft_save', r.prof));
  end if;
  if r.out_kind = 'item' then select rarity into base from public.item_templates where id = r.out_id; end if;
  -- v0162: aiming at a higher rarity. Only for gear, only above the pattern's own rarity.
  if aim is not null and (r.out_kind <> 'item' or r.kind = 'ammo'
     or aim not in ('common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical')
     or public.rarity_rank(aim) <= public.rarity_rank(base)
     or exists (select 1 from public.item_templates t where t.id = r.out_id and t.slot = 'tome')) then
    aim := null;
  end if;
  if aim is not null then
    pa := public.craft_aim_chance(public.rarity_rank(aim) - public.rarity_rank(base), pl - coalesce(r.prof_level, 0));
    cm := public.craft_aim_cost(public.rarity_rank(aim) - public.rarity_rank(base));   -- v0163: a rarer piece takes more of everything
  end if;
  for k, v in select key, ceil(value::int * cm)::int from jsonb_each_text(r.inputs) loop
    select coalesce(sum(qty), 0) into have from public.character_resources where character_id = c.id and resource_id = k;
    if have < v * n then
      raise exception 'You need % × % (you have %)', v * n, (select name from public.resources where id = k), have;
    end if;
  end loop;
  gold1 := ceil(r.gold * cm)::bigint;
  if c.gold < gold1 * n then raise exception 'The workshop asks % gold for the work. You have %', gold1 * n, c.gold; end if;
  if r.out_kind = 'item' and r.kind <> 'ammo' and public.bag_used(c.id) + n > public.bag_capacity(c.id) then raise exception 'Your bag is full'; end if;
  if r.out_kind = 'consumable' then
    select b.carry into v_carry from public.belt_stats(c.id) b;
    select coalesce(sum(qty), 0) into held from public.character_consumables where character_id = c.id and consumable_id = r.out_id;
    if held + r.out_qty * n > v_carry and not exists (select 1 from public.admins a where a.user_id = c.user_id) then
      raise exception 'Your pouch holds % of those (you have %)', v_carry, held;
    end if;
  end if;
  for k, v in select key, ceil(value::int * cm)::int from jsonb_each_text(r.inputs) loop
    perform public.res_take(c.id, k, v * n);
  end loop;
  update public.characters set gold = gold - gold1 * n where id = c.id;

  xp1 := case when r.kind = 'material' then r.tier else 3 * r.tier end;
  perform set_config('tv.rarity_floor', coalesce(aim, ''), true);
  for i in 1 .. n loop
    if random() < ps then saved := saved + 1; end if;
    roll := random();
    if roll < 1 - (1 - pf) * pa then
      failed := failed + 1;
      xp := xp + xp1 / 3.0;
      if r.out_kind = 'item' and r.kind <> 'ammo' and random() < 0.5 then
        inv_id := public.roll_item(c.id, r.out_id);
        update public.inventory set rarity = 'trash', quality = 'crude',
               quality_mult = round(0.6 * public.rarity_stat_mult('trash', base), 3), bonus = '{}'::jsonb, enchanted = false
         where id = inv_id;
        junk := junk + 1;
      end if;
      continue;
    end if;
    ok := ok + 1;
    xp := xp + xp1 * case when pf > 0 then 1.5 else 1 end;
    if r.out_kind = 'item' then
      if r.kind <> 'ammo' and random() < pe then
        exc := exc + 1;
        for t in 1 .. 5 loop
          inv_id := public.roll_item(c.id, r.out_id);
          select * into inv from public.inventory where id = inv_id;
          exit when public.rarity_rank(inv.rarity) > public.rarity_rank(coalesce(aim, base)) or t = 5;
          delete from public.inventory where id = inv_id;
        end loop;
        if inv.quality in ('crude', 'normal', 'fine') then
          update public.inventory set quality = 'superior',
                 quality_mult = round(quality_mult / case inv.quality when 'crude' then 0.85 when 'normal' then 1 else 1.1 end * 1.2, 3)
           where id = inv_id;
        end if;
        if aim is not null and public.rarity_rank(inv.rarity) > public.rarity_rank(aim) then up := up + 1; end if;
      else
        if r.kind = 'ammo' and random() < pe then exc := exc + 1; perform public.roll_item(c.id, r.out_id); end if;
        inv_id := public.roll_item(c.id, r.out_id);
        if aim is not null and public.rarity_rank((select rarity from public.inventory where id = inv_id)) > public.rarity_rank(aim) then up := up + 1; end if;
      end if;
      units := units + 1;
    else
      units := units + r.out_qty;
      if random() < pe then exc := exc + 1; units := units + r.out_qty; end if;
    end if;
  end loop;
  perform set_config('tv.rarity_floor', '', true);

  if r.out_kind = 'resource' and units > 0 then
    perform public.res_add(c.id, r.out_id, units);
  elsif r.out_kind = 'consumable' and units > 0 then
    insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, r.out_id, units)
    on conflict (character_id, consumable_id) do update set qty = character_consumables.qty + units;
  end if;
  if saved > 0 then
    for k, v in select key, ceil(value::int * cm)::int from jsonb_each_text(r.inputs) loop
      perform public.res_add(c.id, k, v * saved);
    end loop;
  end if;
  perform public.prof_gain(c.id, r.prof, greatest(1, round(xp))::int);
  update public.characters set craft_last = jsonb_build_object('recipe', r.id, 'name', r.name, 'n', n, 'ok', ok, 'failed', failed,
           'junk', junk, 'exc', exc, 'saved', saved, 'units', units, 'at', now(), 'prof', r.prof, 'aim', aim, 'up', up)
   where id = c.id;
  perform public.write_log(c.id, case when ok > 0 then 'loot' else 'loss' end,
    format('%s%s: %s of %s came out%s%s%s%s.', r.name, case when aim is not null then format(' (aiming for %s)', public.rarity_label(aim)) else '' end, ok, n,
      case when exc > 0 then format(', %s exceptional', exc) else '' end,
      case when failed > 0 then format(', %s failed', failed) else '' end,
      case when junk > 0 then format(' (%s left as junk)', junk) else '' end,
      case when saved > 0 then format(', materials kept for %s', saved) else '' end));
  return units;
end $fn$;

select 'patch' as patch;
