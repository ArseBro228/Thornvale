-- v0.12.0: shields and grimoires (tomes) in both hands mean skills only (Arsen's update 7, point 10).
-- Safe to run again.
-- * Two shields, two grimoires, or a grimoire in one hand and a shield in the other: no basic
--   attack. The Attack button becomes Channel (gather 12% mana, ends your turn) and you fight with
--   skills. Armor, Spikes and spell bonuses of what you hold all still count.
-- * One shield or one grimoire next to a weapon (or alone) changes nothing.

create or replace function public.gear_info(cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare g jsonb := public.gear_info_v0110(cid); n_hand int; n_unarmed int; n_sh int; n_gr int;
begin
  select count(*), count(*) filter (where t.wtype in ('knuckles', 'gauntlet')),
         count(*) filter (where t.slot = 'shield'), count(*) filter (where t.wtype = 'grimoire')
    into n_hand, n_unarmed, n_sh, n_gr
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equip_slot in ('hand1', 'hand2') and coalesce(i.durability, 1) > 0;
  g := g || jsonb_build_object('unarmed', n_hand = n_unarmed, 'fist_weapons', n_unarmed);
  if n_hand = 2 and n_sh + n_gr = 2 then
    g := g || jsonb_build_object('no_attack', true,
      'grip', case when n_sh = 2 then 'shields' when n_gr = 2 then 'grimoires' else 'tome_shield' end,
      'unarmed', false);
  end if;
  return g;
end $$;

-- The Channel line fits what you hold.
do $$
declare src text; old text := 'format(''You channel through your grimoires (+%s mana).'', greatest(0, mana_gain))';
begin
  src := pg_get_functiondef('public.battle_act_core(public.battles, text)'::regprocedure);
  if position(old in src) > 0 then
    src := replace(src, old,
      'format(case b.hero -> ''gear'' ->> ''grip'' when ''shields'' then ''Behind your shields you catch your breath (+%s mana).'' '
      || 'when ''tome_shield'' then ''Behind your shield you read from your tome (+%s mana).'' '
      || 'else ''You channel through your grimoires (+%s mana).'' end, greatest(0, mana_gain))');
    execute src;
  elsif position('Behind your shields' in src) = 0 then
    raise exception 'battle_act_core changed: patch the Channel line by hand';
  end if;
end $$;
