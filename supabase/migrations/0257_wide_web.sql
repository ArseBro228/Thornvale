-- v0.34.7 "The wide web": a new shared skill tree. The ring has sixteen places now (the eight classes, seven lands for
-- classes to come and a wild hollow), and the tree has new kinds of nodes:
--   gate    two gates on opposite sides are one node: opening it costs 3 points and you stand on the other side. One pair a hero.
--   fork    two nodes on one crossing: you own one or the other.
--   grow    gets stronger with what the hero has done (hero_deeds), step by step.
--   curse   gives a lot and takes something for it.
--   combo   works with combos (0255) and answers (0256).
--   ring    every circle gives its bonus (ring_fx of the node in the middle) to a hero who owns all of it.
--
-- Effects that need a moment have a key of two halves, "condition:effect" (night:dmg, hi:dmg, combo:mana ...). They sit in
-- fx beside the plain ones, and add up in perk_bonus_map like the rest; worn items may carry them too. web_dmg() puts the
-- sums into the fighter (hero.web.w), and the fight asks when_battle() / when_ring() which conditions hold right now.
--   conditions  any, hi / lo (foe over 70% / under 30% health), night, day, solo, ally (each party member), hurt / full
--               (your health under 35% / over 95%), broke (its Poise is broken), state (it carries a combo state), early /
--               late (turns 1-2 / from turn 8), far / near (3+ steps / 1 step), weak, shield, dot, plain (not a combo)
--   effects     dmg, taken
--   events      start: shield mana mark | combo: dmg heal mana shield crack keep | state:turns | broke: turns heal mana
--               ans: pow rest two | skill:hp | kill: heal mana
--
-- Every hero is moved: the new tree is grown again from their start towards everything they owned, points that are left
-- stay free, and resets are free for 7 days. Re-runnable (heroes are moved once).

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The map
-- ---------------------------------------------------------------------------------------------------------------
alter table public.perks
  add column if not exists ring text,        -- the circle this node belongs to (id of the node in its middle)
  add column if not exists ring_fx jsonb,    -- on the node in the middle: what the full circle gives
  add column if not exists ring_n int,       -- on the node in the middle: how many nodes the circle has
  add column if not exists fork text,        -- the two halves of a fork share this
  add column if not exists gate text,        -- the gate on the other side
  add column if not exists grow jsonb;       -- {deed, goal, steps}: fx is what it gives when full grown
alter table public.perks drop constraint if exists perks_kind_check;
alter table public.perks add constraint perks_kind_check check (kind in
  ('root', 'minor', 'notable', 'keystone', 'start', 'travel', 'sigil', 'gate', 'fork', 'grow', 'curse', 'combo'));

drop table if exists web_new;
create temp table web_new (
  id text, sort int, kind text, name text, branch text, flavor text, x int, y int, links text[], req_level int, rule text, rule_key text, tags text[],
  fx jsonb, start_class text, sigil text, req_start text, ring text, ring_fx jsonb, ring_n int, fork text, gate text, grow jsonb);
-- 1191 nodes, written by scripts/ringtree.mjs. Fields that are missing are empty.
insert into web_new select * from jsonb_populate_recordset(null::web_new, $web$[
{"id":"w_start_wanderer","sort":0,"kind":"start","name":"Wanderer's Crossroads","branch":"Start","x":0,"y":0,"flavor":"No master, no road. Every way leads out from here.","start_class":"wanderer"},
{"id":"w_vigor","sort":1,"kind":"notable","name":"Vigor","branch":"Vigor","x":0,"y":-350,"fx":{"hp_pct":0.06},"tags":["Life"],"ring_fx":{"hp_pct":0.03},"ring_n":4},
{"id":"w_vigor_1","sort":2,"kind":"minor","name":"Life","branch":"Vigor","x":0,"y":-408,"links":["w_vigor_4","w_vigor","w_p7"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_vigor"},
{"id":"w_vigor_2","sort":3,"kind":"minor","name":"Life","branch":"Vigor","x":58,"y":-350,"links":["w_vigor_1"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_vigor"},
{"id":"w_vigor_3","sort":4,"kind":"minor","name":"Life","branch":"Vigor","x":0,"y":-292,"links":["w_vigor_2","w_vigor","w_p85"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_vigor"},
{"id":"w_vigor_4","sort":5,"kind":"minor","name":"Life","branch":"Vigor","x":-58,"y":-350,"links":["w_vigor_3","w_precision_2"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_vigor"},
{"id":"w_warding","sort":6,"kind":"notable","name":"Warding","branch":"Warding","x":247,"y":-247,"fx":{"res_all":0.05},"tags":["Resist"],"ring_fx":{"res_all":0.025},"ring_n":4},
{"id":"w_warding_1","sort":7,"kind":"minor","name":"Resist","branch":"Warding","x":288,"y":-288,"links":["w_warding_4","w_warding","w_p18"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_warding"},
{"id":"w_warding_2","sort":8,"kind":"minor","name":"Resist","branch":"Warding","x":288,"y":-206,"links":["w_warding_1"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_warding"},
{"id":"w_warding_3","sort":9,"kind":"minor","name":"Resist","branch":"Warding","x":206,"y":-206,"links":["w_warding_2","w_warding","w_p86"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_warding"},
{"id":"w_warding_4","sort":10,"kind":"minor","name":"Resist","branch":"Warding","x":206,"y":-288,"links":["w_warding_3","w_vigor_2"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_warding"},
{"id":"w_kingslayer","sort":11,"kind":"notable","name":"Kingslayer","branch":"Kingslayer","x":350,"y":0,"fx":{"boss_pct":0.1},"tags":["Crit"],"ring_fx":{"boss_pct":0.05},"ring_n":4},
{"id":"w_kingslayer_1","sort":12,"kind":"minor","name":"Crit","branch":"Kingslayer","x":408,"y":0,"links":["w_kingslayer_4","w_kingslayer","w_p29"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_kingslayer"},
{"id":"w_kingslayer_2","sort":13,"kind":"minor","name":"Crit","branch":"Kingslayer","x":350,"y":58,"links":["w_kingslayer_1"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_kingslayer"},
{"id":"w_kingslayer_3","sort":14,"kind":"minor","name":"Crit","branch":"Kingslayer","x":292,"y":0,"links":["w_kingslayer_2","w_kingslayer","w_p87"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_kingslayer"},
{"id":"w_kingslayer_4","sort":15,"kind":"minor","name":"Crit","branch":"Kingslayer","x":350,"y":-58,"links":["w_kingslayer_3","w_warding_2"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_kingslayer"},
{"id":"w_deep_breath","sort":16,"kind":"notable","name":"Deep Breath","branch":"Deep Breath","x":247,"y":247,"fx":{"mregen":0.006,"mana_pct":0.08},"tags":["Mana"],"ring_fx":{"mregen":0.003,"mana_pct":0.04},"ring_n":4},
{"id":"w_deep_breath_1","sort":17,"kind":"minor","name":"Mana","branch":"Deep Breath","x":288,"y":288,"links":["w_deep_breath_4","w_deep_breath","w_p40"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_deep_breath"},
{"id":"w_deep_breath_2","sort":18,"kind":"minor","name":"Mana","branch":"Deep Breath","x":206,"y":288,"links":["w_deep_breath_1"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_deep_breath"},
{"id":"w_deep_breath_3","sort":19,"kind":"minor","name":"Mana","branch":"Deep Breath","x":206,"y":206,"links":["w_deep_breath_2","w_deep_breath","w_p88"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_deep_breath"},
{"id":"w_deep_breath_4","sort":20,"kind":"minor","name":"Mana","branch":"Deep Breath","x":288,"y":206,"links":["w_deep_breath_3","w_kingslayer_2"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_deep_breath"},
{"id":"w_scholar","sort":21,"kind":"notable","name":"Scholar","branch":"Scholar","x":0,"y":350,"fx":{"xp_pct":0.08},"tags":["Wealth"],"ring_fx":{"xp_pct":0.04},"ring_n":4},
{"id":"w_scholar_1","sort":22,"kind":"minor","name":"Wealth","branch":"Scholar","x":0,"y":408,"links":["w_scholar_4","w_scholar","w_p51"],"fx":{"gold_pct":0.04},"tags":["Wealth"],"ring":"w_scholar"},
{"id":"w_scholar_2","sort":23,"kind":"minor","name":"Wealth","branch":"Scholar","x":-58,"y":350,"links":["w_scholar_1"],"fx":{"xp_pct":0.03},"tags":["Wealth"],"ring":"w_scholar"},
{"id":"w_scholar_3","sort":24,"kind":"minor","name":"Wealth","branch":"Scholar","x":0,"y":292,"links":["w_scholar_2","w_scholar","w_p89"],"fx":{"loot_pct":0.03},"tags":["Wealth"],"ring":"w_scholar"},
{"id":"w_scholar_4","sort":25,"kind":"minor","name":"Wealth","branch":"Scholar","x":58,"y":350,"links":["w_scholar_3","w_deep_breath_2"],"fx":{"gold_pct":0.04},"tags":["Wealth"],"ring":"w_scholar"},
{"id":"w_fortune","sort":26,"kind":"notable","name":"Fortune","branch":"Fortune","x":-247,"y":247,"fx":{"gold_pct":0.1,"loot_pct":0.05},"tags":["Wealth"],"ring_fx":{"gold_pct":0.05,"loot_pct":0.025},"ring_n":4},
{"id":"w_fortune_1","sort":27,"kind":"minor","name":"Wealth","branch":"Fortune","x":-288,"y":288,"links":["w_fortune_4","w_fortune","w_p62"],"fx":{"xp_pct":0.03},"tags":["Wealth"],"ring":"w_fortune"},
{"id":"w_fortune_2","sort":28,"kind":"minor","name":"Wealth","branch":"Fortune","x":-288,"y":206,"links":["w_fortune_1"],"fx":{"loot_pct":0.03},"tags":["Wealth"],"ring":"w_fortune"},
{"id":"w_fortune_3","sort":29,"kind":"minor","name":"Wealth","branch":"Fortune","x":-206,"y":206,"links":["w_fortune_2","w_fortune","w_p90"],"fx":{"gold_pct":0.04},"tags":["Wealth"],"ring":"w_fortune"},
{"id":"w_fortune_4","sort":30,"kind":"minor","name":"Wealth","branch":"Fortune","x":-206,"y":288,"links":["w_fortune_3","w_scholar_2"],"fx":{"xp_pct":0.03},"tags":["Wealth"],"ring":"w_fortune"},
{"id":"w_wayfarer","sort":31,"kind":"notable","name":"Wayfarer","branch":"Wayfarer","x":-350,"y":0,"fx":{"hunt_speed":0.06},"tags":["Wealth"],"ring_fx":{"hunt_speed":0.03},"ring_n":4},
{"id":"w_wayfarer_1","sort":32,"kind":"minor","name":"Wealth","branch":"Wayfarer","x":-408,"y":0,"links":["w_wayfarer_4","w_wayfarer","w_p69"],"fx":{"xp_pct":0.03},"tags":["Wealth"],"ring":"w_wayfarer"},
{"id":"w_wayfarer_2","sort":33,"kind":"minor","name":"Wealth","branch":"Wayfarer","x":-350,"y":-58,"links":["w_wayfarer_1"],"fx":{"loot_pct":0.03},"tags":["Wealth"],"ring":"w_wayfarer"},
{"id":"w_wayfarer_3","sort":34,"kind":"minor","name":"Wealth","branch":"Wayfarer","x":-292,"y":0,"links":["w_wayfarer_2","w_wayfarer","w_p91"],"fx":{"gold_pct":0.04},"tags":["Wealth"],"ring":"w_wayfarer"},
{"id":"w_wayfarer_4","sort":35,"kind":"minor","name":"Wealth","branch":"Wayfarer","x":-350,"y":58,"links":["w_wayfarer_3","w_fortune_2"],"fx":{"xp_pct":0.03},"tags":["Wealth"],"ring":"w_wayfarer"},
{"id":"w_precision","sort":36,"kind":"notable","name":"Precision","branch":"Precision","x":-247,"y":-247,"fx":{"acc":0.03,"crit":0.02},"tags":["Crit"],"ring_fx":{"acc":0.015,"crit":0.01},"ring_n":4},
{"id":"w_precision_1","sort":37,"kind":"minor","name":"Crit","branch":"Precision","x":-288,"y":-288,"links":["w_precision_4","w_precision","w_p80"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_precision"},
{"id":"w_precision_2","sort":38,"kind":"minor","name":"Crit","branch":"Precision","x":-206,"y":-288,"links":["w_precision_1"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_precision"},
{"id":"w_precision_3","sort":39,"kind":"minor","name":"Crit","branch":"Precision","x":-206,"y":-206,"links":["w_precision_2","w_precision","w_p92"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_precision"},
{"id":"w_precision_4","sort":40,"kind":"minor","name":"Crit","branch":"Precision","x":-288,"y":-206,"links":["w_precision_3","w_wayfarer_2"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_precision"},
{"id":"w_earthen_might","sort":41,"kind":"notable","name":"Earthen Might","branch":"Earthen Might","x":264,"y":-637,"fx":{"pen":0.03,"dmg_physical":0.08},"tags":["Physical","Armor"],"ring_fx":{"pen":0.015,"dmg_physical":0.04},"flavor":"Stone and root push back.","ring_n":6},
{"id":"w_earthen_might_1","sort":42,"kind":"minor","name":"Physical","branch":"Earthen Might","x":292,"y":-704,"links":["w_earthen_might_6","w_earthen_might","w_p11"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_earthen_might"},
{"id":"w_earthen_might_2","sort":43,"kind":"minor","name":"Armor","branch":"Earthen Might","x":335,"y":-647,"links":["w_earthen_might_1","w_p96"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_earthen_might"},
{"id":"w_sigil_rot","sort":44,"kind":"sigil","name":"Rot Sigil","branch":"Earthen Might","x":308,"y":-580,"links":["w_earthen_might_2"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"rule":"Unlocks the Rot Sigil for your skills (Poison or Summon skills): Damage skills leave the foe rotting for 3 turns (20% of your attack each turn). Summons deal poison damage and are 15% stronger.","sigil":"rot","ring":"w_earthen_might"},
{"id":"w_earthen_might_4","sort":45,"kind":"minor","name":"Armor","branch":"Earthen Might","x":236,"y":-571,"links":["w_sigil_rot","w_earthen_might"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_earthen_might"},
{"id":"w_earthen_might_5","sort":46,"kind":"minor","name":"Physical","branch":"Earthen Might","x":193,"y":-628,"links":["w_earthen_might_4"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_earthen_might"},
{"id":"w_earthen_might_6","sort":47,"kind":"minor","name":"Armor","branch":"Earthen Might","x":220,"y":-695,"links":["w_earthen_might_5","w_p94"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_earthen_might"},
{"id":"w_venom_lore","sort":48,"kind":"notable","name":"Venom Lore","branch":"Venom Lore","x":637,"y":-264,"fx":{"lifesteal":0.02,"dmg_poison":0.06},"tags":["Poison","Recovery"],"ring_fx":{"lifesteal":0.01,"dmg_poison":0.03},"flavor":"Every venom is a medicine in the right dose.","ring_n":6},
{"id":"w_venom_lore_1","sort":49,"kind":"minor","name":"Poison","branch":"Venom Lore","x":704,"y":-292,"links":["w_venom_lore_6","w_venom_lore","w_p22"],"fx":{"dmg_poison":0.05},"tags":["Poison"],"ring":"w_venom_lore"},
{"id":"w_venom_lore_2","sort":50,"kind":"minor","name":"Recovery","branch":"Venom Lore","x":695,"y":-220,"links":["w_venom_lore_1","w_p100"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_venom_lore"},
{"id":"w_sigil_overcharge","sort":51,"kind":"sigil","name":"Overcharge Sigil","branch":"Venom Lore","x":628,"y":-193,"links":["w_venom_lore_2"],"fx":{"dmg_poison":0.05},"tags":["Poison"],"rule":"Unlocks the Overcharge Sigil for your skills (Spells): +35% power (damage, healing and shields), but the skill costs 50% more mana.","sigil":"overcharge","ring":"w_venom_lore"},
{"id":"w_venom_lore_4","sort":52,"kind":"minor","name":"Recovery","branch":"Venom Lore","x":571,"y":-236,"links":["w_sigil_overcharge","w_venom_lore"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_venom_lore"},
{"id":"w_venom_lore_5","sort":53,"kind":"minor","name":"Poison","branch":"Venom Lore","x":580,"y":-308,"links":["w_venom_lore_4"],"fx":{"dmg_poison":0.05},"tags":["Poison"],"ring":"w_venom_lore"},
{"id":"w_venom_lore_6","sort":54,"kind":"minor","name":"Recovery","branch":"Venom Lore","x":647,"y":-335,"links":["w_venom_lore_5","w_p98"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_venom_lore"},
{"id":"w_frost_grave","sort":55,"kind":"notable","name":"Frost Grave","branch":"Frost Grave","x":637,"y":264,"fx":{"dmg_frost":0.06,"dmg_shadow":0.06},"tags":["Frost","Shadow"],"ring_fx":{"dmg_frost":0.03,"dmg_shadow":0.03},"flavor":"Cold keeps the dead fresh.","ring_n":6},
{"id":"w_frost_grave_1","sort":56,"kind":"minor","name":"Frost","branch":"Frost Grave","x":704,"y":292,"links":["w_frost_grave_6","w_frost_grave","w_p33"],"fx":{"dmg_frost":0.05},"tags":["Frost"],"ring":"w_frost_grave"},
{"id":"w_frost_grave_2","sort":57,"kind":"minor","name":"Shadow","branch":"Frost Grave","x":647,"y":335,"links":["w_frost_grave_1","w_p104"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_frost_grave"},
{"id":"w_sigil_split","sort":58,"kind":"sigil","name":"Split Sigil","branch":"Frost Grave","x":580,"y":308,"links":["w_frost_grave_2"],"fx":{"dmg_frost":0.05},"tags":["Frost"],"rule":"Unlocks the Split Sigil for your skills (Melee or Ranged damage skills): The skill hits twice as many times at 60% power each.","sigil":"split","ring":"w_frost_grave"},
{"id":"w_frost_grave_4","sort":59,"kind":"minor","name":"Shadow","branch":"Frost Grave","x":571,"y":236,"links":["w_sigil_split","w_frost_grave"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_frost_grave"},
{"id":"w_frost_grave_5","sort":60,"kind":"minor","name":"Frost","branch":"Frost Grave","x":628,"y":193,"links":["w_frost_grave_4"],"fx":{"dmg_frost":0.05},"tags":["Frost"],"ring":"w_frost_grave"},
{"id":"w_frost_grave_6","sort":61,"kind":"minor","name":"Shadow","branch":"Frost Grave","x":695,"y":220,"links":["w_frost_grave_5","w_p102"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_frost_grave"},
{"id":"w_arcane_font","sort":62,"kind":"notable","name":"Arcane Font","branch":"Arcane Font","x":264,"y":637,"fx":{"mregen":0.008,"dmg_arcane":0.08},"tags":["Arcane","Mana"],"ring_fx":{"mregen":0.004,"dmg_arcane":0.04},"flavor":"A spring of raw power under the chapel.","ring_n":6},
{"id":"w_arcane_font_1","sort":63,"kind":"minor","name":"Arcane","branch":"Arcane Font","x":292,"y":704,"links":["w_arcane_font_6","w_arcane_font","w_p44"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_arcane_font"},
{"id":"w_arcane_font_2","sort":64,"kind":"minor","name":"Mana","branch":"Arcane Font","x":220,"y":695,"links":["w_arcane_font_1","w_p108"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_arcane_font"},
{"id":"w_sigil_leech","sort":65,"kind":"sigil","name":"Leech Sigil","branch":"Arcane Font","x":193,"y":628,"links":["w_arcane_font_2"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"rule":"Unlocks the Leech Sigil for your skills (Melee or Shadow damage skills): 10% of the damage the skill deals comes back as health.","sigil":"leech","ring":"w_arcane_font"},
{"id":"w_arcane_font_4","sort":66,"kind":"minor","name":"Mana","branch":"Arcane Font","x":236,"y":571,"links":["w_sigil_leech","w_arcane_font"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_arcane_font"},
{"id":"w_arcane_font_5","sort":67,"kind":"minor","name":"Arcane","branch":"Arcane Font","x":308,"y":580,"links":["w_arcane_font_4"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_arcane_font"},
{"id":"w_arcane_font_6","sort":68,"kind":"minor","name":"Mana","branch":"Arcane Font","x":335,"y":647,"links":["w_arcane_font_5","w_p106"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_arcane_font"},
{"id":"w_storm_chorus","sort":69,"kind":"notable","name":"Storm Chorus","branch":"Storm Chorus","x":-264,"y":637,"fx":{"skill_pct":0.03,"dmg_lightning":0.08},"tags":["Lightning","Song"],"ring_fx":{"skill_pct":0.015,"dmg_lightning":0.04},"flavor":"Thunder keeps the beat.","ring_n":6},
{"id":"w_storm_chorus_1","sort":70,"kind":"minor","name":"Lightning","branch":"Storm Chorus","x":-292,"y":704,"links":["w_storm_chorus_6","w_storm_chorus","w_p55"],"fx":{"dmg_lightning":0.05},"tags":["Lightning"],"ring":"w_storm_chorus"},
{"id":"w_storm_chorus_2","sort":71,"kind":"minor","name":"Song","branch":"Storm Chorus","x":-335,"y":647,"links":["w_storm_chorus_1","w_p112"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_storm_chorus"},
{"id":"w_sigil_venom","sort":72,"kind":"sigil","name":"Venom Sigil","branch":"Storm Chorus","x":-308,"y":580,"links":["w_storm_chorus_2"],"fx":{"dmg_lightning":0.05},"tags":["Lightning"],"rule":"Unlocks the Venom Sigil for your skills (Damage skills): The skill deals poison damage instead of its own type.","sigil":"venom","ring":"w_storm_chorus"},
{"id":"w_storm_chorus_4","sort":73,"kind":"minor","name":"Song","branch":"Storm Chorus","x":-236,"y":571,"links":["w_sigil_venom","w_storm_chorus"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_storm_chorus"},
{"id":"w_storm_chorus_5","sort":74,"kind":"minor","name":"Lightning","branch":"Storm Chorus","x":-193,"y":628,"links":["w_storm_chorus_4"],"fx":{"dmg_lightning":0.05},"tags":["Lightning"],"ring":"w_storm_chorus"},
{"id":"w_storm_chorus_6","sort":75,"kind":"minor","name":"Song","branch":"Storm Chorus","x":-220,"y":695,"links":["w_storm_chorus_5","w_p110"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_storm_chorus"},
{"id":"w_fire_arrows","sort":76,"kind":"notable","name":"Fire Arrows","branch":"Fire Arrows","x":-637,"y":264,"fx":{"dmg_fire":0.08,"ranged_pct":0.03},"tags":["Fire","Ranged"],"ring_fx":{"dmg_fire":0.04,"ranged_pct":0.015},"flavor":"Pitch, rag and a lantern.","ring_n":6},
{"id":"w_fire_arrows_1","sort":77,"kind":"minor","name":"Fire","branch":"Fire Arrows","x":-704,"y":292,"links":["w_fire_arrows_6","w_fire_arrows","w_p126"],"fx":{"dmg_fire":0.05},"tags":["Fire"],"ring":"w_fire_arrows"},
{"id":"w_fire_arrows_2","sort":78,"kind":"minor","name":"Ranged","branch":"Fire Arrows","x":-695,"y":220,"links":["w_fire_arrows_1","w_p116"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_fire_arrows"},
{"id":"w_sigil_arcana","sort":79,"kind":"sigil","name":"Brand of Arcana","branch":"Fire Arrows","x":-628,"y":193,"links":["w_fire_arrows_2"],"fx":{"dmg_fire":0.05},"tags":["Fire"],"rule":"Unlocks the Brand of Arcana for your skills (Damage skills): The skill deals arcane damage instead of its own type.","sigil":"arcana","ring":"w_fire_arrows"},
{"id":"w_fire_arrows_4","sort":80,"kind":"minor","name":"Ranged","branch":"Fire Arrows","x":-571,"y":236,"links":["w_sigil_arcana","w_fire_arrows"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_fire_arrows"},
{"id":"w_fire_arrows_5","sort":81,"kind":"minor","name":"Fire","branch":"Fire Arrows","x":-580,"y":308,"links":["w_fire_arrows_4"],"fx":{"dmg_fire":0.05},"tags":["Fire"],"ring":"w_fire_arrows"},
{"id":"w_fire_arrows_6","sort":82,"kind":"minor","name":"Ranged","branch":"Fire Arrows","x":-647,"y":335,"links":["w_fire_arrows_5","w_p114"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_fire_arrows"},
{"id":"w_shadow_step","sort":83,"kind":"notable","name":"Shadow Step","branch":"Shadow Step","x":-637,"y":-264,"fx":{"dodge":0.02,"dmg_shadow":0.06},"tags":["Shadow","Dodge"],"ring_fx":{"dodge":0.01,"dmg_shadow":0.03},"flavor":"Into the dark between two heartbeats.","ring_n":6},
{"id":"w_shadow_step_1","sort":84,"kind":"minor","name":"Shadow","branch":"Shadow Step","x":-704,"y":-292,"links":["w_shadow_step_6","w_shadow_step","w_p73"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_shadow_step"},
{"id":"w_shadow_step_2","sort":85,"kind":"minor","name":"Dodge","branch":"Shadow Step","x":-647,"y":-335,"links":["w_shadow_step_1","w_p120"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_shadow_step"},
{"id":"w_sigil_ember","sort":86,"kind":"sigil","name":"Ember Sigil","branch":"Shadow Step","x":-580,"y":-308,"links":["w_shadow_step_2"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"rule":"Unlocks the Ember Sigil for your skills (Damage skills): The skill deals fire damage and sets the foe burning for 2 turns (15% of your attack) if it has no damage over time already.","sigil":"ember","ring":"w_shadow_step"},
{"id":"w_shadow_step_4","sort":87,"kind":"minor","name":"Dodge","branch":"Shadow Step","x":-571,"y":-236,"links":["w_sigil_ember","w_shadow_step"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_shadow_step"},
{"id":"w_shadow_step_5","sort":88,"kind":"minor","name":"Shadow","branch":"Shadow Step","x":-628,"y":-193,"links":["w_shadow_step_4"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_shadow_step"},
{"id":"w_shadow_step_6","sort":89,"kind":"minor","name":"Dodge","branch":"Shadow Step","x":-695,"y":-220,"links":["w_shadow_step_5","w_p118"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_shadow_step"},
{"id":"w_endurance","sort":90,"kind":"notable","name":"Endurance","branch":"Endurance","x":-264,"y":-637,"fx":{"regen":0.002,"hp_pct":0.08},"tags":["Life","Recovery"],"ring_fx":{"regen":0.001,"hp_pct":0.04},"flavor":"Get up. Again.","ring_n":6},
{"id":"w_endurance_1","sort":91,"kind":"minor","name":"Life","branch":"Endurance","x":-292,"y":-704,"links":["w_endurance_6","w_endurance","w_p84"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_endurance"},
{"id":"w_endurance_2","sort":92,"kind":"minor","name":"Recovery","branch":"Endurance","x":-220,"y":-695,"links":["w_endurance_1","w_p124"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_endurance"},
{"id":"w_sigil_mending","sort":93,"kind":"sigil","name":"Mending Sigil","branch":"Endurance","x":-193,"y":-628,"links":["w_endurance_2"],"fx":{"hp_pct":0.04},"tags":["Life"],"rule":"Unlocks the Mending Sigil for your skills (Healing or shield skills): Heals 20% more and also shields you for 5% of your max health.","sigil":"mending","ring":"w_endurance"},
{"id":"w_endurance_4","sort":94,"kind":"minor","name":"Recovery","branch":"Endurance","x":-236,"y":-571,"links":["w_sigil_mending","w_endurance"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_endurance"},
{"id":"w_endurance_5","sort":95,"kind":"minor","name":"Life","branch":"Endurance","x":-308,"y":-580,"links":["w_endurance_4"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_endurance"},
{"id":"w_endurance_6","sort":96,"kind":"minor","name":"Recovery","branch":"Endurance","x":-335,"y":-647,"links":["w_endurance_5","w_p122"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_endurance"},
{"id":"w_start_warden","sort":97,"kind":"start","name":"warden","branch":"Start","x":0,"y":-1300,"start_class":"warden"},
{"id":"w_iron_hide","sort":98,"kind":"notable","name":"Iron Hide","branch":"Iron Hide","x":0,"y":-1010,"fx":{"def_pct":0.15,"res_all":0.04},"tags":["Armor","Life"],"ring_fx":{"start:shield":0.1},"flavor":"Scarred leather over scarred skin.","ring_n":5},
{"id":"w_iron_hide_1","sort":99,"kind":"minor","name":"Armor","branch":"Iron Hide","x":0,"y":-1082,"links":["w_iron_hide_5","w_iron_hide","w_p1"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_iron_hide"},
{"id":"w_iron_hide_2","sort":100,"kind":"minor","name":"Life","branch":"Iron Hide","x":68,"y":-1032,"links":["w_iron_hide_1"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_iron_hide"},
{"id":"w_iron_hide_3","sort":101,"kind":"minor","name":"Armor","branch":"Iron Hide","x":42,"y":-952,"links":["w_iron_hide_2","w_iron_hide"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_iron_hide"},
{"id":"w_iron_hide_4","sort":102,"kind":"minor","name":"Life","branch":"Iron Hide","x":-42,"y":-952,"links":["w_iron_hide_3"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_iron_hide"},
{"id":"w_iron_hide_5","sort":103,"kind":"minor","name":"Armor","branch":"Iron Hide","x":-68,"y":-1032,"links":["w_iron_hide_4"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_iron_hide"},
{"id":"w_shield_wall","sort":104,"kind":"notable","name":"Shield Wall","branch":"Shield Wall","x":-165,"y":-1496,"fx":{"block":0.06,"def_pct":0.06},"tags":["Block","Armor"],"ring_fx":{"block":0.03,"def_pct":0.03},"flavor":"Shoulder to shoulder, nothing passes.","ring_n":6},
{"id":"w_shield_wall_1","sort":105,"kind":"minor","name":"Block","branch":"Shield Wall","x":-173,"y":-1567,"links":["w_shield_wall_6","w_shield_wall"],"fx":{"block":0.02},"tags":["Block"],"ring":"w_shield_wall"},
{"id":"w_shield_wall_2","sort":106,"kind":"minor","name":"Armor","branch":"Shield Wall","x":-107,"y":-1539,"links":["w_shield_wall_1"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_shield_wall"},
{"id":"w_shield_wall_3","sort":107,"kind":"minor","name":"Block","branch":"Shield Wall","x":-99,"y":-1467,"links":["w_shield_wall_2","w_p2"],"fx":{"block":0.02},"tags":["Block"],"ring":"w_shield_wall"},
{"id":"wa_crown_of_thorns","sort":108,"kind":"notable","name":"Crown of Thorns","branch":"Shield Wall","x":-157,"y":-1424,"links":["w_shield_wall_3","w_shield_wall"],"req_level":20,"fx":{"thorns":0.35},"tags":["Block","Armor"],"flavor":"The Wardens' old oath, worn as a circlet of briar.","rule":"Your reflected damage is counted from the full blow, before your armor and Physical Resistance soften it. Without the Crown, thorns only reflect the damage that gets through.","ring":"w_shield_wall"},
{"id":"w_shield_wall_5","sort":109,"kind":"minor","name":"Block","branch":"Shield Wall","x":-223,"y":-1453,"links":["wa_crown_of_thorns"],"fx":{"block":0.02},"tags":["Block"],"ring":"w_shield_wall"},
{"id":"w_shield_wall_6","sort":110,"kind":"minor","name":"Armor","branch":"Shield Wall","x":-231,"y":-1525,"links":["w_shield_wall_5"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_shield_wall"},
{"id":"w_heavy_hand","sort":111,"kind":"notable","name":"Heavy Hand","branch":"Heavy Hand","x":0,"y":-1740,"fx":{"melee_pct":0.1,"dmg_physical":0.06},"tags":["Melee","Physical"],"ring_fx":{"melee_pct":0.05,"dmg_physical":0.03},"flavor":"Two hands on the haft, all your weight behind it.","ring_n":8},
{"id":"w_heavy_hand_1","sort":112,"kind":"minor","name":"Melee","branch":"Heavy Hand","x":0,"y":-1824,"links":["w_heavy_hand_8","w_heavy_hand"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_heavy_hand"},
{"id":"w_heavy_hand_2","sort":113,"kind":"minor","name":"Physical","branch":"Heavy Hand","x":59,"y":-1799,"links":["w_heavy_hand_1"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_heavy_hand"},
{"id":"w_heavy_hand_3","sort":114,"kind":"minor","name":"Melee","branch":"Heavy Hand","x":84,"y":-1740,"links":["w_heavy_hand_2"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_heavy_hand"},
{"id":"w_heavy_hand_4","sort":115,"kind":"minor","name":"Physical","branch":"Heavy Hand","x":59,"y":-1681,"links":["w_heavy_hand_3","w_hold_the_gate_6"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_heavy_hand"},
{"id":"w_crushing_blow","sort":116,"kind":"notable","name":"Crushing Blow","branch":"Heavy Hand","x":0,"y":-1656,"links":["w_heavy_hand_4","w_heavy_hand"],"fx":{"pen":0.03,"crit_dmg":0.25},"tags":["Melee","Physical"],"flavor":"Some blows are not meant to be parried.","ring":"w_heavy_hand"},
{"id":"w_heavy_hand_6","sort":117,"kind":"minor","name":"Physical","branch":"Heavy Hand","x":-59,"y":-1681,"links":["w_crushing_blow","w_shield_wall_2"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_heavy_hand"},
{"id":"w_heavy_hand_7","sort":118,"kind":"minor","name":"Melee","branch":"Heavy Hand","x":-84,"y":-1740,"links":["w_heavy_hand_6"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_heavy_hand"},
{"id":"w_heavy_hand_8","sort":119,"kind":"minor","name":"Physical","branch":"Heavy Hand","x":-59,"y":-1799,"links":["w_heavy_hand_7"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_heavy_hand"},
{"id":"w_hold_the_gate","sort":120,"kind":"notable","name":"Hold the Gate","branch":"Hold the Gate","x":165,"y":-1496,"fx":{"regen":0.003,"hp_pct":0.1},"tags":["Life","Recovery"],"ring_fx":{"regen":0.002,"hp_pct":0.05},"flavor":"The last Warden standing keeps the gate.","ring_n":6},
{"id":"w_hold_the_gate_1","sort":121,"kind":"minor","name":"Life","branch":"Hold the Gate","x":173,"y":-1567,"links":["w_hold_the_gate_6","w_hold_the_gate"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_hold_the_gate"},
{"id":"w_hold_the_gate_2","sort":122,"kind":"minor","name":"Recovery","branch":"Hold the Gate","x":231,"y":-1525,"links":["w_hold_the_gate_1"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_hold_the_gate"},
{"id":"w_hold_the_gate_3","sort":123,"kind":"minor","name":"Life","branch":"Hold the Gate","x":223,"y":-1453,"links":["w_hold_the_gate_2"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_hold_the_gate"},
{"id":"w_hold_the_gate_4","sort":124,"kind":"minor","name":"Recovery","branch":"Hold the Gate","x":157,"y":-1424,"links":["w_hold_the_gate_3","w_hold_the_gate"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_hold_the_gate"},
{"id":"w_hold_the_gate_5","sort":125,"kind":"minor","name":"Life","branch":"Hold the Gate","x":99,"y":-1467,"links":["w_hold_the_gate_4","w_p3"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_hold_the_gate"},
{"id":"w_hold_the_gate_6","sort":126,"kind":"minor","name":"Recovery","branch":"Hold the Gate","x":107,"y":-1539,"links":["w_hold_the_gate_5"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_hold_the_gate"},
{"id":"w_p1","sort":127,"kind":"travel","name":"Vitality","branch":"Travel","x":19,"y":-1191,"links":["w_start_warden"],"fx":{"a_vit":4}},
{"id":"w_p2","sort":128,"kind":"travel","name":"Vitality","branch":"Travel","x":-51,"y":-1383,"links":["w_start_warden"],"fx":{"a_vit":4}},
{"id":"w_p3","sort":129,"kind":"travel","name":"Vitality","branch":"Travel","x":44,"y":-1387,"links":["w_start_warden"],"fx":{"a_vit":4}},
{"id":"w_p4","sort":130,"kind":"travel","name":"Vitality","branch":"Travel","x":23,"y":-844,"links":["w_iron_hide_3"],"fx":{"a_vit":4}},
{"id":"w_p5","sort":131,"kind":"travel","name":"Strength","branch":"Travel","x":10,"y":-735,"links":["w_p4"],"fx":{"a_str":4}},
{"id":"w_p6","sort":132,"kind":"travel","name":"Vitality","branch":"Travel","x":1,"y":-627,"links":["w_p5"],"fx":{"a_vit":4}},
{"id":"w_p7","sort":133,"kind":"travel","name":"Strength","branch":"Travel","x":-2,"y":-518,"links":["w_p6"],"fx":{"a_str":4}},
{"id":"w_start_mimic","sort":134,"kind":"start","name":"Mimic","branch":"Start","x":497,"y":-1201,"start_class":"mimic"},
{"id":"w_stolen_hide","sort":135,"kind":"notable","name":"Stolen Hide","branch":"Stolen Hide","x":387,"y":-933,"fx":{"def_pct":0.1,"hp_pct":0.05},"tags":["Armor","Life"],"ring_fx":{"combo:mana":0.03},"flavor":"It fits better than it should.","ring_n":5},
{"id":"w_stolen_hide_1","sort":136,"kind":"minor","name":"Armor","branch":"Stolen Hide","x":414,"y":-1000,"links":["w_stolen_hide_5","w_stolen_hide","w_p8"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_stolen_hide"},
{"id":"w_stolen_hide_2","sort":137,"kind":"minor","name":"Life","branch":"Stolen Hide","x":458,"y":-927,"links":["w_stolen_hide_1"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_stolen_hide"},
{"id":"w_stolen_hide_3","sort":138,"kind":"minor","name":"Armor","branch":"Stolen Hide","x":403,"y":-863,"links":["w_stolen_hide_2","w_stolen_hide"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_stolen_hide"},
{"id":"w_stolen_hide_4","sort":139,"kind":"minor","name":"Life","branch":"Stolen Hide","x":325,"y":-895,"links":["w_stolen_hide_3"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_stolen_hide"},
{"id":"w_stolen_hide_5","sort":140,"kind":"minor","name":"Armor","branch":"Stolen Hide","x":332,"y":-980,"links":["w_stolen_hide_4"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_stolen_hide"},
{"id":"w_false_face","sort":141,"kind":"notable","name":"False Face","branch":"False Face","x":420,"y":-1445,"fx":{"dmg_shadow":0.08,"dodge":0.02},"tags":["Shadow","Dodge"],"ring_fx":{"dmg_shadow":0.04,"dodge":0.01},"flavor":"They were looking at the wrong one.","ring_n":6},
{"id":"w_false_face_1","sort":142,"kind":"minor","name":"Shadow","branch":"False Face","x":440,"y":-1514,"links":["w_false_face_6","w_false_face"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_false_face"},
{"id":"w_false_face_2","sort":143,"kind":"minor","name":"Dodge","branch":"False Face","x":490,"y":-1462,"links":["w_false_face_1"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_false_face"},
{"id":"w_false_face_3","sort":144,"kind":"minor","name":"Shadow","branch":"False Face","x":470,"y":-1393,"links":["w_false_face_2","w_p9"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_false_face"},
{"id":"w_false_face_4","sort":145,"kind":"minor","name":"Dodge","branch":"False Face","x":400,"y":-1376,"links":["w_false_face_3","w_false_face"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_false_face"},
{"id":"w_false_face_5","sort":146,"kind":"minor","name":"Shadow","branch":"False Face","x":350,"y":-1428,"links":["w_false_face_4"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_false_face"},
{"id":"w_false_face_6","sort":147,"kind":"minor","name":"Dodge","branch":"False Face","x":370,"y":-1497,"links":["w_false_face_5"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_false_face"},
{"id":"w_echo_chamber","sort":148,"kind":"notable","name":"Echo Chamber","branch":"Echo Chamber","x":666,"y":-1608,"fx":{"melee_pct":0.06,"double_strike":0.05},"tags":["Melee","Crit"],"ring_fx":{"melee_pct":0.03,"double_strike":0.025},"flavor":"Everything you do comes back once more.","ring_n":8},
{"id":"w_echo_chamber_1","sort":149,"kind":"minor","name":"Melee","branch":"Echo Chamber","x":698,"y":-1685,"links":["w_echo_chamber_8","w_echo_chamber"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_echo_chamber"},
{"id":"w_echo_chamber_2","sort":150,"kind":"minor","name":"Crit","branch":"Echo Chamber","x":743,"y":-1640,"links":["w_echo_chamber_1"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_echo_chamber"},
{"id":"w_echo_chamber_3","sort":151,"kind":"minor","name":"Melee","branch":"Echo Chamber","x":743,"y":-1575,"links":["w_echo_chamber_2"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_echo_chamber"},
{"id":"w_echo_chamber_4","sort":152,"kind":"minor","name":"Crit","branch":"Echo Chamber","x":698,"y":-1530,"links":["w_echo_chamber_3","w_quick_study_6"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_echo_chamber"},
{"id":"w_perfect_copy","sort":153,"kind":"notable","name":"Perfect Copy","branch":"Echo Chamber","x":634,"y":-1530,"links":["w_echo_chamber_4","w_echo_chamber"],"fx":{"skill_pct":0.05,"crit":0.02},"tags":["Melee","Crit"],"flavor":"Even the scar is in the right place.","ring":"w_echo_chamber"},
{"id":"w_echo_chamber_6","sort":154,"kind":"minor","name":"Crit","branch":"Echo Chamber","x":588,"y":-1575,"links":["w_perfect_copy","w_false_face_2"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_echo_chamber"},
{"id":"w_echo_chamber_7","sort":155,"kind":"minor","name":"Melee","branch":"Echo Chamber","x":588,"y":-1640,"links":["w_echo_chamber_6"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_echo_chamber"},
{"id":"w_echo_chamber_8","sort":156,"kind":"minor","name":"Crit","branch":"Echo Chamber","x":634,"y":-1685,"links":["w_echo_chamber_7"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_echo_chamber"},
{"id":"w_quick_study","sort":157,"kind":"notable","name":"Quick Study","branch":"Quick Study","x":725,"y":-1319,"fx":{"skill_pct":0.06,"xp_pct":0.04},"tags":["Crit","Spell"],"ring_fx":{"skill_pct":0.03,"xp_pct":0.02},"flavor":"Seen once, learned for good.","ring_n":6},
{"id":"w_quick_study_1","sort":158,"kind":"minor","name":"Crit","branch":"Quick Study","x":760,"y":-1382,"links":["w_quick_study_6","w_quick_study"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_quick_study"},
{"id":"w_quick_study_2","sort":159,"kind":"minor","name":"Spell","branch":"Quick Study","x":797,"y":-1320,"links":["w_quick_study_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_quick_study"},
{"id":"w_quick_study_3","sort":160,"kind":"minor","name":"Crit","branch":"Quick Study","x":762,"y":-1257,"links":["w_quick_study_2"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_quick_study"},
{"id":"w_quick_study_4","sort":161,"kind":"minor","name":"Spell","branch":"Quick Study","x":690,"y":-1256,"links":["w_quick_study_3","w_quick_study"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_quick_study"},
{"id":"w_quick_study_5","sort":162,"kind":"minor","name":"Crit","branch":"Quick Study","x":653,"y":-1317,"links":["w_quick_study_4","w_p10"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_quick_study"},
{"id":"w_quick_study_6","sort":163,"kind":"minor","name":"Spell","branch":"Quick Study","x":688,"y":-1380,"links":["w_quick_study_5"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_quick_study"},
{"id":"w_p8","sort":164,"kind":"travel","name":"Intellect","branch":"Travel","x":459,"y":-1099,"links":["w_start_mimic"],"fx":{"a_int":4}},
{"id":"w_p9","sort":165,"kind":"travel","name":"Intellect","branch":"Travel","x":484,"y":-1297,"links":["w_start_mimic"],"fx":{"a_int":4}},
{"id":"w_p10","sort":166,"kind":"travel","name":"Intellect","branch":"Travel","x":575,"y":-1260,"links":["w_start_mimic"],"fx":{"a_int":4}},
{"id":"w_p11","sort":167,"kind":"travel","name":"Intellect","branch":"Travel","x":303,"y":-801,"links":["w_stolen_hide_4"],"fx":{"a_int":4}},
{"id":"w_start_druid","sort":168,"kind":"start","name":"druid","branch":"Start","x":919,"y":-919,"start_class":"druid"},
{"id":"w_green_mend","sort":169,"kind":"notable","name":"Green Mend","branch":"Green Mend","x":714,"y":-714,"fx":{"regen":0.003,"heal_power":0.12},"tags":["Recovery","Party"],"ring_fx":{"hurt:taken":-0.1},"flavor":"Moss closes every wound in time.","ring_n":5},
{"id":"w_green_mend_1","sort":170,"kind":"minor","name":"Recovery","branch":"Green Mend","x":765,"y":-765,"links":["w_green_mend_5","w_green_mend","w_p12"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_green_mend"},
{"id":"w_green_mend_2","sort":171,"kind":"minor","name":"Party","branch":"Green Mend","x":778,"y":-681,"links":["w_green_mend_1"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_green_mend"},
{"id":"w_green_mend_3","sort":172,"kind":"minor","name":"Recovery","branch":"Green Mend","x":703,"y":-643,"links":["w_green_mend_2","w_green_mend"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_green_mend"},
{"id":"w_green_mend_4","sort":173,"kind":"minor","name":"Party","branch":"Green Mend","x":643,"y":-703,"links":["w_green_mend_3"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_green_mend"},
{"id":"w_green_mend_5","sort":174,"kind":"minor","name":"Recovery","branch":"Green Mend","x":681,"y":-778,"links":["w_green_mend_4"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_green_mend"},
{"id":"w_bark_skin","sort":175,"kind":"notable","name":"Bark Skin","branch":"Bark Skin","x":941,"y":-1175,"fx":{"hp_pct":0.05,"def_pct":0.1},"tags":["Armor","Life"],"ring_fx":{"hp_pct":0.025,"def_pct":0.05},"flavor":"Old oak does not flinch.","ring_n":6},
{"id":"w_bark_skin_1","sort":176,"kind":"minor","name":"Armor","branch":"Bark Skin","x":986,"y":-1231,"links":["w_bark_skin_6","w_bark_skin"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_bark_skin"},
{"id":"w_bark_skin_2","sort":177,"kind":"minor","name":"Life","branch":"Bark Skin","x":1012,"y":-1164,"links":["w_bark_skin_1"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_bark_skin"},
{"id":"w_bark_skin_3","sort":178,"kind":"minor","name":"Armor","branch":"Bark Skin","x":967,"y":-1107,"links":["w_bark_skin_2","w_p13"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_bark_skin"},
{"id":"w_bark_skin_4","sort":179,"kind":"minor","name":"Life","branch":"Bark Skin","x":896,"y":-1118,"links":["w_bark_skin_3","w_bark_skin"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_bark_skin"},
{"id":"w_bark_skin_5","sort":180,"kind":"minor","name":"Armor","branch":"Bark Skin","x":870,"y":-1185,"links":["w_bark_skin_4"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_bark_skin"},
{"id":"w_bark_skin_6","sort":181,"kind":"minor","name":"Life","branch":"Bark Skin","x":915,"y":-1242,"links":["w_bark_skin_5"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_bark_skin"},
{"id":"w_wild_shapes","sort":182,"kind":"notable","name":"Wild Shapes","branch":"Wild Shapes","x":1230,"y":-1230,"fx":{"hp_pct":0.06,"melee_pct":0.08},"tags":["Melee","Life"],"ring_fx":{"hp_pct":0.03,"melee_pct":0.04},"flavor":"Claw, hoof and antler.","ring_n":8},
{"id":"w_wild_shapes_1","sort":183,"kind":"minor","name":"Melee","branch":"Wild Shapes","x":1290,"y":-1290,"links":["w_wild_shapes_8","w_wild_shapes"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_wild_shapes"},
{"id":"w_wild_shapes_2","sort":184,"kind":"minor","name":"Life","branch":"Wild Shapes","x":1314,"y":-1230,"links":["w_wild_shapes_1"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_wild_shapes"},
{"id":"w_wild_shapes_3","sort":185,"kind":"minor","name":"Melee","branch":"Wild Shapes","x":1290,"y":-1171,"links":["w_wild_shapes_2"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_wild_shapes"},
{"id":"w_wild_shapes_4","sort":186,"kind":"minor","name":"Life","branch":"Wild Shapes","x":1230,"y":-1146,"links":["w_wild_shapes_3","w_storm_root_6"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_wild_shapes"},
{"id":"w_pack_instinct","sort":187,"kind":"notable","name":"Pack Instinct","branch":"Wild Shapes","x":1171,"y":-1171,"links":["w_wild_shapes_4","w_wild_shapes"],"fx":{"melee_pct":0.05,"double_strike":0.06},"tags":["Melee","Life"],"flavor":"The wolf never bites only once.","ring":"w_wild_shapes"},
{"id":"w_wild_shapes_6","sort":188,"kind":"minor","name":"Life","branch":"Wild Shapes","x":1146,"y":-1230,"links":["w_pack_instinct","w_bark_skin_2"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_wild_shapes"},
{"id":"w_wild_shapes_7","sort":189,"kind":"minor","name":"Melee","branch":"Wild Shapes","x":1171,"y":-1290,"links":["w_wild_shapes_6"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_wild_shapes"},
{"id":"w_wild_shapes_8","sort":190,"kind":"minor","name":"Life","branch":"Wild Shapes","x":1230,"y":-1314,"links":["w_wild_shapes_7"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_wild_shapes"},
{"id":"w_storm_root","sort":191,"kind":"notable","name":"Storm Root","branch":"Storm Root","x":1175,"y":-941,"fx":{"spell_pct":0.04,"dmg_lightning":0.1},"tags":["Spell","Lightning"],"ring_fx":{"spell_pct":0.02,"dmg_lightning":0.05},"flavor":"Lightning remembers the tallest tree.","ring_n":6},
{"id":"w_storm_root_1","sort":192,"kind":"minor","name":"Spell","branch":"Storm Root","x":1231,"y":-986,"links":["w_storm_root_6","w_storm_root"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_storm_root"},
{"id":"w_storm_root_2","sort":193,"kind":"minor","name":"Lightning","branch":"Storm Root","x":1242,"y":-915,"links":["w_storm_root_1"],"fx":{"dmg_lightning":0.05},"tags":["Lightning"],"ring":"w_storm_root"},
{"id":"w_storm_root_3","sort":194,"kind":"minor","name":"Spell","branch":"Storm Root","x":1185,"y":-870,"links":["w_storm_root_2"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_storm_root"},
{"id":"w_storm_root_4","sort":195,"kind":"minor","name":"Lightning","branch":"Storm Root","x":1118,"y":-896,"links":["w_storm_root_3","w_storm_root"],"fx":{"dmg_lightning":0.05},"tags":["Lightning"],"ring":"w_storm_root"},
{"id":"w_storm_root_5","sort":196,"kind":"minor","name":"Spell","branch":"Storm Root","x":1107,"y":-967,"links":["w_storm_root_4","w_p14"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_storm_root"},
{"id":"w_storm_root_6","sort":197,"kind":"minor","name":"Lightning","branch":"Storm Root","x":1164,"y":-1012,"links":["w_storm_root_5"],"fx":{"dmg_lightning":0.05},"tags":["Lightning"],"ring":"w_storm_root"},
{"id":"w_p12","sort":198,"kind":"travel","name":"Vitality","branch":"Travel","x":850,"y":-835,"links":["w_start_druid"],"fx":{"a_vit":4}},
{"id":"w_p13","sort":199,"kind":"travel","name":"Vitality","branch":"Travel","x":950,"y":-1012,"links":["w_start_druid"],"fx":{"a_vit":4}},
{"id":"w_p14","sort":200,"kind":"travel","name":"Vitality","branch":"Travel","x":1010,"y":-955,"links":["w_start_druid"],"fx":{"a_vit":4}},
{"id":"w_p15","sort":201,"kind":"travel","name":"Vitality","branch":"Travel","x":613,"y":-580,"links":["w_green_mend_3"],"fx":{"a_vit":4}},
{"id":"w_p16","sort":202,"kind":"travel","name":"Intellect","branch":"Travel","x":527,"y":-513,"links":["w_p15"],"fx":{"a_int":4}},
{"id":"w_p17","sort":203,"kind":"travel","name":"Vitality","branch":"Travel","x":444,"y":-442,"links":["w_p16"],"fx":{"a_vit":4}},
{"id":"w_p18","sort":204,"kind":"travel","name":"Intellect","branch":"Travel","x":365,"y":-367,"links":["w_p17"],"fx":{"a_int":4}},
{"id":"w_start_twinsoul","sort":205,"kind":"start","name":"Twinsoul","branch":"Start","x":1201,"y":-497,"start_class":"twinsoul"},
{"id":"w_two_hearts","sort":206,"kind":"notable","name":"Two Hearts","branch":"Two Hearts","x":933,"y":-387,"fx":{"hp_pct":0.1,"heal_power":0.05},"tags":["Life","Recovery"],"ring_fx":{"night:dmg":0.05,"day:taken":-0.05},"flavor":"When one of them stops, the other counts the beats.","ring_n":5},
{"id":"w_two_hearts_1","sort":207,"kind":"minor","name":"Life","branch":"Two Hearts","x":1000,"y":-414,"links":["w_two_hearts_5","w_two_hearts","w_p19"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_two_hearts"},
{"id":"w_two_hearts_2","sort":208,"kind":"minor","name":"Recovery","branch":"Two Hearts","x":980,"y":-332,"links":["w_two_hearts_1"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_two_hearts"},
{"id":"w_two_hearts_3","sort":209,"kind":"minor","name":"Life","branch":"Two Hearts","x":895,"y":-325,"links":["w_two_hearts_2","w_two_hearts"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_two_hearts"},
{"id":"w_two_hearts_4","sort":210,"kind":"minor","name":"Recovery","branch":"Two Hearts","x":863,"y":-403,"links":["w_two_hearts_3"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_two_hearts"},
{"id":"w_two_hearts_5","sort":211,"kind":"minor","name":"Life","branch":"Two Hearts","x":927,"y":-458,"links":["w_two_hearts_4"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_two_hearts"},
{"id":"w_noon_blade","sort":212,"kind":"notable","name":"Noon Blade","branch":"Noon Blade","x":1319,"y":-725,"fx":{"melee_pct":0.06,"dmg_fire":0.08},"tags":["Melee","Fire"],"ring_fx":{"melee_pct":0.03,"dmg_fire":0.04},"flavor":"Forged under a sun with no shadows.","ring_n":6},
{"id":"w_noon_blade_1","sort":213,"kind":"minor","name":"Melee","branch":"Noon Blade","x":1382,"y":-760,"links":["w_noon_blade_6","w_noon_blade"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_noon_blade"},
{"id":"w_noon_blade_2","sort":214,"kind":"minor","name":"Fire","branch":"Noon Blade","x":1380,"y":-688,"links":["w_noon_blade_1"],"fx":{"dmg_fire":0.05},"tags":["Fire"],"ring":"w_noon_blade"},
{"id":"w_noon_blade_3","sort":215,"kind":"minor","name":"Melee","branch":"Noon Blade","x":1317,"y":-653,"links":["w_noon_blade_2","w_p20"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_noon_blade"},
{"id":"w_noon_blade_4","sort":216,"kind":"minor","name":"Fire","branch":"Noon Blade","x":1256,"y":-690,"links":["w_noon_blade_3","w_noon_blade"],"fx":{"dmg_fire":0.05},"tags":["Fire"],"ring":"w_noon_blade"},
{"id":"w_noon_blade_5","sort":217,"kind":"minor","name":"Melee","branch":"Noon Blade","x":1257,"y":-762,"links":["w_noon_blade_4"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_noon_blade"},
{"id":"w_noon_blade_6","sort":218,"kind":"minor","name":"Fire","branch":"Noon Blade","x":1320,"y":-797,"links":["w_noon_blade_5"],"fx":{"dmg_fire":0.05},"tags":["Fire"],"ring":"w_noon_blade"},
{"id":"w_dusk_and_dawn","sort":219,"kind":"notable","name":"Dusk and Dawn","branch":"Dusk and Dawn","x":1608,"y":-666,"fx":{"dmg_arcane":0.08,"melee_pct":0.05},"tags":["Arcane","Melee"],"ring_fx":{"dmg_arcane":0.04,"melee_pct":0.025},"flavor":"Twice a day the two of them agree.","ring_n":8},
{"id":"w_dusk_and_dawn_1","sort":220,"kind":"minor","name":"Arcane","branch":"Dusk and Dawn","x":1685,"y":-698,"links":["w_dusk_and_dawn_8","w_dusk_and_dawn"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_dusk_and_dawn"},
{"id":"w_dusk_and_dawn_2","sort":221,"kind":"minor","name":"Melee","branch":"Dusk and Dawn","x":1685,"y":-634,"links":["w_dusk_and_dawn_1"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_dusk_and_dawn"},
{"id":"w_dusk_and_dawn_3","sort":222,"kind":"minor","name":"Arcane","branch":"Dusk and Dawn","x":1640,"y":-588,"links":["w_dusk_and_dawn_2"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_dusk_and_dawn"},
{"id":"w_dusk_and_dawn_4","sort":223,"kind":"minor","name":"Melee","branch":"Dusk and Dawn","x":1575,"y":-588,"links":["w_dusk_and_dawn_3","w_long_shadow_6"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_dusk_and_dawn"},
{"id":"w_between_lights","sort":224,"kind":"notable","name":"Between Lights","branch":"Dusk and Dawn","x":1530,"y":-634,"links":["w_dusk_and_dawn_4","w_dusk_and_dawn"],"fx":{"crit":0.02,"res_all":0.04},"tags":["Arcane","Melee"],"flavor":"Neither day nor night has a claim on you.","ring":"w_dusk_and_dawn"},
{"id":"w_dusk_and_dawn_6","sort":225,"kind":"minor","name":"Melee","branch":"Dusk and Dawn","x":1530,"y":-698,"links":["w_between_lights","w_noon_blade_2"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_dusk_and_dawn"},
{"id":"w_dusk_and_dawn_7","sort":226,"kind":"minor","name":"Arcane","branch":"Dusk and Dawn","x":1575,"y":-743,"links":["w_dusk_and_dawn_6"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_dusk_and_dawn"},
{"id":"w_dusk_and_dawn_8","sort":227,"kind":"minor","name":"Melee","branch":"Dusk and Dawn","x":1640,"y":-743,"links":["w_dusk_and_dawn_7"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_dusk_and_dawn"},
{"id":"w_long_shadow","sort":228,"kind":"notable","name":"Long Shadow","branch":"Long Shadow","x":1445,"y":-420,"fx":{"dmg_shadow":0.08,"crit":0.02},"tags":["Shadow","Crit"],"ring_fx":{"dmg_shadow":0.04,"crit":0.01},"flavor":"It arrives a step before you do.","ring_n":6},
{"id":"w_long_shadow_1","sort":229,"kind":"minor","name":"Shadow","branch":"Long Shadow","x":1514,"y":-440,"links":["w_long_shadow_6","w_long_shadow"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_long_shadow"},
{"id":"w_long_shadow_2","sort":230,"kind":"minor","name":"Crit","branch":"Long Shadow","x":1497,"y":-370,"links":["w_long_shadow_1"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_long_shadow"},
{"id":"w_long_shadow_3","sort":231,"kind":"minor","name":"Shadow","branch":"Long Shadow","x":1428,"y":-350,"links":["w_long_shadow_2"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_long_shadow"},
{"id":"w_long_shadow_4","sort":232,"kind":"minor","name":"Crit","branch":"Long Shadow","x":1376,"y":-400,"links":["w_long_shadow_3","w_long_shadow"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_long_shadow"},
{"id":"w_long_shadow_5","sort":233,"kind":"minor","name":"Shadow","branch":"Long Shadow","x":1393,"y":-470,"links":["w_long_shadow_4","w_p21"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_long_shadow"},
{"id":"w_long_shadow_6","sort":234,"kind":"minor","name":"Crit","branch":"Long Shadow","x":1462,"y":-490,"links":["w_long_shadow_5"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_long_shadow"},
{"id":"w_p19","sort":235,"kind":"travel","name":"Spirit","branch":"Travel","x":1096,"y":-467,"links":["w_start_twinsoul"],"fx":{"a_spi":4}},
{"id":"w_p20","sort":236,"kind":"travel","name":"Spirit","branch":"Travel","x":1256,"y":-578,"links":["w_start_twinsoul"],"fx":{"a_spi":4}},
{"id":"w_p21","sort":237,"kind":"travel","name":"Spirit","branch":"Travel","x":1299,"y":-497,"links":["w_start_twinsoul"],"fx":{"a_spi":4}},
{"id":"w_p22","sort":238,"kind":"travel","name":"Spirit","branch":"Travel","x":799,"y":-314,"links":["w_two_hearts_3"],"fx":{"a_spi":4}},
{"id":"w_start_necromancer","sort":239,"kind":"start","name":"necromancer","branch":"Start","x":1300,"y":0,"start_class":"necromancer"},
{"id":"w_reapers_edge","sort":240,"kind":"notable","name":"Reaper's Edge","branch":"Reaper's Edge","x":1010,"y":0,"fx":{"melee_pct":0.08,"dmg_shadow":0.06},"tags":["Melee","Shadow"],"ring_fx":{"kill:heal":0.06},"flavor":"A scythe is a farmer's tool. So is this.","ring_n":5},
{"id":"w_reapers_edge_1","sort":241,"kind":"minor","name":"Melee","branch":"Reaper's Edge","x":1082,"y":0,"links":["w_reapers_edge_5","w_reapers_edge","w_p23"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_reapers_edge"},
{"id":"w_reapers_edge_2","sort":242,"kind":"minor","name":"Shadow","branch":"Reaper's Edge","x":1032,"y":68,"links":["w_reapers_edge_1"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_reapers_edge"},
{"id":"w_reapers_edge_3","sort":243,"kind":"minor","name":"Melee","branch":"Reaper's Edge","x":952,"y":42,"links":["w_reapers_edge_2","w_reapers_edge"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_reapers_edge"},
{"id":"w_reapers_edge_4","sort":244,"kind":"minor","name":"Shadow","branch":"Reaper's Edge","x":952,"y":-42,"links":["w_reapers_edge_3"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_reapers_edge"},
{"id":"w_reapers_edge_5","sort":245,"kind":"minor","name":"Melee","branch":"Reaper's Edge","x":1032,"y":-68,"links":["w_reapers_edge_4"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_reapers_edge"},
{"id":"w_blood_rite","sort":246,"kind":"notable","name":"Blood Rite","branch":"Blood Rite","x":1496,"y":-165,"fx":{"hp_pct":0.04,"spell_pct":0.08},"tags":["Life","Spell"],"ring_fx":{"hp_pct":0.02,"spell_pct":0.04},"flavor":"Every spell is paid for, one way or another.","ring_n":6},
{"id":"w_blood_rite_1","sort":247,"kind":"minor","name":"Life","branch":"Blood Rite","x":1567,"y":-173,"links":["w_blood_rite_6","w_blood_rite"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_blood_rite"},
{"id":"w_blood_rite_2","sort":248,"kind":"minor","name":"Spell","branch":"Blood Rite","x":1539,"y":-107,"links":["w_blood_rite_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_blood_rite"},
{"id":"w_blood_rite_3","sort":249,"kind":"minor","name":"Life","branch":"Blood Rite","x":1467,"y":-99,"links":["w_blood_rite_2","w_p24"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_blood_rite"},
{"id":"w_blood_rite_4","sort":250,"kind":"minor","name":"Spell","branch":"Blood Rite","x":1424,"y":-157,"links":["w_blood_rite_3","w_blood_rite"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_blood_rite"},
{"id":"w_blood_rite_5","sort":251,"kind":"minor","name":"Life","branch":"Blood Rite","x":1453,"y":-223,"links":["w_blood_rite_4"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_blood_rite"},
{"id":"w_blood_rite_6","sort":252,"kind":"minor","name":"Spell","branch":"Blood Rite","x":1525,"y":-231,"links":["w_blood_rite_5"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_blood_rite"},
{"id":"w_grave_legion","sort":253,"kind":"notable","name":"Grave Legion","branch":"Grave Legion","x":1740,"y":0,"fx":{"summon_hp":0.1,"summon_dmg":0.1},"tags":["Summon","Shadow"],"ring_fx":{"summon_hp":0.05,"summon_dmg":0.05},"flavor":"The hollow is crowded, and they all answer.","ring_n":8},
{"id":"w_grave_legion_1","sort":254,"kind":"minor","name":"Summon","branch":"Grave Legion","x":1824,"y":0,"links":["w_grave_legion_8","w_grave_legion"],"fx":{"summon_dmg":0.06},"tags":["Summon"],"ring":"w_grave_legion"},
{"id":"w_grave_legion_2","sort":255,"kind":"minor","name":"Shadow","branch":"Grave Legion","x":1799,"y":59,"links":["w_grave_legion_1"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_grave_legion"},
{"id":"w_grave_legion_3","sort":256,"kind":"minor","name":"Summon","branch":"Grave Legion","x":1740,"y":84,"links":["w_grave_legion_2"],"fx":{"summon_dmg":0.06},"tags":["Summon"],"ring":"w_grave_legion"},
{"id":"w_grave_legion_4","sort":257,"kind":"minor","name":"Shadow","branch":"Grave Legion","x":1681,"y":59,"links":["w_grave_legion_3","w_rot_and_ruin_6"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_grave_legion"},
{"id":"w_bone_tithe","sort":258,"kind":"notable","name":"Bone Tithe","branch":"Grave Legion","x":1656,"y":0,"links":["w_grave_legion_4","w_grave_legion"],"fx":{"lifesteal":0.02,"summon_leech":0.05},"tags":["Summon","Shadow"],"flavor":"What the dead take, they bring back to you.","ring":"w_grave_legion"},
{"id":"w_grave_legion_6","sort":259,"kind":"minor","name":"Shadow","branch":"Grave Legion","x":1681,"y":-59,"links":["w_bone_tithe","w_blood_rite_2"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_grave_legion"},
{"id":"w_grave_legion_7","sort":260,"kind":"minor","name":"Summon","branch":"Grave Legion","x":1740,"y":-84,"links":["w_grave_legion_6"],"fx":{"summon_dmg":0.06},"tags":["Summon"],"ring":"w_grave_legion"},
{"id":"w_grave_legion_8","sort":261,"kind":"minor","name":"Shadow","branch":"Grave Legion","x":1799,"y":-59,"links":["w_grave_legion_7"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_grave_legion"},
{"id":"w_rot_and_ruin","sort":262,"kind":"notable","name":"Rot and Ruin","branch":"Rot and Ruin","x":1496,"y":165,"fx":{"spell_pct":0.04,"dmg_poison":0.1},"tags":["Poison","Spell"],"ring_fx":{"spell_pct":0.02,"dmg_poison":0.05},"flavor":"Slow, patient and certain.","ring_n":6},
{"id":"w_rot_and_ruin_1","sort":263,"kind":"minor","name":"Poison","branch":"Rot and Ruin","x":1567,"y":173,"links":["w_rot_and_ruin_6","w_rot_and_ruin"],"fx":{"dmg_poison":0.05},"tags":["Poison"],"ring":"w_rot_and_ruin"},
{"id":"w_rot_and_ruin_2","sort":264,"kind":"minor","name":"Spell","branch":"Rot and Ruin","x":1525,"y":231,"links":["w_rot_and_ruin_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_rot_and_ruin"},
{"id":"w_rot_and_ruin_3","sort":265,"kind":"minor","name":"Poison","branch":"Rot and Ruin","x":1453,"y":223,"links":["w_rot_and_ruin_2"],"fx":{"dmg_poison":0.05},"tags":["Poison"],"ring":"w_rot_and_ruin"},
{"id":"w_rot_and_ruin_4","sort":266,"kind":"minor","name":"Spell","branch":"Rot and Ruin","x":1424,"y":157,"links":["w_rot_and_ruin_3","w_rot_and_ruin"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_rot_and_ruin"},
{"id":"w_rot_and_ruin_5","sort":267,"kind":"minor","name":"Poison","branch":"Rot and Ruin","x":1467,"y":99,"links":["w_rot_and_ruin_4","w_p25"],"fx":{"dmg_poison":0.05},"tags":["Poison"],"ring":"w_rot_and_ruin"},
{"id":"w_rot_and_ruin_6","sort":268,"kind":"minor","name":"Spell","branch":"Rot and Ruin","x":1539,"y":107,"links":["w_rot_and_ruin_5"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_rot_and_ruin"},
{"id":"w_p23","sort":269,"kind":"travel","name":"Resolve","branch":"Travel","x":1191,"y":-3,"links":["w_start_necromancer"],"fx":{"a_res":4}},
{"id":"w_p24","sort":270,"kind":"travel","name":"Resolve","branch":"Travel","x":1384,"y":-48,"links":["w_start_necromancer"],"fx":{"a_res":4}},
{"id":"w_p25","sort":271,"kind":"travel","name":"Resolve","branch":"Travel","x":1384,"y":49,"links":["w_start_necromancer"],"fx":{"a_res":4}},
{"id":"w_p26","sort":272,"kind":"travel","name":"Resolve","branch":"Travel","x":844,"y":23,"links":["w_reapers_edge_3"],"fx":{"a_res":4}},
{"id":"w_p27","sort":273,"kind":"travel","name":"Intellect","branch":"Travel","x":735,"y":10,"links":["w_p26"],"fx":{"a_int":4}},
{"id":"w_p28","sort":274,"kind":"travel","name":"Resolve","branch":"Travel","x":627,"y":1,"links":["w_p27"],"fx":{"a_res":4}},
{"id":"w_p29","sort":275,"kind":"travel","name":"Intellect","branch":"Travel","x":518,"y":-2,"links":["w_p28"],"fx":{"a_int":4}},
{"id":"w_start_artificer","sort":276,"kind":"start","name":"Artificer","branch":"Start","x":1201,"y":497,"start_class":"artificer"},
{"id":"w_spare_parts","sort":277,"kind":"notable","name":"Spare Parts","branch":"Spare Parts","x":933,"y":387,"fx":{"def_pct":0.1,"res_all":0.04},"tags":["Armor","Resist"],"ring_fx":{"broke:dmg":0.12},"flavor":"Half of the coat is pockets, half of the pockets are armour.","ring_n":5},
{"id":"w_spare_parts_1","sort":278,"kind":"minor","name":"Armor","branch":"Spare Parts","x":1000,"y":414,"links":["w_spare_parts_5","w_spare_parts","w_p30"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_spare_parts"},
{"id":"w_spare_parts_2","sort":279,"kind":"minor","name":"Resist","branch":"Spare Parts","x":927,"y":458,"links":["w_spare_parts_1"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_spare_parts"},
{"id":"w_spare_parts_3","sort":280,"kind":"minor","name":"Armor","branch":"Spare Parts","x":863,"y":403,"links":["w_spare_parts_2","w_spare_parts"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_spare_parts"},
{"id":"w_spare_parts_4","sort":281,"kind":"minor","name":"Resist","branch":"Spare Parts","x":895,"y":325,"links":["w_spare_parts_3"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_spare_parts"},
{"id":"w_spare_parts_5","sort":282,"kind":"minor","name":"Armor","branch":"Spare Parts","x":980,"y":332,"links":["w_spare_parts_4"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_spare_parts"},
{"id":"w_black_powder","sort":283,"kind":"notable","name":"Black Powder","branch":"Black Powder","x":1445,"y":420,"fx":{"dmg_fire":0.1,"ranged_pct":0.04},"tags":["Fire","Ranged"],"ring_fx":{"dmg_fire":0.05,"ranged_pct":0.02},"flavor":"Keep it dry. Keep it far from the forge. Keep it close.","ring_n":6},
{"id":"w_black_powder_1","sort":284,"kind":"minor","name":"Fire","branch":"Black Powder","x":1514,"y":440,"links":["w_black_powder_6","w_black_powder"],"fx":{"dmg_fire":0.05},"tags":["Fire"],"ring":"w_black_powder"},
{"id":"w_black_powder_2","sort":285,"kind":"minor","name":"Ranged","branch":"Black Powder","x":1462,"y":490,"links":["w_black_powder_1"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_black_powder"},
{"id":"w_black_powder_3","sort":286,"kind":"minor","name":"Fire","branch":"Black Powder","x":1393,"y":470,"links":["w_black_powder_2","w_p31"],"fx":{"dmg_fire":0.05},"tags":["Fire"],"ring":"w_black_powder"},
{"id":"w_black_powder_4","sort":287,"kind":"minor","name":"Ranged","branch":"Black Powder","x":1376,"y":400,"links":["w_black_powder_3","w_black_powder"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_black_powder"},
{"id":"w_black_powder_5","sort":288,"kind":"minor","name":"Fire","branch":"Black Powder","x":1428,"y":350,"links":["w_black_powder_4"],"fx":{"dmg_fire":0.05},"tags":["Fire"],"ring":"w_black_powder"},
{"id":"w_black_powder_6","sort":289,"kind":"minor","name":"Ranged","branch":"Black Powder","x":1497,"y":370,"links":["w_black_powder_5"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_black_powder"},
{"id":"w_brass_works","sort":290,"kind":"notable","name":"Brass Works","branch":"Brass Works","x":1608,"y":666,"fx":{"ranged_pct":0.08,"dmg_physical":0.06},"tags":["Ranged","Physical"],"ring_fx":{"ranged_pct":0.04,"dmg_physical":0.03},"flavor":"Every bolt weighed, every string tuned.","ring_n":8},
{"id":"w_brass_works_1","sort":291,"kind":"minor","name":"Ranged","branch":"Brass Works","x":1685,"y":698,"links":["w_brass_works_8","w_brass_works"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_brass_works"},
{"id":"w_brass_works_2","sort":292,"kind":"minor","name":"Physical","branch":"Brass Works","x":1640,"y":743,"links":["w_brass_works_1"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_brass_works"},
{"id":"w_brass_works_3","sort":293,"kind":"minor","name":"Ranged","branch":"Brass Works","x":1575,"y":743,"links":["w_brass_works_2"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_brass_works"},
{"id":"w_brass_works_4","sort":294,"kind":"minor","name":"Physical","branch":"Brass Works","x":1530,"y":698,"links":["w_brass_works_3","w_pressure_valve_6"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_brass_works"},
{"id":"w_full_steam","sort":295,"kind":"notable","name":"Full Steam","branch":"Brass Works","x":1530,"y":634,"links":["w_brass_works_4","w_brass_works"],"fx":{"skill_pct":0.05,"crit_dmg":0.15},"tags":["Ranged","Physical"],"flavor":"The needle is in the red. Good.","ring":"w_brass_works"},
{"id":"w_brass_works_6","sort":296,"kind":"minor","name":"Physical","branch":"Brass Works","x":1575,"y":588,"links":["w_full_steam","w_black_powder_2"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_brass_works"},
{"id":"w_brass_works_7","sort":297,"kind":"minor","name":"Ranged","branch":"Brass Works","x":1640,"y":588,"links":["w_brass_works_6"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_brass_works"},
{"id":"w_brass_works_8","sort":298,"kind":"minor","name":"Physical","branch":"Brass Works","x":1685,"y":634,"links":["w_brass_works_7"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_brass_works"},
{"id":"w_pressure_valve","sort":299,"kind":"notable","name":"Pressure Valve","branch":"Pressure Valve","x":1319,"y":725,"fx":{"crit":0.02,"mregen":0.01},"tags":["Crit","Mana"],"ring_fx":{"crit":0.01,"mregen":0.005},"flavor":"It has to go somewhere.","ring_n":6},
{"id":"w_pressure_valve_1","sort":300,"kind":"minor","name":"Crit","branch":"Pressure Valve","x":1382,"y":760,"links":["w_pressure_valve_6","w_pressure_valve"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_pressure_valve"},
{"id":"w_pressure_valve_2","sort":301,"kind":"minor","name":"Mana","branch":"Pressure Valve","x":1320,"y":797,"links":["w_pressure_valve_1"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_pressure_valve"},
{"id":"w_pressure_valve_3","sort":302,"kind":"minor","name":"Crit","branch":"Pressure Valve","x":1257,"y":762,"links":["w_pressure_valve_2"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_pressure_valve"},
{"id":"w_pressure_valve_4","sort":303,"kind":"minor","name":"Mana","branch":"Pressure Valve","x":1256,"y":690,"links":["w_pressure_valve_3","w_pressure_valve"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_pressure_valve"},
{"id":"w_pressure_valve_5","sort":304,"kind":"minor","name":"Crit","branch":"Pressure Valve","x":1317,"y":653,"links":["w_pressure_valve_4","w_p32"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_pressure_valve"},
{"id":"w_pressure_valve_6","sort":305,"kind":"minor","name":"Mana","branch":"Pressure Valve","x":1380,"y":688,"links":["w_pressure_valve_5"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_pressure_valve"},
{"id":"w_p30","sort":306,"kind":"travel","name":"Intellect","branch":"Travel","x":1105,"y":446,"links":["w_start_artificer"],"fx":{"a_int":4}},
{"id":"w_p31","sort":307,"kind":"travel","name":"Intellect","branch":"Travel","x":1295,"y":468,"links":["w_start_artificer"],"fx":{"a_int":4}},
{"id":"w_p32","sort":308,"kind":"travel","name":"Intellect","branch":"Travel","x":1267,"y":569,"links":["w_start_artificer"],"fx":{"a_int":4}},
{"id":"w_p33","sort":309,"kind":"travel","name":"Intellect","branch":"Travel","x":801,"y":303,"links":["w_spare_parts_4"],"fx":{"a_int":4}},
{"id":"w_start_arcanist","sort":310,"kind":"start","name":"arcanist","branch":"Start","x":919,"y":919,"start_class":"arcanist"},
{"id":"w_deep_well","sort":311,"kind":"notable","name":"Deep Well","branch":"Deep Well","x":714,"y":714,"fx":{"mregen":0.01,"mana_pct":0.15},"tags":["Mana","Spell"],"ring_fx":{"early:dmg":0.15},"flavor":"Draw from deeper than the others dare.","ring_n":5},
{"id":"w_deep_well_1","sort":312,"kind":"minor","name":"Mana","branch":"Deep Well","x":765,"y":765,"links":["w_deep_well_5","w_deep_well","w_p34"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_deep_well"},
{"id":"w_deep_well_2","sort":313,"kind":"minor","name":"Spell","branch":"Deep Well","x":681,"y":778,"links":["w_deep_well_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_deep_well"},
{"id":"w_deep_well_3","sort":314,"kind":"minor","name":"Mana","branch":"Deep Well","x":643,"y":703,"links":["w_deep_well_2","w_deep_well"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_deep_well"},
{"id":"w_deep_well_4","sort":315,"kind":"minor","name":"Spell","branch":"Deep Well","x":703,"y":643,"links":["w_deep_well_3"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_deep_well"},
{"id":"w_deep_well_5","sort":316,"kind":"minor","name":"Mana","branch":"Deep Well","x":778,"y":681,"links":["w_deep_well_4"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_deep_well"},
{"id":"w_frost_script","sort":317,"kind":"notable","name":"Frost Script","branch":"Frost Script","x":1175,"y":941,"fx":{"dmg_frost":0.1,"spell_pct":0.04},"tags":["Frost","Spell"],"ring_fx":{"dmg_frost":0.05,"spell_pct":0.02},"flavor":"Runes written in rime.","ring_n":6},
{"id":"w_frost_script_1","sort":318,"kind":"minor","name":"Frost","branch":"Frost Script","x":1231,"y":986,"links":["w_frost_script_6","w_frost_script"],"fx":{"dmg_frost":0.05},"tags":["Frost"],"ring":"w_frost_script"},
{"id":"w_frost_script_2","sort":319,"kind":"minor","name":"Spell","branch":"Frost Script","x":1164,"y":1012,"links":["w_frost_script_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_frost_script"},
{"id":"w_frost_script_3","sort":320,"kind":"minor","name":"Frost","branch":"Frost Script","x":1107,"y":967,"links":["w_frost_script_2","w_p35"],"fx":{"dmg_frost":0.05},"tags":["Frost"],"ring":"w_frost_script"},
{"id":"w_frost_script_4","sort":321,"kind":"minor","name":"Spell","branch":"Frost Script","x":1118,"y":896,"links":["w_frost_script_3","w_frost_script"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_frost_script"},
{"id":"w_frost_script_5","sort":322,"kind":"minor","name":"Frost","branch":"Frost Script","x":1185,"y":870,"links":["w_frost_script_4"],"fx":{"dmg_frost":0.05},"tags":["Frost"],"ring":"w_frost_script"},
{"id":"w_frost_script_6","sort":323,"kind":"minor","name":"Spell","branch":"Frost Script","x":1242,"y":915,"links":["w_frost_script_5"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_frost_script"},
{"id":"w_ember_lore","sort":324,"kind":"notable","name":"Ember Lore","branch":"Ember Lore","x":1230,"y":1230,"fx":{"dmg_fire":0.12,"spell_pct":0.04},"tags":["Fire","Spell"],"ring_fx":{"dmg_fire":0.06,"spell_pct":0.02},"flavor":"The first thing the hedge-mages learned.","ring_n":8},
{"id":"w_ember_lore_1","sort":325,"kind":"minor","name":"Fire","branch":"Ember Lore","x":1290,"y":1290,"links":["w_ember_lore_8","w_ember_lore"],"fx":{"dmg_fire":0.05},"tags":["Fire"],"ring":"w_ember_lore"},
{"id":"w_ember_lore_2","sort":326,"kind":"minor","name":"Spell","branch":"Ember Lore","x":1230,"y":1314,"links":["w_ember_lore_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_ember_lore"},
{"id":"w_ember_lore_3","sort":327,"kind":"minor","name":"Fire","branch":"Ember Lore","x":1171,"y":1290,"links":["w_ember_lore_2"],"fx":{"dmg_fire":0.05},"tags":["Fire"],"ring":"w_ember_lore"},
{"id":"w_ember_lore_4","sort":328,"kind":"minor","name":"Spell","branch":"Ember Lore","x":1146,"y":1230,"links":["w_ember_lore_3","w_arc_lightning_6"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_ember_lore"},
{"id":"w_kindling","sort":329,"kind":"notable","name":"Kindling","branch":"Ember Lore","x":1171,"y":1171,"links":["w_ember_lore_4","w_ember_lore"],"fx":{"crit":0.03,"crit_dmg":0.15},"tags":["Fire","Spell"],"flavor":"One spark, well placed.","ring":"w_ember_lore"},
{"id":"w_ember_lore_6","sort":330,"kind":"minor","name":"Spell","branch":"Ember Lore","x":1230,"y":1146,"links":["w_kindling","w_frost_script_2"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_ember_lore"},
{"id":"w_ember_lore_7","sort":331,"kind":"minor","name":"Fire","branch":"Ember Lore","x":1290,"y":1171,"links":["w_ember_lore_6"],"fx":{"dmg_fire":0.05},"tags":["Fire"],"ring":"w_ember_lore"},
{"id":"w_ember_lore_8","sort":332,"kind":"minor","name":"Spell","branch":"Ember Lore","x":1314,"y":1230,"links":["w_ember_lore_7"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_ember_lore"},
{"id":"w_arc_lightning","sort":333,"kind":"notable","name":"Arc Lightning","branch":"Arc Lightning","x":941,"y":1175,"fx":{"crit":0.02,"dmg_lightning":0.08},"tags":["Lightning","Crit"],"ring_fx":{"crit":0.01,"dmg_lightning":0.04},"flavor":"It never strikes where you expect.","ring_n":6},
{"id":"w_arc_lightning_1","sort":334,"kind":"minor","name":"Lightning","branch":"Arc Lightning","x":986,"y":1231,"links":["w_arc_lightning_6","w_arc_lightning"],"fx":{"dmg_lightning":0.05},"tags":["Lightning"],"ring":"w_arc_lightning"},
{"id":"w_arc_lightning_2","sort":335,"kind":"minor","name":"Crit","branch":"Arc Lightning","x":915,"y":1242,"links":["w_arc_lightning_1"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_arc_lightning"},
{"id":"w_arc_lightning_3","sort":336,"kind":"minor","name":"Lightning","branch":"Arc Lightning","x":870,"y":1185,"links":["w_arc_lightning_2"],"fx":{"dmg_lightning":0.05},"tags":["Lightning"],"ring":"w_arc_lightning"},
{"id":"w_arc_lightning_4","sort":337,"kind":"minor","name":"Crit","branch":"Arc Lightning","x":896,"y":1118,"links":["w_arc_lightning_3","w_arc_lightning"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_arc_lightning"},
{"id":"w_arc_lightning_5","sort":338,"kind":"minor","name":"Lightning","branch":"Arc Lightning","x":967,"y":1107,"links":["w_arc_lightning_4","w_p36"],"fx":{"dmg_lightning":0.05},"tags":["Lightning"],"ring":"w_arc_lightning"},
{"id":"w_arc_lightning_6","sort":339,"kind":"minor","name":"Crit","branch":"Arc Lightning","x":1012,"y":1164,"links":["w_arc_lightning_5"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_arc_lightning"},
{"id":"w_p34","sort":340,"kind":"travel","name":"Spirit","branch":"Travel","x":829,"y":855,"links":["w_start_arcanist"],"fx":{"a_spi":4}},
{"id":"w_p35","sort":341,"kind":"travel","name":"Spirit","branch":"Travel","x":1014,"y":939,"links":["w_start_arcanist"],"fx":{"a_spi":4}},
{"id":"w_p36","sort":342,"kind":"travel","name":"Spirit","branch":"Travel","x":931,"y":1017,"links":["w_start_arcanist"],"fx":{"a_spi":4}},
{"id":"w_p37","sort":343,"kind":"travel","name":"Spirit","branch":"Travel","x":627,"y":564,"links":["w_deep_well_4"],"fx":{"a_spi":4}},
{"id":"w_p38","sort":344,"kind":"travel","name":"Intellect","branch":"Travel","x":547,"y":489,"links":["w_p37"],"fx":{"a_int":4}},
{"id":"w_p39","sort":345,"kind":"travel","name":"Spirit","branch":"Travel","x":464,"y":418,"links":["w_p38"],"fx":{"a_spi":4}},
{"id":"w_p40","sort":346,"kind":"travel","name":"Intellect","branch":"Travel","x":378,"y":351,"links":["w_p39"],"fx":{"a_int":4}},
{"id":"w_start_augur","sort":347,"kind":"start","name":"Augur","branch":"Start","x":497,"y":1201,"start_class":"augur"},
{"id":"w_third_eye","sort":348,"kind":"notable","name":"Third Eye","branch":"Third Eye","x":387,"y":933,"fx":{"dmg_arcane":0.1,"spell_pct":0.04},"tags":["Arcane","Spell"],"ring_fx":{"state:dmg":0.06},"flavor":"The other two only show you what is there.","ring_n":5},
{"id":"w_third_eye_1","sort":349,"kind":"minor","name":"Arcane","branch":"Third Eye","x":414,"y":1000,"links":["w_third_eye_5","w_third_eye","w_p41"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_third_eye"},
{"id":"w_third_eye_2","sort":350,"kind":"minor","name":"Spell","branch":"Third Eye","x":332,"y":980,"links":["w_third_eye_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_third_eye"},
{"id":"w_third_eye_3","sort":351,"kind":"minor","name":"Arcane","branch":"Third Eye","x":325,"y":895,"links":["w_third_eye_2","w_third_eye"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_third_eye"},
{"id":"w_third_eye_4","sort":352,"kind":"minor","name":"Spell","branch":"Third Eye","x":403,"y":863,"links":["w_third_eye_3"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_third_eye"},
{"id":"w_third_eye_5","sort":353,"kind":"minor","name":"Arcane","branch":"Third Eye","x":458,"y":927,"links":["w_third_eye_4"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_third_eye"},
{"id":"w_fair_omen","sort":354,"kind":"notable","name":"Fair Omen","branch":"Fair Omen","x":725,"y":1319,"fx":{"heal_power":0.12,"ally_hp":0.04},"tags":["Party","Recovery"],"ring_fx":{"heal_power":0.06,"ally_hp":0.02},"flavor":"Three white birds, flying left to right.","ring_n":6},
{"id":"w_fair_omen_1","sort":355,"kind":"minor","name":"Party","branch":"Fair Omen","x":760,"y":1382,"links":["w_fair_omen_6","w_fair_omen"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_fair_omen"},
{"id":"w_fair_omen_2","sort":356,"kind":"minor","name":"Recovery","branch":"Fair Omen","x":688,"y":1380,"links":["w_fair_omen_1"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_fair_omen"},
{"id":"w_fair_omen_3","sort":357,"kind":"minor","name":"Party","branch":"Fair Omen","x":653,"y":1317,"links":["w_fair_omen_2","w_p42"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_fair_omen"},
{"id":"w_fair_omen_4","sort":358,"kind":"minor","name":"Recovery","branch":"Fair Omen","x":690,"y":1256,"links":["w_fair_omen_3","w_fair_omen"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_fair_omen"},
{"id":"w_fair_omen_5","sort":359,"kind":"minor","name":"Party","branch":"Fair Omen","x":762,"y":1257,"links":["w_fair_omen_4"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_fair_omen"},
{"id":"w_fair_omen_6","sort":360,"kind":"minor","name":"Recovery","branch":"Fair Omen","x":797,"y":1320,"links":["w_fair_omen_5"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_fair_omen"},
{"id":"w_marked_deck","sort":361,"kind":"notable","name":"Marked Deck","branch":"Marked Deck","x":666,"y":1608,"fx":{"crit":0.03,"spell_pct":0.05},"tags":["Crit","Spell"],"ring_fx":{"crit":0.015,"spell_pct":0.025},"flavor":"Fate shuffles. You cut.","ring_n":8},
{"id":"w_marked_deck_1","sort":362,"kind":"minor","name":"Crit","branch":"Marked Deck","x":698,"y":1685,"links":["w_marked_deck_8","w_marked_deck"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_marked_deck"},
{"id":"w_marked_deck_2","sort":363,"kind":"minor","name":"Spell","branch":"Marked Deck","x":634,"y":1685,"links":["w_marked_deck_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_marked_deck"},
{"id":"w_marked_deck_3","sort":364,"kind":"minor","name":"Crit","branch":"Marked Deck","x":588,"y":1640,"links":["w_marked_deck_2"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_marked_deck"},
{"id":"w_marked_deck_4","sort":365,"kind":"minor","name":"Spell","branch":"Marked Deck","x":588,"y":1575,"links":["w_marked_deck_3","w_ill_omen_6"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_marked_deck"},
{"id":"w_stacked_deck","sort":366,"kind":"notable","name":"Stacked Deck","branch":"Marked Deck","x":634,"y":1530,"links":["w_marked_deck_4","w_marked_deck"],"fx":{"crit_dmg":0.2,"loot_pct":0.04},"tags":["Crit","Spell"],"flavor":"Luck is a card you put there yourself.","ring":"w_marked_deck"},
{"id":"w_marked_deck_6","sort":367,"kind":"minor","name":"Spell","branch":"Marked Deck","x":698,"y":1530,"links":["w_stacked_deck","w_fair_omen_2"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_marked_deck"},
{"id":"w_marked_deck_7","sort":368,"kind":"minor","name":"Crit","branch":"Marked Deck","x":743,"y":1575,"links":["w_marked_deck_6"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_marked_deck"},
{"id":"w_marked_deck_8","sort":369,"kind":"minor","name":"Spell","branch":"Marked Deck","x":743,"y":1640,"links":["w_marked_deck_7"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_marked_deck"},
{"id":"w_ill_omen","sort":370,"kind":"notable","name":"Ill Omen","branch":"Ill Omen","x":420,"y":1445,"fx":{"weaken":0.05,"dmg_shadow":0.06},"tags":["Shadow","Spell"],"ring_fx":{"weaken":0.025,"dmg_shadow":0.03},"flavor":"You did not bring the bad news. You are the bad news.","ring_n":6},
{"id":"w_ill_omen_1","sort":371,"kind":"minor","name":"Shadow","branch":"Ill Omen","x":440,"y":1514,"links":["w_ill_omen_6","w_ill_omen"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_ill_omen"},
{"id":"w_ill_omen_2","sort":372,"kind":"minor","name":"Spell","branch":"Ill Omen","x":370,"y":1497,"links":["w_ill_omen_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_ill_omen"},
{"id":"w_ill_omen_3","sort":373,"kind":"minor","name":"Shadow","branch":"Ill Omen","x":350,"y":1428,"links":["w_ill_omen_2"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_ill_omen"},
{"id":"w_ill_omen_4","sort":374,"kind":"minor","name":"Spell","branch":"Ill Omen","x":400,"y":1376,"links":["w_ill_omen_3","w_ill_omen"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_ill_omen"},
{"id":"w_ill_omen_5","sort":375,"kind":"minor","name":"Shadow","branch":"Ill Omen","x":470,"y":1393,"links":["w_ill_omen_4","w_p43"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_ill_omen"},
{"id":"w_ill_omen_6","sort":376,"kind":"minor","name":"Spell","branch":"Ill Omen","x":490,"y":1462,"links":["w_ill_omen_5"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_ill_omen"},
{"id":"w_p41","sort":377,"kind":"travel","name":"Intellect","branch":"Travel","x":460,"y":1099,"links":["w_start_augur"],"fx":{"a_int":4}},
{"id":"w_p42","sort":378,"kind":"travel","name":"Intellect","branch":"Travel","x":566,"y":1271,"links":["w_start_augur"],"fx":{"a_int":4}},
{"id":"w_p43","sort":379,"kind":"travel","name":"Intellect","branch":"Travel","x":489,"y":1298,"links":["w_start_augur"],"fx":{"a_int":4}},
{"id":"w_p44","sort":380,"kind":"travel","name":"Intellect","branch":"Travel","x":352,"y":780,"links":["w_third_eye_4"],"fx":{"a_int":4}},
{"id":"w_start_priest","sort":381,"kind":"start","name":"priest","branch":"Start","x":0,"y":1300,"start_class":"priest"},
{"id":"w_shepherds_ward","sort":382,"kind":"notable","name":"Shepherd's Ward","branch":"Shepherd's Ward","x":0,"y":1010,"fx":{"res_all":0.06,"heal_power":0.05},"tags":["Resist","Party"],"ring_fx":{"full:taken":-0.12},"flavor":"No lamb strays while the bell rings.","ring_n":5},
{"id":"w_shepherds_ward_1","sort":383,"kind":"minor","name":"Resist","branch":"Shepherd's Ward","x":0,"y":1082,"links":["w_shepherds_ward_5","w_shepherds_ward","w_p45"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_shepherds_ward"},
{"id":"w_shepherds_ward_2","sort":384,"kind":"minor","name":"Party","branch":"Shepherd's Ward","x":-68,"y":1032,"links":["w_shepherds_ward_1"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_shepherds_ward"},
{"id":"w_shepherds_ward_3","sort":385,"kind":"minor","name":"Resist","branch":"Shepherd's Ward","x":-42,"y":952,"links":["w_shepherds_ward_2","w_shepherds_ward"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_shepherds_ward"},
{"id":"w_shepherds_ward_4","sort":386,"kind":"minor","name":"Party","branch":"Shepherd's Ward","x":42,"y":952,"links":["w_shepherds_ward_3"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_shepherds_ward"},
{"id":"w_shepherds_ward_5","sort":387,"kind":"minor","name":"Resist","branch":"Shepherd's Ward","x":68,"y":1032,"links":["w_shepherds_ward_4"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_shepherds_ward"},
{"id":"w_holy_wrath","sort":388,"kind":"notable","name":"Holy Wrath","branch":"Holy Wrath","x":165,"y":1496,"fx":{"boss_pct":0.05,"dmg_arcane":0.1},"tags":["Arcane","Spell"],"ring_fx":{"boss_pct":0.025,"dmg_arcane":0.05},"flavor":"Light burns what hides from it.","ring_n":6},
{"id":"w_holy_wrath_1","sort":389,"kind":"minor","name":"Arcane","branch":"Holy Wrath","x":173,"y":1567,"links":["w_holy_wrath_6","w_holy_wrath"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_holy_wrath"},
{"id":"w_holy_wrath_2","sort":390,"kind":"minor","name":"Spell","branch":"Holy Wrath","x":107,"y":1539,"links":["w_holy_wrath_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_holy_wrath"},
{"id":"w_holy_wrath_3","sort":391,"kind":"minor","name":"Arcane","branch":"Holy Wrath","x":99,"y":1467,"links":["w_holy_wrath_2","w_p46"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_holy_wrath"},
{"id":"w_holy_wrath_4","sort":392,"kind":"minor","name":"Spell","branch":"Holy Wrath","x":157,"y":1424,"links":["w_holy_wrath_3","w_holy_wrath"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_holy_wrath"},
{"id":"w_holy_wrath_5","sort":393,"kind":"minor","name":"Arcane","branch":"Holy Wrath","x":223,"y":1453,"links":["w_holy_wrath_4"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_holy_wrath"},
{"id":"w_holy_wrath_6","sort":394,"kind":"minor","name":"Spell","branch":"Holy Wrath","x":231,"y":1525,"links":["w_holy_wrath_5"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_holy_wrath"},
{"id":"w_chapel_light","sort":395,"kind":"notable","name":"Chapel Light","branch":"Chapel Light","x":0,"y":1740,"fx":{"heal_power":0.15},"tags":["Party","Recovery"],"ring_fx":{"heal_power":0.075},"flavor":"A lantern in every window of the Hollow.","ring_n":8},
{"id":"w_chapel_light_1","sort":396,"kind":"minor","name":"Party","branch":"Chapel Light","x":0,"y":1824,"links":["w_chapel_light_8","w_chapel_light"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_chapel_light"},
{"id":"w_chapel_light_2","sort":397,"kind":"minor","name":"Recovery","branch":"Chapel Light","x":-59,"y":1799,"links":["w_chapel_light_1"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_chapel_light"},
{"id":"w_chapel_light_3","sort":398,"kind":"minor","name":"Party","branch":"Chapel Light","x":-84,"y":1740,"links":["w_chapel_light_2"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_chapel_light"},
{"id":"w_chapel_light_4","sort":399,"kind":"minor","name":"Recovery","branch":"Chapel Light","x":-59,"y":1681,"links":["w_chapel_light_3","w_shadow_rites_6"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_chapel_light"},
{"id":"w_lantern_bearer","sort":400,"kind":"notable","name":"Lantern Bearer","branch":"Chapel Light","x":0,"y":1656,"links":["w_chapel_light_4","w_chapel_light"],"fx":{"ally_hp":0.06,"heal_power":0.06},"tags":["Party","Recovery"],"flavor":"Those who walk with you walk in light.","ring":"w_chapel_light"},
{"id":"w_chapel_light_6","sort":401,"kind":"minor","name":"Recovery","branch":"Chapel Light","x":59,"y":1681,"links":["w_lantern_bearer","w_holy_wrath_2"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_chapel_light"},
{"id":"w_chapel_light_7","sort":402,"kind":"minor","name":"Party","branch":"Chapel Light","x":84,"y":1740,"links":["w_chapel_light_6"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_chapel_light"},
{"id":"w_chapel_light_8","sort":403,"kind":"minor","name":"Recovery","branch":"Chapel Light","x":59,"y":1799,"links":["w_chapel_light_7"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_chapel_light"},
{"id":"w_shadow_rites","sort":404,"kind":"notable","name":"Shadow Rites","branch":"Shadow Rites","x":-165,"y":1496,"fx":{"lifesteal":0.02,"dmg_shadow":0.08},"tags":["Shadow","Spell"],"ring_fx":{"lifesteal":0.01,"dmg_shadow":0.04},"flavor":"Some prayers are answered from below.","ring_n":6},
{"id":"w_shadow_rites_1","sort":405,"kind":"minor","name":"Shadow","branch":"Shadow Rites","x":-173,"y":1567,"links":["w_shadow_rites_6","w_shadow_rites"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_shadow_rites"},
{"id":"w_shadow_rites_2","sort":406,"kind":"minor","name":"Spell","branch":"Shadow Rites","x":-231,"y":1525,"links":["w_shadow_rites_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_shadow_rites"},
{"id":"w_shadow_rites_3","sort":407,"kind":"minor","name":"Shadow","branch":"Shadow Rites","x":-223,"y":1453,"links":["w_shadow_rites_2"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_shadow_rites"},
{"id":"w_shadow_rites_4","sort":408,"kind":"minor","name":"Spell","branch":"Shadow Rites","x":-157,"y":1424,"links":["w_shadow_rites_3","w_shadow_rites"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_shadow_rites"},
{"id":"w_shadow_rites_5","sort":409,"kind":"minor","name":"Shadow","branch":"Shadow Rites","x":-99,"y":1467,"links":["w_shadow_rites_4","w_p47"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_shadow_rites"},
{"id":"w_shadow_rites_6","sort":410,"kind":"minor","name":"Spell","branch":"Shadow Rites","x":-107,"y":1539,"links":["w_shadow_rites_5"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_shadow_rites"},
{"id":"w_p45","sort":411,"kind":"travel","name":"Intellect","branch":"Travel","x":8,"y":1191,"links":["w_start_priest"],"fx":{"a_int":4}},
{"id":"w_p46","sort":412,"kind":"travel","name":"Intellect","branch":"Travel","x":41,"y":1389,"links":["w_start_priest"],"fx":{"a_int":4}},
{"id":"w_p47","sort":413,"kind":"travel","name":"Intellect","branch":"Travel","x":-62,"y":1376,"links":["w_start_priest"],"fx":{"a_int":4}},
{"id":"w_p48","sort":414,"kind":"travel","name":"Intellect","branch":"Travel","x":-23,"y":844,"links":["w_shepherds_ward_3"],"fx":{"a_int":4}},
{"id":"w_p49","sort":415,"kind":"travel","name":"Spirit","branch":"Travel","x":-10,"y":735,"links":["w_p48"],"fx":{"a_spi":4}},
{"id":"w_p50","sort":416,"kind":"travel","name":"Intellect","branch":"Travel","x":-1,"y":627,"links":["w_p49"],"fx":{"a_int":4}},
{"id":"w_p51","sort":417,"kind":"travel","name":"Spirit","branch":"Travel","x":2,"y":518,"links":["w_p50"],"fx":{"a_spi":4}},
{"id":"w_start_hourkeeper","sort":418,"kind":"start","name":"Hourkeeper","branch":"Start","x":-497,"y":1201,"start_class":"hourkeeper"},
{"id":"w_slow_hour","sort":419,"kind":"notable","name":"Slow Hour","branch":"Slow Hour","x":-387,"y":933,"fx":{"res_all":0.06,"hp_pct":0.04},"tags":["Resist","Life"],"ring_fx":{"late:dmg":0.12},"flavor":"The blow is still on its way. You have had lunch.","ring_n":5},
{"id":"w_slow_hour_1","sort":420,"kind":"minor","name":"Resist","branch":"Slow Hour","x":-414,"y":1000,"links":["w_slow_hour_5","w_slow_hour","w_p52"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_slow_hour"},
{"id":"w_slow_hour_2","sort":421,"kind":"minor","name":"Life","branch":"Slow Hour","x":-458,"y":927,"links":["w_slow_hour_1"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_slow_hour"},
{"id":"w_slow_hour_3","sort":422,"kind":"minor","name":"Resist","branch":"Slow Hour","x":-403,"y":863,"links":["w_slow_hour_2","w_slow_hour"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_slow_hour"},
{"id":"w_slow_hour_4","sort":423,"kind":"minor","name":"Life","branch":"Slow Hour","x":-325,"y":895,"links":["w_slow_hour_3"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_slow_hour"},
{"id":"w_slow_hour_5","sort":424,"kind":"minor","name":"Resist","branch":"Slow Hour","x":-332,"y":980,"links":["w_slow_hour_4"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_slow_hour"},
{"id":"w_borrowed_time","sort":425,"kind":"notable","name":"Borrowed Time","branch":"Borrowed Time","x":-420,"y":1445,"fx":{"mana_pct":0.1,"mregen":0.01},"tags":["Mana","Recovery"],"ring_fx":{"mana_pct":0.05,"mregen":0.005},"flavor":"You will give it back. Later.","ring_n":6},
{"id":"w_borrowed_time_1","sort":426,"kind":"minor","name":"Mana","branch":"Borrowed Time","x":-440,"y":1514,"links":["w_borrowed_time_6","w_borrowed_time"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_borrowed_time"},
{"id":"w_borrowed_time_2","sort":427,"kind":"minor","name":"Recovery","branch":"Borrowed Time","x":-490,"y":1462,"links":["w_borrowed_time_1"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_borrowed_time"},
{"id":"w_borrowed_time_3","sort":428,"kind":"minor","name":"Mana","branch":"Borrowed Time","x":-470,"y":1393,"links":["w_borrowed_time_2","w_p53"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_borrowed_time"},
{"id":"w_borrowed_time_4","sort":429,"kind":"minor","name":"Recovery","branch":"Borrowed Time","x":-400,"y":1376,"links":["w_borrowed_time_3","w_borrowed_time"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_borrowed_time"},
{"id":"w_borrowed_time_5","sort":430,"kind":"minor","name":"Mana","branch":"Borrowed Time","x":-350,"y":1428,"links":["w_borrowed_time_4"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_borrowed_time"},
{"id":"w_borrowed_time_6","sort":431,"kind":"minor","name":"Recovery","branch":"Borrowed Time","x":-370,"y":1497,"links":["w_borrowed_time_5"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_borrowed_time"},
{"id":"w_turning_glass","sort":432,"kind":"notable","name":"Turning Glass","branch":"Turning Glass","x":-666,"y":1608,"fx":{"spell_pct":0.08,"dmg_arcane":0.06},"tags":["Arcane","Spell"],"ring_fx":{"spell_pct":0.04,"dmg_arcane":0.03},"flavor":"Turn it over and begin again.","ring_n":8},
{"id":"w_turning_glass_1","sort":433,"kind":"minor","name":"Arcane","branch":"Turning Glass","x":-698,"y":1685,"links":["w_turning_glass_8","w_turning_glass"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_turning_glass"},
{"id":"w_turning_glass_2","sort":434,"kind":"minor","name":"Spell","branch":"Turning Glass","x":-743,"y":1640,"links":["w_turning_glass_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_turning_glass"},
{"id":"w_turning_glass_3","sort":435,"kind":"minor","name":"Arcane","branch":"Turning Glass","x":-743,"y":1575,"links":["w_turning_glass_2"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_turning_glass"},
{"id":"w_turning_glass_4","sort":436,"kind":"minor","name":"Spell","branch":"Turning Glass","x":-698,"y":1530,"links":["w_turning_glass_3","w_sandstorm_6"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_turning_glass"},
{"id":"w_lost_minute","sort":437,"kind":"notable","name":"Lost Minute","branch":"Turning Glass","x":-634,"y":1530,"links":["w_turning_glass_4","w_turning_glass"],"fx":{"first_strike":0.2,"acc":0.02},"tags":["Arcane","Spell"],"flavor":"Nobody remembers it. You used it well.","ring":"w_turning_glass"},
{"id":"w_turning_glass_6","sort":438,"kind":"minor","name":"Spell","branch":"Turning Glass","x":-588,"y":1575,"links":["w_lost_minute","w_borrowed_time_2"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_turning_glass"},
{"id":"w_turning_glass_7","sort":439,"kind":"minor","name":"Arcane","branch":"Turning Glass","x":-588,"y":1640,"links":["w_turning_glass_6"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_turning_glass"},
{"id":"w_turning_glass_8","sort":440,"kind":"minor","name":"Spell","branch":"Turning Glass","x":-634,"y":1685,"links":["w_turning_glass_7"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_turning_glass"},
{"id":"w_sandstorm","sort":441,"kind":"notable","name":"Sandstorm","branch":"Sandstorm","x":-725,"y":1319,"fx":{"dmg_physical":0.08,"dodge":0.02},"tags":["Physical","Dodge"],"ring_fx":{"dmg_physical":0.04,"dodge":0.01},"flavor":"A thousand years of sand, all in one place.","ring_n":6},
{"id":"w_sandstorm_1","sort":442,"kind":"minor","name":"Physical","branch":"Sandstorm","x":-760,"y":1382,"links":["w_sandstorm_6","w_sandstorm"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_sandstorm"},
{"id":"w_sandstorm_2","sort":443,"kind":"minor","name":"Dodge","branch":"Sandstorm","x":-797,"y":1320,"links":["w_sandstorm_1"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_sandstorm"},
{"id":"w_sandstorm_3","sort":444,"kind":"minor","name":"Physical","branch":"Sandstorm","x":-762,"y":1257,"links":["w_sandstorm_2"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_sandstorm"},
{"id":"w_sandstorm_4","sort":445,"kind":"minor","name":"Dodge","branch":"Sandstorm","x":-690,"y":1256,"links":["w_sandstorm_3","w_sandstorm"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_sandstorm"},
{"id":"w_sandstorm_5","sort":446,"kind":"minor","name":"Physical","branch":"Sandstorm","x":-653,"y":1317,"links":["w_sandstorm_4","w_p54"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_sandstorm"},
{"id":"w_sandstorm_6","sort":447,"kind":"minor","name":"Dodge","branch":"Sandstorm","x":-688,"y":1380,"links":["w_sandstorm_5"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_sandstorm"},
{"id":"w_p52","sort":448,"kind":"travel","name":"Resolve","branch":"Travel","x":-446,"y":1105,"links":["w_start_hourkeeper"],"fx":{"a_res":4}},
{"id":"w_p53","sort":449,"kind":"travel","name":"Resolve","branch":"Travel","x":-498,"y":1299,"links":["w_start_hourkeeper"],"fx":{"a_res":4}},
{"id":"w_p54","sort":450,"kind":"travel","name":"Resolve","branch":"Travel","x":-580,"y":1253,"links":["w_start_hourkeeper"],"fx":{"a_res":4}},
{"id":"w_p55","sort":451,"kind":"travel","name":"Resolve","branch":"Travel","x":-303,"y":801,"links":["w_slow_hour_4"],"fx":{"a_res":4}},
{"id":"w_start_bard","sort":452,"kind":"start","name":"bard","branch":"Start","x":-919,"y":919,"start_class":"bard"},
{"id":"w_tavern_tales","sort":453,"kind":"notable","name":"Tavern Tales","branch":"Tavern Tales","x":-714,"y":714,"fx":{"xp_pct":0.05,"gold_pct":0.08},"tags":["Wealth","Party"],"ring_fx":{"combo:dmg":0.08},"flavor":"Every story is worth a round.","ring_n":5},
{"id":"w_tavern_tales_1","sort":454,"kind":"minor","name":"Wealth","branch":"Tavern Tales","x":-765,"y":765,"links":["w_tavern_tales_5","w_tavern_tales","w_p56"],"fx":{"xp_pct":0.03},"tags":["Wealth"],"ring":"w_tavern_tales"},
{"id":"w_tavern_tales_2","sort":455,"kind":"minor","name":"Party","branch":"Tavern Tales","x":-778,"y":681,"links":["w_tavern_tales_1"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_tavern_tales"},
{"id":"w_tavern_tales_3","sort":456,"kind":"minor","name":"Wealth","branch":"Tavern Tales","x":-703,"y":643,"links":["w_tavern_tales_2","w_tavern_tales"],"fx":{"loot_pct":0.03},"tags":["Wealth"],"ring":"w_tavern_tales"},
{"id":"w_tavern_tales_4","sort":457,"kind":"minor","name":"Party","branch":"Tavern Tales","x":-643,"y":703,"links":["w_tavern_tales_3"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_tavern_tales"},
{"id":"w_tavern_tales_5","sort":458,"kind":"minor","name":"Wealth","branch":"Tavern Tales","x":-681,"y":778,"links":["w_tavern_tales_4"],"fx":{"gold_pct":0.04},"tags":["Wealth"],"ring":"w_tavern_tales"},
{"id":"w_crescendo","sort":459,"kind":"notable","name":"Crescendo","branch":"Crescendo","x":-941,"y":1175,"fx":{"crit":0.02,"skill_pct":0.06},"tags":["Song","Spell"],"ring_fx":{"crit":0.01,"skill_pct":0.03},"flavor":"Build it, build it, then let it fall.","ring_n":6},
{"id":"w_crescendo_1","sort":460,"kind":"minor","name":"Song","branch":"Crescendo","x":-986,"y":1231,"links":["w_crescendo_6","w_crescendo"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_crescendo"},
{"id":"w_crescendo_2","sort":461,"kind":"minor","name":"Spell","branch":"Crescendo","x":-1012,"y":1164,"links":["w_crescendo_1"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_crescendo"},
{"id":"w_crescendo_3","sort":462,"kind":"minor","name":"Song","branch":"Crescendo","x":-967,"y":1107,"links":["w_crescendo_2","w_p57"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_crescendo"},
{"id":"w_crescendo_4","sort":463,"kind":"minor","name":"Spell","branch":"Crescendo","x":-896,"y":1118,"links":["w_crescendo_3","w_crescendo"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_crescendo"},
{"id":"w_crescendo_5","sort":464,"kind":"minor","name":"Song","branch":"Crescendo","x":-870,"y":1185,"links":["w_crescendo_4"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_crescendo"},
{"id":"w_crescendo_6","sort":465,"kind":"minor","name":"Spell","branch":"Crescendo","x":-915,"y":1242,"links":["w_crescendo_5"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_crescendo"},
{"id":"w_war_songs","sort":466,"kind":"notable","name":"War Songs","branch":"War Songs","x":-1230,"y":1230,"fx":{"skill_pct":0.06,"heal_power":0.06},"tags":["Song","Party"],"ring_fx":{"skill_pct":0.03,"heal_power":0.03},"flavor":"A song for the shield wall.","ring_n":8},
{"id":"w_war_songs_1","sort":467,"kind":"minor","name":"Song","branch":"War Songs","x":-1290,"y":1290,"links":["w_war_songs_8","w_war_songs"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_war_songs"},
{"id":"w_war_songs_2","sort":468,"kind":"minor","name":"Party","branch":"War Songs","x":-1314,"y":1230,"links":["w_war_songs_1"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_war_songs"},
{"id":"w_war_songs_3","sort":469,"kind":"minor","name":"Song","branch":"War Songs","x":-1290,"y":1171,"links":["w_war_songs_2"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_war_songs"},
{"id":"w_war_songs_4","sort":470,"kind":"minor","name":"Party","branch":"War Songs","x":-1230,"y":1146,"links":["w_war_songs_3","w_dirty_tricks_6"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_war_songs"},
{"id":"w_encore","sort":471,"kind":"notable","name":"Encore","branch":"War Songs","x":-1171,"y":1171,"links":["w_war_songs_4","w_war_songs"],"fx":{"ally_dmg":0.06,"skill_pct":0.04},"tags":["Song","Party"],"flavor":"They want more, and so do you.","ring":"w_war_songs"},
{"id":"w_war_songs_6","sort":472,"kind":"minor","name":"Party","branch":"War Songs","x":-1146,"y":1230,"links":["w_encore","w_crescendo_2"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_war_songs"},
{"id":"w_war_songs_7","sort":473,"kind":"minor","name":"Song","branch":"War Songs","x":-1171,"y":1290,"links":["w_war_songs_6"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_war_songs"},
{"id":"w_war_songs_8","sort":474,"kind":"minor","name":"Party","branch":"War Songs","x":-1230,"y":1314,"links":["w_war_songs_7"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_war_songs"},
{"id":"w_dirty_tricks","sort":475,"kind":"notable","name":"Dirty Tricks","branch":"Dirty Tricks","x":-1175,"y":941,"fx":{"dodge":0.03,"weaken":0.04},"tags":["Dodge","Crit"],"ring_fx":{"dodge":0.015,"weaken":0.02},"flavor":"Sand in the eyes is an old song too.","ring_n":6},
{"id":"w_dirty_tricks_1","sort":476,"kind":"minor","name":"Dodge","branch":"Dirty Tricks","x":-1231,"y":986,"links":["w_dirty_tricks_6","w_dirty_tricks"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_dirty_tricks"},
{"id":"w_dirty_tricks_2","sort":477,"kind":"minor","name":"Crit","branch":"Dirty Tricks","x":-1242,"y":915,"links":["w_dirty_tricks_1"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_dirty_tricks"},
{"id":"w_dirty_tricks_3","sort":478,"kind":"minor","name":"Dodge","branch":"Dirty Tricks","x":-1185,"y":870,"links":["w_dirty_tricks_2"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_dirty_tricks"},
{"id":"w_dirty_tricks_4","sort":479,"kind":"minor","name":"Crit","branch":"Dirty Tricks","x":-1118,"y":896,"links":["w_dirty_tricks_3","w_dirty_tricks"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_dirty_tricks"},
{"id":"w_dirty_tricks_5","sort":480,"kind":"minor","name":"Dodge","branch":"Dirty Tricks","x":-1107,"y":967,"links":["w_dirty_tricks_4","w_p58"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_dirty_tricks"},
{"id":"w_dirty_tricks_6","sort":481,"kind":"minor","name":"Crit","branch":"Dirty Tricks","x":-1164,"y":1012,"links":["w_dirty_tricks_5"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_dirty_tricks"},
{"id":"w_p56","sort":482,"kind":"travel","name":"Spirit","branch":"Travel","x":-844,"y":840,"links":["w_start_bard"],"fx":{"a_spi":4}},
{"id":"w_p57","sort":483,"kind":"travel","name":"Spirit","branch":"Travel","x":-935,"y":1015,"links":["w_start_bard"],"fx":{"a_spi":4}},
{"id":"w_p58","sort":484,"kind":"travel","name":"Spirit","branch":"Travel","x":-1014,"y":939,"links":["w_start_bard"],"fx":{"a_spi":4}},
{"id":"w_p59","sort":485,"kind":"travel","name":"Spirit","branch":"Travel","x":-564,"y":627,"links":["w_tavern_tales_4"],"fx":{"a_spi":4}},
{"id":"w_p60","sort":486,"kind":"travel","name":"Dexterity","branch":"Travel","x":-489,"y":547,"links":["w_p59"],"fx":{"a_dex":4}},
{"id":"w_p61","sort":487,"kind":"travel","name":"Spirit","branch":"Travel","x":-418,"y":464,"links":["w_p60"],"fx":{"a_spi":4}},
{"id":"w_p62","sort":488,"kind":"travel","name":"Dexterity","branch":"Travel","x":-351,"y":378,"links":["w_p61"],"fx":{"a_dex":4}},
{"id":"w_start_ranger","sort":489,"kind":"start","name":"ranger","branch":"Start","x":-1300,"y":0,"start_class":"ranger"},
{"id":"w_fleet_foot","sort":490,"kind":"notable","name":"Fleet Foot","branch":"Fleet Foot","x":-1010,"y":0,"fx":{"dodge":0.03,"hunt_speed":0.04},"tags":["Dodge","Wealth"],"ring_fx":{"far:dmg":0.08},"flavor":"Light on the moss, gone before the snap.","ring_n":5},
{"id":"w_fleet_foot_1","sort":491,"kind":"minor","name":"Dodge","branch":"Fleet Foot","x":-1082,"y":0,"links":["w_fleet_foot_5","w_fleet_foot","w_p63"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_fleet_foot"},
{"id":"w_fleet_foot_2","sort":492,"kind":"minor","name":"Wealth","branch":"Fleet Foot","x":-1032,"y":-68,"links":["w_fleet_foot_1"],"fx":{"loot_pct":0.03},"tags":["Wealth"],"ring":"w_fleet_foot"},
{"id":"w_fleet_foot_3","sort":493,"kind":"minor","name":"Dodge","branch":"Fleet Foot","x":-952,"y":-42,"links":["w_fleet_foot_2","w_fleet_foot"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_fleet_foot"},
{"id":"w_fleet_foot_4","sort":494,"kind":"minor","name":"Wealth","branch":"Fleet Foot","x":-952,"y":42,"links":["w_fleet_foot_3"],"fx":{"gold_pct":0.04},"tags":["Wealth"],"ring":"w_fleet_foot"},
{"id":"w_fleet_foot_5","sort":495,"kind":"minor","name":"Dodge","branch":"Fleet Foot","x":-1032,"y":68,"links":["w_fleet_foot_4"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_fleet_foot"},
{"id":"w_venom_barbs","sort":496,"kind":"notable","name":"Venom Barbs","branch":"Venom Barbs","x":-1496,"y":165,"fx":{"dmg_poison":0.08,"ranged_pct":0.04},"tags":["Poison","Ranged"],"ring_fx":{"dmg_poison":0.04,"ranged_pct":0.02},"flavor":"Dipped in fen-adder.","ring_n":6},
{"id":"w_venom_barbs_1","sort":497,"kind":"minor","name":"Poison","branch":"Venom Barbs","x":-1567,"y":173,"links":["w_venom_barbs_6","w_venom_barbs"],"fx":{"dmg_poison":0.05},"tags":["Poison"],"ring":"w_venom_barbs"},
{"id":"w_venom_barbs_2","sort":498,"kind":"minor","name":"Ranged","branch":"Venom Barbs","x":-1539,"y":107,"links":["w_venom_barbs_1"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_venom_barbs"},
{"id":"w_venom_barbs_3","sort":499,"kind":"minor","name":"Poison","branch":"Venom Barbs","x":-1467,"y":99,"links":["w_venom_barbs_2","w_p64"],"fx":{"dmg_poison":0.05},"tags":["Poison"],"ring":"w_venom_barbs"},
{"id":"w_venom_barbs_4","sort":500,"kind":"minor","name":"Ranged","branch":"Venom Barbs","x":-1424,"y":157,"links":["w_venom_barbs_3","w_venom_barbs"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_venom_barbs"},
{"id":"w_venom_barbs_5","sort":501,"kind":"minor","name":"Poison","branch":"Venom Barbs","x":-1453,"y":223,"links":["w_venom_barbs_4"],"fx":{"dmg_poison":0.05},"tags":["Poison"],"ring":"w_venom_barbs"},
{"id":"w_venom_barbs_6","sort":502,"kind":"minor","name":"Ranged","branch":"Venom Barbs","x":-1525,"y":231,"links":["w_venom_barbs_5"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_venom_barbs"},
{"id":"w_longbow","sort":503,"kind":"notable","name":"Longbow","branch":"Longbow","x":-1740,"y":0,"fx":{"crit_dmg":0.15,"ranged_pct":0.08},"tags":["Ranged","Crit"],"ring_fx":{"crit_dmg":0.075,"ranged_pct":0.04},"flavor":"Yew from the thorn-woods, string of gut.","ring_n":8},
{"id":"w_longbow_1","sort":504,"kind":"minor","name":"Ranged","branch":"Longbow","x":-1824,"y":0,"links":["w_longbow_8","w_longbow"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_longbow"},
{"id":"w_longbow_2","sort":505,"kind":"minor","name":"Crit","branch":"Longbow","x":-1799,"y":-59,"links":["w_longbow_1"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_longbow"},
{"id":"w_longbow_3","sort":506,"kind":"minor","name":"Ranged","branch":"Longbow","x":-1740,"y":-84,"links":["w_longbow_2"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_longbow"},
{"id":"w_longbow_4","sort":507,"kind":"minor","name":"Crit","branch":"Longbow","x":-1681,"y":-59,"links":["w_longbow_3","w_hunters_pack_6"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_longbow"},
{"id":"w_deadeye","sort":508,"kind":"notable","name":"Deadeye","branch":"Longbow","x":-1656,"y":0,"links":["w_longbow_4","w_longbow"],"fx":{"acc":0.03,"first_strike":0.25},"tags":["Ranged","Crit"],"flavor":"The first arrow decides the hunt.","ring":"w_longbow"},
{"id":"w_longbow_6","sort":509,"kind":"minor","name":"Crit","branch":"Longbow","x":-1681,"y":59,"links":["w_deadeye","w_venom_barbs_2"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_longbow"},
{"id":"w_longbow_7","sort":510,"kind":"minor","name":"Ranged","branch":"Longbow","x":-1740,"y":84,"links":["w_longbow_6"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_longbow"},
{"id":"w_longbow_8","sort":511,"kind":"minor","name":"Crit","branch":"Longbow","x":-1799,"y":59,"links":["w_longbow_7"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_longbow"},
{"id":"w_hunters_pack","sort":512,"kind":"notable","name":"Hunter's Pack","branch":"Hunter's Pack","x":-1496,"y":-165,"fx":{"pet":0.1,"ranged_pct":0.04},"tags":["Summon","Ranged"],"ring_fx":{"pet":0.05,"ranged_pct":0.02},"flavor":"You never hunt alone.","ring_n":6},
{"id":"w_hunters_pack_1","sort":513,"kind":"minor","name":"Summon","branch":"Hunter's Pack","x":-1567,"y":-173,"links":["w_hunters_pack_6","w_hunters_pack"],"fx":{"summon_dmg":0.06},"tags":["Summon"],"ring":"w_hunters_pack"},
{"id":"w_hunters_pack_2","sort":514,"kind":"minor","name":"Ranged","branch":"Hunter's Pack","x":-1525,"y":-231,"links":["w_hunters_pack_1"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_hunters_pack"},
{"id":"w_hunters_pack_3","sort":515,"kind":"minor","name":"Summon","branch":"Hunter's Pack","x":-1453,"y":-223,"links":["w_hunters_pack_2"],"fx":{"summon_dmg":0.06},"tags":["Summon"],"ring":"w_hunters_pack"},
{"id":"w_hunters_pack_4","sort":516,"kind":"minor","name":"Ranged","branch":"Hunter's Pack","x":-1424,"y":-157,"links":["w_hunters_pack_3","w_hunters_pack"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_hunters_pack"},
{"id":"w_hunters_pack_5","sort":517,"kind":"minor","name":"Summon","branch":"Hunter's Pack","x":-1467,"y":-99,"links":["w_hunters_pack_4","w_p65"],"fx":{"summon_dmg":0.06},"tags":["Summon"],"ring":"w_hunters_pack"},
{"id":"w_hunters_pack_6","sort":518,"kind":"minor","name":"Ranged","branch":"Hunter's Pack","x":-1539,"y":-107,"links":["w_hunters_pack_5"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_hunters_pack"},
{"id":"w_p63","sort":519,"kind":"travel","name":"Agility","branch":"Travel","x":-1191,"y":12,"links":["w_start_ranger"],"fx":{"a_agi":4}},
{"id":"w_p64","sort":520,"kind":"travel","name":"Agility","branch":"Travel","x":-1381,"y":54,"links":["w_start_ranger"],"fx":{"a_agi":4}},
{"id":"w_p65","sort":521,"kind":"travel","name":"Agility","branch":"Travel","x":-1377,"y":-60,"links":["w_start_ranger"],"fx":{"a_agi":4}},
{"id":"w_p66","sort":522,"kind":"travel","name":"Agility","branch":"Travel","x":-844,"y":-23,"links":["w_fleet_foot_3"],"fx":{"a_agi":4}},
{"id":"w_p67","sort":523,"kind":"travel","name":"Dexterity","branch":"Travel","x":-735,"y":-10,"links":["w_p66"],"fx":{"a_dex":4}},
{"id":"w_p68","sort":524,"kind":"travel","name":"Agility","branch":"Travel","x":-627,"y":-1,"links":["w_p67"],"fx":{"a_agi":4}},
{"id":"w_p69","sort":525,"kind":"travel","name":"Dexterity","branch":"Travel","x":-518,"y":2,"links":["w_p68"],"fx":{"a_dex":4}},
{"id":"w_start_oathsworn","sort":526,"kind":"start","name":"Oathsworn","branch":"Start","x":-1201,"y":-497,"start_class":"oathsworn"},
{"id":"w_first_vow","sort":527,"kind":"notable","name":"First Vow","branch":"First Vow","x":-933,"y":-387,"fx":{"block":0.06,"def_pct":0.06},"tags":["Block","Armor"],"ring_fx":{"solo:taken":-0.08},"flavor":"Spoken at seven, to a dog. Kept ever since.","ring_n":5},
{"id":"w_first_vow_1","sort":528,"kind":"minor","name":"Block","branch":"First Vow","x":-1000,"y":-414,"links":["w_first_vow_5","w_first_vow","w_p70"],"fx":{"block":0.02},"tags":["Block"],"ring":"w_first_vow"},
{"id":"w_first_vow_2","sort":529,"kind":"minor","name":"Armor","branch":"First Vow","x":-927,"y":-458,"links":["w_first_vow_1"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_first_vow"},
{"id":"w_first_vow_3","sort":530,"kind":"minor","name":"Block","branch":"First Vow","x":-863,"y":-403,"links":["w_first_vow_2","w_first_vow"],"fx":{"block":0.02},"tags":["Block"],"ring":"w_first_vow"},
{"id":"w_first_vow_4","sort":531,"kind":"minor","name":"Armor","branch":"First Vow","x":-895,"y":-325,"links":["w_first_vow_3"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_first_vow"},
{"id":"w_first_vow_5","sort":532,"kind":"minor","name":"Block","branch":"First Vow","x":-980,"y":-332,"links":["w_first_vow_4"],"fx":{"block":0.02},"tags":["Block"],"ring":"w_first_vow"},
{"id":"w_iron_word","sort":533,"kind":"notable","name":"Iron Word","branch":"Iron Word","x":-1445,"y":-420,"fx":{"def_pct":0.1,"res_all":0.04},"tags":["Armor","Resist"],"ring_fx":{"def_pct":0.05,"res_all":0.02},"flavor":"You said you would stand here. So you stand here.","ring_n":6},
{"id":"w_iron_word_1","sort":534,"kind":"minor","name":"Armor","branch":"Iron Word","x":-1514,"y":-440,"links":["w_iron_word_6","w_iron_word"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_iron_word"},
{"id":"w_iron_word_2","sort":535,"kind":"minor","name":"Resist","branch":"Iron Word","x":-1462,"y":-490,"links":["w_iron_word_1"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_iron_word"},
{"id":"w_iron_word_3","sort":536,"kind":"minor","name":"Armor","branch":"Iron Word","x":-1393,"y":-470,"links":["w_iron_word_2","w_p71"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_iron_word"},
{"id":"w_iron_word_4","sort":537,"kind":"minor","name":"Resist","branch":"Iron Word","x":-1376,"y":-400,"links":["w_iron_word_3","w_iron_word"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_iron_word"},
{"id":"w_iron_word_5","sort":538,"kind":"minor","name":"Armor","branch":"Iron Word","x":-1428,"y":-350,"links":["w_iron_word_4"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_iron_word"},
{"id":"w_iron_word_6","sort":539,"kind":"minor","name":"Resist","branch":"Iron Word","x":-1497,"y":-370,"links":["w_iron_word_5"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_iron_word"},
{"id":"w_kept_promise","sort":540,"kind":"notable","name":"Kept Promise","branch":"Kept Promise","x":-1608,"y":-666,"fx":{"melee_pct":0.1,"boss_pct":0.05},"tags":["Melee","Physical"],"ring_fx":{"melee_pct":0.05,"boss_pct":0.025},"flavor":"You told them you would be back.","ring_n":8},
{"id":"w_kept_promise_1","sort":541,"kind":"minor","name":"Melee","branch":"Kept Promise","x":-1685,"y":-698,"links":["w_kept_promise_8","w_kept_promise"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_kept_promise"},
{"id":"w_kept_promise_2","sort":542,"kind":"minor","name":"Physical","branch":"Kept Promise","x":-1640,"y":-743,"links":["w_kept_promise_1"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_kept_promise"},
{"id":"w_kept_promise_3","sort":543,"kind":"minor","name":"Melee","branch":"Kept Promise","x":-1575,"y":-743,"links":["w_kept_promise_2"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_kept_promise"},
{"id":"w_kept_promise_4","sort":544,"kind":"minor","name":"Physical","branch":"Kept Promise","x":-1530,"y":-698,"links":["w_kept_promise_3","w_heavy_heart_6"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_kept_promise"},
{"id":"w_sworn_enemy","sort":545,"kind":"notable","name":"Sworn Enemy","branch":"Kept Promise","x":-1530,"y":-634,"links":["w_kept_promise_4","w_kept_promise"],"fx":{"crit_dmg":0.2,"boss_pct":0.05},"tags":["Melee","Physical"],"flavor":"There is a name on the blade. It is not yours.","ring":"w_kept_promise"},
{"id":"w_kept_promise_6","sort":546,"kind":"minor","name":"Physical","branch":"Kept Promise","x":-1575,"y":-588,"links":["w_sworn_enemy","w_iron_word_2"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_kept_promise"},
{"id":"w_kept_promise_7","sort":547,"kind":"minor","name":"Melee","branch":"Kept Promise","x":-1640,"y":-588,"links":["w_kept_promise_6"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_kept_promise"},
{"id":"w_kept_promise_8","sort":548,"kind":"minor","name":"Physical","branch":"Kept Promise","x":-1685,"y":-634,"links":["w_kept_promise_7"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_kept_promise"},
{"id":"w_heavy_heart","sort":549,"kind":"notable","name":"Heavy Heart","branch":"Heavy Heart","x":-1319,"y":-725,"fx":{"hp_pct":0.1,"regen":0.002},"tags":["Life","Recovery"],"ring_fx":{"hp_pct":0.05,"regen":0.001},"flavor":"Promises weigh something. So do you.","ring_n":6},
{"id":"w_heavy_heart_1","sort":550,"kind":"minor","name":"Life","branch":"Heavy Heart","x":-1382,"y":-760,"links":["w_heavy_heart_6","w_heavy_heart"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_heavy_heart"},
{"id":"w_heavy_heart_2","sort":551,"kind":"minor","name":"Recovery","branch":"Heavy Heart","x":-1320,"y":-797,"links":["w_heavy_heart_1"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_heavy_heart"},
{"id":"w_heavy_heart_3","sort":552,"kind":"minor","name":"Life","branch":"Heavy Heart","x":-1257,"y":-762,"links":["w_heavy_heart_2"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_heavy_heart"},
{"id":"w_heavy_heart_4","sort":553,"kind":"minor","name":"Recovery","branch":"Heavy Heart","x":-1256,"y":-690,"links":["w_heavy_heart_3","w_heavy_heart"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_heavy_heart"},
{"id":"w_heavy_heart_5","sort":554,"kind":"minor","name":"Life","branch":"Heavy Heart","x":-1317,"y":-653,"links":["w_heavy_heart_4","w_p72"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_heavy_heart"},
{"id":"w_heavy_heart_6","sort":555,"kind":"minor","name":"Recovery","branch":"Heavy Heart","x":-1380,"y":-688,"links":["w_heavy_heart_5"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_heavy_heart"},
{"id":"w_p70","sort":556,"kind":"travel","name":"Resolve","branch":"Travel","x":-1107,"y":-440,"links":["w_start_oathsworn"],"fx":{"a_res":4}},
{"id":"w_p71","sort":557,"kind":"travel","name":"Resolve","branch":"Travel","x":-1297,"y":-485,"links":["w_start_oathsworn"],"fx":{"a_res":4}},
{"id":"w_p72","sort":558,"kind":"travel","name":"Resolve","branch":"Travel","x":-1254,"y":-579,"links":["w_start_oathsworn"],"fx":{"a_res":4}},
{"id":"w_p73","sort":559,"kind":"travel","name":"Resolve","branch":"Travel","x":-787,"y":-343,"links":["w_first_vow_3"],"fx":{"a_res":4}},
{"id":"w_start_monk","sort":560,"kind":"start","name":"monk","branch":"Start","x":-919,"y":-919,"start_class":"monk"},
{"id":"w_iron_body","sort":561,"kind":"notable","name":"Iron Body","branch":"Iron Body","x":-714,"y":-714,"fx":{"def_pct":0.1,"unarmed":0.05},"tags":["Armor","Life"],"ring_fx":{"near:dmg":0.07},"flavor":"Ten thousand mornings of cold water.","ring_n":5},
{"id":"w_iron_body_1","sort":562,"kind":"minor","name":"Armor","branch":"Iron Body","x":-765,"y":-765,"links":["w_iron_body_5","w_iron_body","w_p74"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_iron_body"},
{"id":"w_iron_body_2","sort":563,"kind":"minor","name":"Life","branch":"Iron Body","x":-681,"y":-778,"links":["w_iron_body_1"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_iron_body"},
{"id":"w_iron_body_3","sort":564,"kind":"minor","name":"Armor","branch":"Iron Body","x":-643,"y":-703,"links":["w_iron_body_2","w_iron_body"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_iron_body"},
{"id":"w_iron_body_4","sort":565,"kind":"minor","name":"Life","branch":"Iron Body","x":-703,"y":-643,"links":["w_iron_body_3"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_iron_body"},
{"id":"w_iron_body_5","sort":566,"kind":"minor","name":"Armor","branch":"Iron Body","x":-778,"y":-681,"links":["w_iron_body_4"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_iron_body"},
{"id":"w_still_mind","sort":567,"kind":"notable","name":"Still Mind","branch":"Still Mind","x":-1175,"y":-941,"fx":{"mregen":0.01,"mana_pct":0.06},"tags":["Mana","Recovery"],"ring_fx":{"mregen":0.005,"mana_pct":0.03},"flavor":"Breathe in. The fight can wait.","ring_n":6},
{"id":"w_still_mind_1","sort":568,"kind":"minor","name":"Mana","branch":"Still Mind","x":-1231,"y":-986,"links":["w_still_mind_6","w_still_mind"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_still_mind"},
{"id":"w_still_mind_2","sort":569,"kind":"minor","name":"Recovery","branch":"Still Mind","x":-1164,"y":-1012,"links":["w_still_mind_1"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_still_mind"},
{"id":"w_still_mind_3","sort":570,"kind":"minor","name":"Mana","branch":"Still Mind","x":-1107,"y":-967,"links":["w_still_mind_2","w_p75"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_still_mind"},
{"id":"w_still_mind_4","sort":571,"kind":"minor","name":"Recovery","branch":"Still Mind","x":-1118,"y":-896,"links":["w_still_mind_3","w_still_mind"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_still_mind"},
{"id":"w_still_mind_5","sort":572,"kind":"minor","name":"Mana","branch":"Still Mind","x":-1185,"y":-870,"links":["w_still_mind_4"],"fx":{"mana_pct":0.05},"tags":["Mana"],"ring":"w_still_mind"},
{"id":"w_still_mind_6","sort":573,"kind":"minor","name":"Recovery","branch":"Still Mind","x":-1242,"y":-915,"links":["w_still_mind_5"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_still_mind"},
{"id":"w_empty_hand","sort":574,"kind":"notable","name":"Empty Hand","branch":"Empty Hand","x":-1230,"y":-1230,"fx":{"unarmed":0.1,"melee_pct":0.05},"tags":["Melee","Physical"],"ring_fx":{"unarmed":0.05,"melee_pct":0.025},"flavor":"Nothing in the hand, everything in the strike.","ring_n":8},
{"id":"w_empty_hand_1","sort":575,"kind":"minor","name":"Melee","branch":"Empty Hand","x":-1290,"y":-1290,"links":["w_empty_hand_8","w_empty_hand"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_empty_hand"},
{"id":"w_empty_hand_2","sort":576,"kind":"minor","name":"Physical","branch":"Empty Hand","x":-1230,"y":-1314,"links":["w_empty_hand_1"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_empty_hand"},
{"id":"w_empty_hand_3","sort":577,"kind":"minor","name":"Melee","branch":"Empty Hand","x":-1171,"y":-1290,"links":["w_empty_hand_2"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_empty_hand"},
{"id":"w_empty_hand_4","sort":578,"kind":"minor","name":"Physical","branch":"Empty Hand","x":-1146,"y":-1230,"links":["w_empty_hand_3","w_wind_step_6"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_empty_hand"},
{"id":"w_hundred_palms","sort":579,"kind":"notable","name":"Hundred Palms","branch":"Empty Hand","x":-1171,"y":-1171,"links":["w_empty_hand_4","w_empty_hand"],"fx":{"double_strike":0.07},"tags":["Melee","Physical"],"flavor":"Count them, if you can.","ring":"w_empty_hand"},
{"id":"w_empty_hand_6","sort":580,"kind":"minor","name":"Physical","branch":"Empty Hand","x":-1230,"y":-1146,"links":["w_hundred_palms","w_still_mind_2"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_empty_hand"},
{"id":"w_empty_hand_7","sort":581,"kind":"minor","name":"Melee","branch":"Empty Hand","x":-1290,"y":-1171,"links":["w_empty_hand_6"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_empty_hand"},
{"id":"w_empty_hand_8","sort":582,"kind":"minor","name":"Physical","branch":"Empty Hand","x":-1314,"y":-1230,"links":["w_empty_hand_7"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_empty_hand"},
{"id":"w_wind_step","sort":583,"kind":"notable","name":"Wind Step","branch":"Wind Step","x":-941,"y":-1175,"fx":{"dodge":0.025,"melee_pct":0.04},"tags":["Dodge","Melee"],"ring_fx":{"dodge":0.013,"melee_pct":0.02},"flavor":"Where the blow lands, you were.","ring_n":6},
{"id":"w_wind_step_1","sort":584,"kind":"minor","name":"Dodge","branch":"Wind Step","x":-986,"y":-1231,"links":["w_wind_step_6","w_wind_step"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_wind_step"},
{"id":"w_wind_step_2","sort":585,"kind":"minor","name":"Melee","branch":"Wind Step","x":-915,"y":-1242,"links":["w_wind_step_1"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_wind_step"},
{"id":"w_wind_step_3","sort":586,"kind":"minor","name":"Dodge","branch":"Wind Step","x":-870,"y":-1185,"links":["w_wind_step_2"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_wind_step"},
{"id":"w_wind_step_4","sort":587,"kind":"minor","name":"Melee","branch":"Wind Step","x":-896,"y":-1118,"links":["w_wind_step_3","w_wind_step"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_wind_step"},
{"id":"w_wind_step_5","sort":588,"kind":"minor","name":"Dodge","branch":"Wind Step","x":-967,"y":-1107,"links":["w_wind_step_4","w_p76"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_wind_step"},
{"id":"w_wind_step_6","sort":589,"kind":"minor","name":"Melee","branch":"Wind Step","x":-1012,"y":-1164,"links":["w_wind_step_5"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_wind_step"},
{"id":"w_p74","sort":590,"kind":"travel","name":"Dexterity","branch":"Travel","x":-840,"y":-844,"links":["w_start_monk"],"fx":{"a_dex":4}},
{"id":"w_p75","sort":591,"kind":"travel","name":"Dexterity","branch":"Travel","x":-1010,"y":-957,"links":["w_start_monk"],"fx":{"a_dex":4}},
{"id":"w_p76","sort":592,"kind":"travel","name":"Dexterity","branch":"Travel","x":-927,"y":-1017,"links":["w_start_monk"],"fx":{"a_dex":4}},
{"id":"w_p77","sort":593,"kind":"travel","name":"Dexterity","branch":"Travel","x":-580,"y":-613,"links":["w_iron_body_3"],"fx":{"a_dex":4}},
{"id":"w_p78","sort":594,"kind":"travel","name":"Agility","branch":"Travel","x":-513,"y":-527,"links":["w_p77"],"fx":{"a_agi":4}},
{"id":"w_p79","sort":595,"kind":"travel","name":"Dexterity","branch":"Travel","x":-442,"y":-444,"links":["w_p78"],"fx":{"a_dex":4}},
{"id":"w_p80","sort":596,"kind":"travel","name":"Agility","branch":"Travel","x":-367,"y":-365,"links":["w_p79"],"fx":{"a_agi":4}},
{"id":"w_start_marshal","sort":597,"kind":"start","name":"Marshal","branch":"Start","x":-497,"y":-1201,"start_class":"marshal"},
{"id":"w_field_orders","sort":598,"kind":"notable","name":"Field Orders","branch":"Field Orders","x":-387,"y":-933,"fx":{"ally_dmg":0.08,"ally_hp":0.06},"tags":["Party","Song"],"ring_fx":{"ally:dmg":0.03},"flavor":"Three words, and the line moves.","ring_n":5},
{"id":"w_field_orders_1","sort":599,"kind":"minor","name":"Party","branch":"Field Orders","x":-414,"y":-1000,"links":["w_field_orders_5","w_field_orders","w_p81"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_field_orders"},
{"id":"w_field_orders_2","sort":600,"kind":"minor","name":"Song","branch":"Field Orders","x":-332,"y":-980,"links":["w_field_orders_1"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_field_orders"},
{"id":"w_field_orders_3","sort":601,"kind":"minor","name":"Party","branch":"Field Orders","x":-325,"y":-895,"links":["w_field_orders_2","w_field_orders"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_field_orders"},
{"id":"w_field_orders_4","sort":602,"kind":"minor","name":"Song","branch":"Field Orders","x":-403,"y":-863,"links":["w_field_orders_3"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_field_orders"},
{"id":"w_field_orders_5","sort":603,"kind":"minor","name":"Party","branch":"Field Orders","x":-458,"y":-927,"links":["w_field_orders_4"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_field_orders"},
{"id":"w_drilled_ranks","sort":604,"kind":"notable","name":"Drilled Ranks","branch":"Drilled Ranks","x":-725,"y":-1319,"fx":{"block":0.05,"def_pct":0.08},"tags":["Block","Armor"],"ring_fx":{"block":0.025,"def_pct":0.04},"flavor":"Step, shield, step, shield.","ring_n":6},
{"id":"w_drilled_ranks_1","sort":605,"kind":"minor","name":"Block","branch":"Drilled Ranks","x":-760,"y":-1382,"links":["w_drilled_ranks_6","w_drilled_ranks"],"fx":{"block":0.02},"tags":["Block"],"ring":"w_drilled_ranks"},
{"id":"w_drilled_ranks_2","sort":606,"kind":"minor","name":"Armor","branch":"Drilled Ranks","x":-688,"y":-1380,"links":["w_drilled_ranks_1"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_drilled_ranks"},
{"id":"w_drilled_ranks_3","sort":607,"kind":"minor","name":"Block","branch":"Drilled Ranks","x":-653,"y":-1317,"links":["w_drilled_ranks_2","w_p82"],"fx":{"block":0.02},"tags":["Block"],"ring":"w_drilled_ranks"},
{"id":"w_drilled_ranks_4","sort":608,"kind":"minor","name":"Armor","branch":"Drilled Ranks","x":-690,"y":-1256,"links":["w_drilled_ranks_3","w_drilled_ranks"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_drilled_ranks"},
{"id":"w_drilled_ranks_5","sort":609,"kind":"minor","name":"Block","branch":"Drilled Ranks","x":-762,"y":-1257,"links":["w_drilled_ranks_4"],"fx":{"block":0.02},"tags":["Block"],"ring":"w_drilled_ranks"},
{"id":"w_drilled_ranks_6","sort":610,"kind":"minor","name":"Armor","branch":"Drilled Ranks","x":-797,"y":-1320,"links":["w_drilled_ranks_5"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_drilled_ranks"},
{"id":"w_battle_standard","sort":611,"kind":"notable","name":"Battle Standard","branch":"Battle Standard","x":-666,"y":-1608,"fx":{"melee_pct":0.08,"ally_dmg":0.05},"tags":["Melee","Party"],"ring_fx":{"melee_pct":0.04,"ally_dmg":0.025},"flavor":"While it stands, so do they.","ring_n":8},
{"id":"w_battle_standard_1","sort":612,"kind":"minor","name":"Melee","branch":"Battle Standard","x":-698,"y":-1685,"links":["w_battle_standard_8","w_battle_standard"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_battle_standard"},
{"id":"w_battle_standard_2","sort":613,"kind":"minor","name":"Party","branch":"Battle Standard","x":-634,"y":-1685,"links":["w_battle_standard_1"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_battle_standard"},
{"id":"w_battle_standard_3","sort":614,"kind":"minor","name":"Melee","branch":"Battle Standard","x":-588,"y":-1640,"links":["w_battle_standard_2"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_battle_standard"},
{"id":"w_battle_standard_4","sort":615,"kind":"minor","name":"Party","branch":"Battle Standard","x":-588,"y":-1575,"links":["w_battle_standard_3","w_vanguard_6"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_battle_standard"},
{"id":"w_rally","sort":616,"kind":"notable","name":"Rally","branch":"Battle Standard","x":-634,"y":-1530,"links":["w_battle_standard_4","w_battle_standard"],"fx":{"heal_power":0.06,"hp_pct":0.05},"tags":["Melee","Party"],"flavor":"The horn sounds once more.","ring":"w_battle_standard"},
{"id":"w_battle_standard_6","sort":617,"kind":"minor","name":"Party","branch":"Battle Standard","x":-698,"y":-1530,"links":["w_rally","w_drilled_ranks_2"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_battle_standard"},
{"id":"w_battle_standard_7","sort":618,"kind":"minor","name":"Melee","branch":"Battle Standard","x":-743,"y":-1575,"links":["w_battle_standard_6"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_battle_standard"},
{"id":"w_battle_standard_8","sort":619,"kind":"minor","name":"Party","branch":"Battle Standard","x":-743,"y":-1640,"links":["w_battle_standard_7"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_battle_standard"},
{"id":"w_vanguard","sort":620,"kind":"notable","name":"Vanguard","branch":"Vanguard","x":-420,"y":-1445,"fx":{"first_strike":0.2,"dmg_physical":0.05},"tags":["Physical","Crit"],"ring_fx":{"first_strike":0.1,"dmg_physical":0.025},"flavor":"First through the gate, every time.","ring_n":6},
{"id":"w_vanguard_1","sort":621,"kind":"minor","name":"Physical","branch":"Vanguard","x":-440,"y":-1514,"links":["w_vanguard_6","w_vanguard"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_vanguard"},
{"id":"w_vanguard_2","sort":622,"kind":"minor","name":"Crit","branch":"Vanguard","x":-370,"y":-1497,"links":["w_vanguard_1"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_vanguard"},
{"id":"w_vanguard_3","sort":623,"kind":"minor","name":"Physical","branch":"Vanguard","x":-350,"y":-1428,"links":["w_vanguard_2"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_vanguard"},
{"id":"w_vanguard_4","sort":624,"kind":"minor","name":"Crit","branch":"Vanguard","x":-400,"y":-1376,"links":["w_vanguard_3","w_vanguard"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_vanguard"},
{"id":"w_vanguard_5","sort":625,"kind":"minor","name":"Physical","branch":"Vanguard","x":-470,"y":-1393,"links":["w_vanguard_4","w_p83"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_vanguard"},
{"id":"w_vanguard_6","sort":626,"kind":"minor","name":"Crit","branch":"Vanguard","x":-490,"y":-1462,"links":["w_vanguard_5"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_vanguard"},
{"id":"w_p81","sort":627,"kind":"travel","name":"Spirit","branch":"Travel","x":-456,"y":-1100,"links":["w_start_marshal"],"fx":{"a_spi":4}},
{"id":"w_p82","sort":628,"kind":"travel","name":"Spirit","branch":"Travel","x":-581,"y":-1252,"links":["w_start_marshal"],"fx":{"a_spi":4}},
{"id":"w_p83","sort":629,"kind":"travel","name":"Spirit","branch":"Travel","x":-498,"y":-1299,"links":["w_start_marshal"],"fx":{"a_spi":4}},
{"id":"w_p84","sort":630,"kind":"travel","name":"Spirit","branch":"Travel","x":-352,"y":-780,"links":["w_field_orders_4"],"fx":{"a_spi":4}},
{"id":"w_p85","sort":631,"kind":"travel","name":"Resolve","branch":"Travel","x":0,"y":-146,"links":["w_start_wanderer"],"fx":{"a_res":4}},
{"id":"w_p86","sort":632,"kind":"travel","name":"Resolve","branch":"Travel","x":103,"y":-103,"links":["w_start_wanderer"],"fx":{"a_res":4}},
{"id":"w_p87","sort":633,"kind":"travel","name":"Resolve","branch":"Travel","x":146,"y":0,"links":["w_start_wanderer"],"fx":{"a_res":4}},
{"id":"w_p88","sort":634,"kind":"travel","name":"Resolve","branch":"Travel","x":103,"y":103,"links":["w_start_wanderer"],"fx":{"a_res":4}},
{"id":"w_p89","sort":635,"kind":"travel","name":"Resolve","branch":"Travel","x":0,"y":146,"links":["w_start_wanderer"],"fx":{"a_res":4}},
{"id":"w_p90","sort":636,"kind":"travel","name":"Resolve","branch":"Travel","x":-103,"y":103,"links":["w_start_wanderer"],"fx":{"a_res":4}},
{"id":"w_p91","sort":637,"kind":"travel","name":"Resolve","branch":"Travel","x":-146,"y":0,"links":["w_start_wanderer"],"fx":{"a_res":4}},
{"id":"w_p92","sort":638,"kind":"travel","name":"Resolve","branch":"Travel","x":-103,"y":-103,"links":["w_start_wanderer"],"fx":{"a_res":4}},
{"id":"w_p93","sort":639,"kind":"travel","name":"Vitality","branch":"Travel","x":96,"y":-862,"links":["w_iron_hide_3"],"fx":{"a_vit":4}},
{"id":"w_p94","sort":640,"kind":"travel","name":"Strength","branch":"Travel","x":155,"y":-776,"links":["w_p93"],"fx":{"a_str":4}},
{"id":"w_p95","sort":641,"kind":"travel","name":"Vitality","branch":"Travel","x":539,"y":-691,"links":["w_green_mend_4"],"fx":{"a_vit":4}},
{"id":"w_p96","sort":642,"kind":"travel","name":"Intellect","branch":"Travel","x":437,"y":-672,"links":["w_p95"],"fx":{"a_int":4}},
{"id":"w_p97","sort":643,"kind":"travel","name":"Vitality","branch":"Travel","x":677,"y":-542,"links":["w_green_mend_3"],"fx":{"a_vit":4}},
{"id":"w_p98","sort":644,"kind":"travel","name":"Intellect","branch":"Travel","x":659,"y":-439,"links":["w_p97"],"fx":{"a_int":4}},
{"id":"w_p99","sort":645,"kind":"travel","name":"Resolve","branch":"Travel","x":870,"y":-107,"links":["w_reapers_edge_4"],"fx":{"a_res":4}},
{"id":"w_p100","sort":646,"kind":"travel","name":"Intellect","branch":"Travel","x":784,"y":-167,"links":["w_p99"],"fx":{"a_int":4}},
{"id":"w_p101","sort":647,"kind":"travel","name":"Resolve","branch":"Travel","x":862,"y":96,"links":["w_reapers_edge_3"],"fx":{"a_res":4}},
{"id":"w_p102","sort":648,"kind":"travel","name":"Intellect","branch":"Travel","x":776,"y":155,"links":["w_p101"],"fx":{"a_int":4}},
{"id":"w_p103","sort":649,"kind":"travel","name":"Spirit","branch":"Travel","x":691,"y":539,"links":["w_deep_well_4"],"fx":{"a_spi":4}},
{"id":"w_p104","sort":650,"kind":"travel","name":"Intellect","branch":"Travel","x":672,"y":437,"links":["w_p103"],"fx":{"a_int":4}},
{"id":"w_p105","sort":651,"kind":"travel","name":"Spirit","branch":"Travel","x":542,"y":677,"links":["w_deep_well_3"],"fx":{"a_spi":4}},
{"id":"w_p106","sort":652,"kind":"travel","name":"Intellect","branch":"Travel","x":439,"y":659,"links":["w_p105"],"fx":{"a_int":4}},
{"id":"w_p107","sort":653,"kind":"travel","name":"Intellect","branch":"Travel","x":107,"y":870,"links":["w_shepherds_ward_4"],"fx":{"a_int":4}},
{"id":"w_p108","sort":654,"kind":"travel","name":"Spirit","branch":"Travel","x":167,"y":784,"links":["w_p107"],"fx":{"a_spi":4}},
{"id":"w_p109","sort":655,"kind":"travel","name":"Intellect","branch":"Travel","x":-96,"y":862,"links":["w_shepherds_ward_3"],"fx":{"a_int":4}},
{"id":"w_p110","sort":656,"kind":"travel","name":"Spirit","branch":"Travel","x":-155,"y":776,"links":["w_p109"],"fx":{"a_spi":4}},
{"id":"w_p111","sort":657,"kind":"travel","name":"Spirit","branch":"Travel","x":-539,"y":691,"links":["w_tavern_tales_4"],"fx":{"a_spi":4}},
{"id":"w_p112","sort":658,"kind":"travel","name":"Dexterity","branch":"Travel","x":-437,"y":672,"links":["w_p111"],"fx":{"a_dex":4}},
{"id":"w_p113","sort":659,"kind":"travel","name":"Spirit","branch":"Travel","x":-677,"y":542,"links":["w_tavern_tales_3"],"fx":{"a_spi":4}},
{"id":"w_p114","sort":660,"kind":"travel","name":"Dexterity","branch":"Travel","x":-659,"y":439,"links":["w_p113"],"fx":{"a_dex":4}},
{"id":"w_p115","sort":661,"kind":"travel","name":"Agility","branch":"Travel","x":-870,"y":107,"links":["w_fleet_foot_4"],"fx":{"a_agi":4}},
{"id":"w_p116","sort":662,"kind":"travel","name":"Dexterity","branch":"Travel","x":-784,"y":167,"links":["w_p115"],"fx":{"a_dex":4}},
{"id":"w_p117","sort":663,"kind":"travel","name":"Agility","branch":"Travel","x":-862,"y":-96,"links":["w_fleet_foot_3"],"fx":{"a_agi":4}},
{"id":"w_p118","sort":664,"kind":"travel","name":"Dexterity","branch":"Travel","x":-776,"y":-155,"links":["w_p117"],"fx":{"a_dex":4}},
{"id":"w_p119","sort":665,"kind":"travel","name":"Dexterity","branch":"Travel","x":-691,"y":-539,"links":["w_iron_body_4"],"fx":{"a_dex":4}},
{"id":"w_p120","sort":666,"kind":"travel","name":"Agility","branch":"Travel","x":-672,"y":-437,"links":["w_p119"],"fx":{"a_agi":4}},
{"id":"w_p121","sort":667,"kind":"travel","name":"Dexterity","branch":"Travel","x":-542,"y":-677,"links":["w_iron_body_3"],"fx":{"a_dex":4}},
{"id":"w_p122","sort":668,"kind":"travel","name":"Agility","branch":"Travel","x":-439,"y":-659,"links":["w_p121"],"fx":{"a_agi":4}},
{"id":"w_p123","sort":669,"kind":"travel","name":"Vitality","branch":"Travel","x":-107,"y":-870,"links":["w_iron_hide_4"],"fx":{"a_vit":4}},
{"id":"w_p124","sort":670,"kind":"travel","name":"Strength","branch":"Travel","x":-167,"y":-784,"links":["w_p123"],"fx":{"a_str":4}},
{"id":"w_wild_hollow","sort":671,"kind":"notable","name":"Wild Hollow","branch":"Wild Hollow","x":-1146,"y":475,"fx":{"xp_pct":0.05,"gold_pct":0.05,"loot_pct":0.05},"tags":["Wealth","Dodge","Crit","Life"],"ring_fx":{"xp_pct":0.025,"gold_pct":0.025,"loot_pct":0.025},"flavor":"Nobody ever put a crest here. Nobody ever said why.","ring_n":8},
{"id":"w_wild_hollow_1","sort":672,"kind":"minor","name":"Wealth","branch":"Wild Hollow","x":-1247,"y":517,"links":["w_wild_hollow_8","w_wild_hollow"],"fx":{"gold_pct":0.04},"tags":["Wealth"],"ring":"w_wild_hollow"},
{"id":"w_wild_hollow_2","sort":673,"kind":"minor","name":"Dodge","branch":"Wild Hollow","x":-1247,"y":432,"links":["w_wild_hollow_1"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_wild_hollow"},
{"id":"w_wild_hollow_3","sort":674,"kind":"minor","name":"Crit","branch":"Wild Hollow","x":-1188,"y":373,"links":["w_wild_hollow_2"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_wild_hollow"},
{"id":"w_wild_hollow_4","sort":675,"kind":"minor","name":"Life","branch":"Wild Hollow","x":-1104,"y":373,"links":["w_wild_hollow_3"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_wild_hollow"},
{"id":"w_wild_hollow_5","sort":676,"kind":"minor","name":"Wealth","branch":"Wild Hollow","x":-1044,"y":432,"links":["w_wild_hollow_4","w_wild_hollow"],"fx":{"xp_pct":0.03},"tags":["Wealth"],"ring":"w_wild_hollow"},
{"id":"w_wild_hollow_6","sort":677,"kind":"minor","name":"Dodge","branch":"Wild Hollow","x":-1044,"y":517,"links":["w_wild_hollow_5"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_wild_hollow"},
{"id":"w_wild_hollow_7","sort":678,"kind":"minor","name":"Crit","branch":"Wild Hollow","x":-1104,"y":576,"links":["w_wild_hollow_6"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_wild_hollow"},
{"id":"w_wild_hollow_8","sort":679,"kind":"minor","name":"Life","branch":"Wild Hollow","x":-1188,"y":576,"links":["w_wild_hollow_7"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_wild_hollow"},
{"id":"w_p125","sort":680,"kind":"travel","name":"Resolve","branch":"Travel","x":-924,"y":401,"links":["w_wild_hollow_5"],"fx":{"a_res":4}},
{"id":"w_p126","sort":681,"kind":"travel","name":"Agility","branch":"Travel","x":-811,"y":354,"links":["w_p125"],"fx":{"a_agi":4}},
{"id":"w_wd_lone_wolf","sort":682,"kind":"notable","name":"Lone Wolf","branch":"Wanderer's Path","x":139,"y":-57,"links":["w_start_wanderer"],"req_level":25,"fx":{"crit":0.06,"atk_pct":0.25},"flavor":"Only a hero without a master finds this.","req_start":"wanderer"},
{"id":"w_wd_patchwork_armor","sort":683,"kind":"notable","name":"Patchwork Armor","branch":"Wanderer's Path","x":57,"y":139,"links":["w_start_wanderer"],"req_level":25,"fx":{"hp_pct":0.2,"def_pct":0.25,"res_all":0.06},"flavor":"Only a hero without a master finds this.","req_start":"wanderer"},
{"id":"w_wd_beggars_fortune","sort":684,"kind":"notable","name":"Beggar's Fortune","branch":"Wanderer's Path","x":-139,"y":57,"links":["w_start_wanderer"],"req_level":25,"fx":{"xp_pct":0.15,"gold_pct":0.3,"loot_pct":0.3},"flavor":"Only a hero without a master finds this.","req_start":"wanderer"},
{"id":"w_wd_wild_card","sort":685,"kind":"notable","name":"Wild Card","branch":"Wanderer's Path","x":-57,"y":-139,"links":["w_start_wanderer"],"req_level":25,"fx":{"def_pct":-0.1,"skill_pct":0.25,"double_strike":0.2},"flavor":"Only a hero without a master finds this.","req_start":"wanderer"},
{"id":"w_bearhide","sort":686,"kind":"notable","name":"Bearhide","branch":"Bearhide","x":256,"y":-1285,"fx":{"hp_pct":0.06,"def_pct":0.06},"tags":["Life","Armor"],"ring_fx":{"hp_pct":0.03,"def_pct":0.03},"flavor":"Warden and druid both learned from the bear.","ring_n":6},
{"id":"w_bearhide_1","sort":687,"kind":"minor","name":"Life","branch":"Bearhide","x":270,"y":-1355,"links":["w_bearhide_6","w_bearhide"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_bearhide"},
{"id":"w_bearhide_2","sort":688,"kind":"minor","name":"Armor","branch":"Bearhide","x":324,"y":-1308,"links":["w_bearhide_1","w_false_face_4"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_bearhide"},
{"id":"w_sigil_bulwark","sort":689,"kind":"sigil","name":"Bulwark Sigil","branch":"Bearhide","x":310,"y":-1237,"links":["w_bearhide_2"],"fx":{"hp_pct":0.04},"tags":["Life"],"rule":"Unlocks the Bulwark Sigil for your skills (Melee, Block or Armor skills): The skill also shields you for 8% of your max health.","sigil":"bulwark","ring":"w_bearhide"},
{"id":"w_bearhide_4","sort":690,"kind":"minor","name":"Armor","branch":"Bearhide","x":242,"y":-1214,"links":["w_sigil_bulwark","w_bearhide"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_bearhide"},
{"id":"w_bearhide_5","sort":691,"kind":"minor","name":"Life","branch":"Bearhide","x":187,"y":-1262,"links":["w_bearhide_4"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_bearhide"},
{"id":"w_bearhide_6","sort":692,"kind":"minor","name":"Armor","branch":"Bearhide","x":201,"y":-1332,"links":["w_bearhide_5","w_hold_the_gate_4"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_bearhide"},
{"id":"w_gate_0","sort":693,"kind":"gate","name":"Ash Gate","branch":"Gates","x":217,"y":-1089,"links":["w_bearhide_4","w_iron_hide_2","w_stolen_hide_5"],"req_level":15,"flavor":"Two stones that remember each other.","gate":"w_gate_4"},
{"id":"w_grow_old_scars","sort":694,"kind":"grow","name":"Old Scars","branch":"Growing","x":312,"y":-1569,"links":["w_bearhide_1"],"req_level":12,"fx":{"hp_pct":0.1},"flavor":"Every one of them has a story, and you are in all of them.","grow":{"deed":"blows","goal":400,"steps":8}},
{"id":"w_key_iron_oath","sort":695,"kind":"keystone","name":"Iron Oath","branch":"Keystone","x":360,"y":-1810,"links":["w_p127"],"req_level":20,"fx":{"block":0.2,"dodge":-1,"def_pct":0.25},"flavor":"You stop stepping aside. You never needed to.","rule":"Every skill you use also shields you for 6% of your max health. You can never dodge.","rule_key":"iron_oath"},
{"id":"w_p127","sort":696,"kind":"travel","name":"Agility","branch":"Travel","x":342,"y":-1688,"links":["w_grow_old_scars"],"fx":{"a_agi":4}},
{"id":"w_beast_masks","sort":697,"kind":"notable","name":"Beast Masks","branch":"Beast Masks","x":728,"y":-1089,"fx":{"melee_pct":0.06,"hp_pct":0.05},"tags":["Melee","Life"],"ring_fx":{"melee_pct":0.03,"hp_pct":0.025},"flavor":"Wear the bear, and the bear wears you.","ring_n":6},
{"id":"w_beast_masks_1","sort":698,"kind":"minor","name":"Melee","branch":"Beast Masks","x":768,"y":-1149,"links":["w_beast_masks_6","w_beast_masks"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_beast_masks"},
{"id":"w_beast_masks_2","sort":699,"kind":"minor","name":"Life","branch":"Beast Masks","x":800,"y":-1085,"links":["w_beast_masks_1","w_bark_skin_4"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_beast_masks"},
{"id":"w_beast_masks_3","sort":700,"kind":"minor","name":"Melee","branch":"Beast Masks","x":760,"y":-1025,"links":["w_beast_masks_2"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_beast_masks"},
{"id":"w_beast_masks_4","sort":701,"kind":"minor","name":"Life","branch":"Beast Masks","x":688,"y":-1029,"links":["w_beast_masks_3","w_beast_masks"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_beast_masks"},
{"id":"w_beast_masks_5","sort":702,"kind":"minor","name":"Melee","branch":"Beast Masks","x":656,"y":-1094,"links":["w_beast_masks_4"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_beast_masks"},
{"id":"w_beast_masks_6","sort":703,"kind":"minor","name":"Life","branch":"Beast Masks","x":696,"y":-1154,"links":["w_beast_masks_5","w_quick_study_4"],"fx":{"hp_pct":0.04},"tags":["Life"],"ring":"w_beast_masks"},
{"id":"w_fork_opener","sort":704,"kind":"fork","name":"Opener","branch":"Opener or Closer","x":588,"y":-923,"links":["w_beast_masks_4","w_stolen_hide_2","w_green_mend_5"],"req_level":10,"fx":{"hi:dmg":0.15},"flavor":"Hit them while they are still smiling.","fork":"opener_or_closer"},
{"id":"w_fork_closer","sort":705,"kind":"fork","name":"Closer","branch":"Opener or Closer","x":646,"y":-923,"links":["w_beast_masks_4","w_stolen_hide_2","w_green_mend_5"],"req_level":10,"fx":{"lo:dmg":0.2},"flavor":"You never leave a job half done.","fork":"opener_or_closer"},
{"id":"w_curse_glass_oath","sort":706,"kind":"curse","name":"Glass Oath","branch":"Cursed","x":889,"y":-1330,"links":["w_beast_masks_1"],"req_level":18,"fx":{"any:dmg":0.18,"any:taken":0.12},"flavor":"You promised to shine. You did not promise to last."},
{"id":"w_key_stone_vow","sort":707,"kind":"keystone","name":"Stone Vow","branch":"Keystone","x":1025,"y":-1534,"links":["w_p128"],"req_level":20,"fx":{"start:shield":0.12,"shield:taken":-0.3,"any:dmg":-0.08},"flavor":"You will not move first, and you will not move at all."},
{"id":"w_p128","sort":708,"kind":"travel","name":"Intellect","branch":"Travel","x":962,"y":-1429,"links":["w_curse_glass_oath"],"fx":{"a_int":4}},
{"id":"w_green_shade","sort":709,"kind":"notable","name":"Green Shade","branch":"Green Shade","x":1089,"y":-728,"fx":{"regen":0.002,"dodge":0.02},"tags":["Recovery","Dodge"],"ring_fx":{"regen":0.001,"dodge":0.01},"flavor":"Out of the light, out of the arrow.","ring_n":6},
{"id":"w_green_shade_1","sort":710,"kind":"minor","name":"Recovery","branch":"Green Shade","x":1149,"y":-768,"links":["w_green_shade_6","w_green_shade"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_green_shade"},
{"id":"w_green_shade_2","sort":711,"kind":"minor","name":"Dodge","branch":"Green Shade","x":1154,"y":-696,"links":["w_green_shade_1","w_noon_blade_4"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_green_shade"},
{"id":"w_green_shade_3","sort":712,"kind":"minor","name":"Recovery","branch":"Green Shade","x":1094,"y":-656,"links":["w_green_shade_2"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_green_shade"},
{"id":"w_green_shade_4","sort":713,"kind":"minor","name":"Dodge","branch":"Green Shade","x":1029,"y":-688,"links":["w_green_shade_3","w_green_shade"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_green_shade"},
{"id":"w_green_shade_5","sort":714,"kind":"minor","name":"Recovery","branch":"Green Shade","x":1025,"y":-760,"links":["w_green_shade_4"],"fx":{"regen":0.002},"tags":["Recovery"],"ring":"w_green_shade"},
{"id":"w_green_shade_6","sort":715,"kind":"minor","name":"Dodge","branch":"Green Shade","x":1085,"y":-800,"links":["w_green_shade_5","w_storm_root_4"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_green_shade"},
{"id":"w_gate_1","sort":716,"kind":"gate","name":"Moss Gate","branch":"Gates","x":923,"y":-617,"links":["w_green_shade_4","w_green_mend_2","w_two_hearts_5"],"req_level":15,"flavor":"Two stones that remember each other.","gate":"w_gate_5"},
{"id":"w_combo_quick_wits","sort":717,"kind":"combo","name":"Quick Wits","branch":"Combo and answer","x":1330,"y":-889,"links":["w_green_shade_1"],"req_level":12,"fx":{"combo:mana":0.05},"flavor":"The next idea is already on its way."},
{"id":"w_key_blight_bloom","sort":718,"kind":"keystone","name":"Blight Bloom","branch":"Keystone","x":1534,"y":-1025,"links":["w_p129"],"req_level":20,"fx":{"hp_pct":-0.08,"dmg_poison":0.3},"flavor":"You carry the rot inside you now.","rule":"All the damage you deal is poison damage, whatever its source.","rule_key":"blight_bloom"},
{"id":"w_p129","sort":719,"kind":"travel","name":"Strength","branch":"Travel","x":1436,"y":-952,"links":["w_combo_quick_wits"],"fx":{"a_str":4}},
{"id":"w_cycle_of_rot","sort":720,"kind":"notable","name":"Cycle of Rot","branch":"Cycle of Rot","x":1285,"y":-256,"fx":{"dmg_poison":0.06,"summon_dmg":0.06},"tags":["Poison","Summon"],"ring_fx":{"dmg_poison":0.03,"summon_dmg":0.03},"flavor":"What rots feeds what grows. What grows dies.","ring_n":6},
{"id":"w_cycle_of_rot_1","sort":721,"kind":"minor","name":"Poison","branch":"Cycle of Rot","x":1355,"y":-270,"links":["w_cycle_of_rot_6","w_cycle_of_rot"],"fx":{"dmg_poison":0.05},"tags":["Poison"],"ring":"w_cycle_of_rot"},
{"id":"w_cycle_of_rot_2","sort":722,"kind":"minor","name":"Summon","branch":"Cycle of Rot","x":1332,"y":-201,"links":["w_cycle_of_rot_1","w_blood_rite_4"],"fx":{"summon_dmg":0.06},"tags":["Summon"],"ring":"w_cycle_of_rot"},
{"id":"w_sigil_hex","sort":723,"kind":"sigil","name":"Hex Sigil","branch":"Cycle of Rot","x":1262,"y":-187,"links":["w_cycle_of_rot_2"],"fx":{"dmg_poison":0.05},"tags":["Poison"],"rule":"Unlocks the Hex Sigil for your skills (Shadow or Spell damage skills): The skill weakens the foe by 10% for 2 turns; if it already weakens, that lasts 2 turns longer.","sigil":"hex","ring":"w_cycle_of_rot"},
{"id":"w_cycle_of_rot_4","sort":724,"kind":"minor","name":"Summon","branch":"Cycle of Rot","x":1214,"y":-242,"links":["w_sigil_hex","w_cycle_of_rot"],"fx":{"summon_dmg":0.06},"tags":["Summon"],"ring":"w_cycle_of_rot"},
{"id":"w_cycle_of_rot_5","sort":725,"kind":"minor","name":"Poison","branch":"Cycle of Rot","x":1237,"y":-310,"links":["w_cycle_of_rot_4"],"fx":{"dmg_poison":0.05},"tags":["Poison"],"ring":"w_cycle_of_rot"},
{"id":"w_cycle_of_rot_6","sort":726,"kind":"minor","name":"Summon","branch":"Cycle of Rot","x":1308,"y":-324,"links":["w_cycle_of_rot_5","w_long_shadow_4"],"fx":{"summon_dmg":0.06},"tags":["Summon"],"ring":"w_cycle_of_rot"},
{"id":"w_fork_child_of_night","sort":727,"kind":"fork","name":"Child of Night","branch":"Night or Day","x":1060,"y":-217,"links":["w_cycle_of_rot_4","w_two_hearts_2","w_reapers_edge_5"],"req_level":10,"fx":{"night:dmg":0.12},"flavor":"The dark was always kinder to you.","fork":"night_or_day"},
{"id":"w_fork_child_of_day","sort":728,"kind":"fork","name":"Child of Day","branch":"Night or Day","x":1118,"y":-217,"links":["w_cycle_of_rot_4","w_two_hearts_2","w_reapers_edge_5"],"req_level":10,"fx":{"day:taken":-0.1},"flavor":"Nothing bad happens at noon.","fork":"night_or_day"},
{"id":"w_curse_moon_debt","sort":729,"kind":"curse","name":"Moon Debt","branch":"Cursed","x":1569,"y":-312,"links":["w_cycle_of_rot_1"],"req_level":18,"fx":{"night:dmg":0.25,"day:dmg":-0.1},"flavor":"She lends by night and collects by day."},
{"id":"w_key_twin_fates","sort":730,"kind":"keystone","name":"Twin Fates","branch":"Keystone","x":1810,"y":-360,"links":["w_p130"],"req_level":20,"fx":{"night:dmg":0.35,"day:taken":-0.25,"day:dmg":-0.1},"flavor":"One of you wins, whatever the hour."},
{"id":"w_p130","sort":731,"kind":"travel","name":"Intellect","branch":"Travel","x":1691,"y":-330,"links":["w_curse_moon_debt"],"fx":{"a_int":4}},
{"id":"w_bone_clockwork","sort":732,"kind":"notable","name":"Bone Clockwork","branch":"Bone Clockwork","x":1285,"y":256,"fx":{"summon_dmg":0.06,"summon_hp":0.06,"def_pct":0.04},"tags":["Summon","Armor"],"ring_fx":{"summon_dmg":0.03,"summon_hp":0.03,"def_pct":0.02},"flavor":"It ticks when it walks.","ring_n":6},
{"id":"w_bone_clockwork_1","sort":733,"kind":"minor","name":"Summon","branch":"Bone Clockwork","x":1355,"y":270,"links":["w_bone_clockwork_6","w_bone_clockwork"],"fx":{"summon_dmg":0.06},"tags":["Summon"],"ring":"w_bone_clockwork"},
{"id":"w_bone_clockwork_2","sort":734,"kind":"minor","name":"Armor","branch":"Bone Clockwork","x":1308,"y":324,"links":["w_bone_clockwork_1","w_black_powder_4"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_bone_clockwork"},
{"id":"w_bone_clockwork_3","sort":735,"kind":"minor","name":"Summon","branch":"Bone Clockwork","x":1237,"y":310,"links":["w_bone_clockwork_2"],"fx":{"summon_dmg":0.06},"tags":["Summon"],"ring":"w_bone_clockwork"},
{"id":"w_bone_clockwork_4","sort":736,"kind":"minor","name":"Armor","branch":"Bone Clockwork","x":1214,"y":242,"links":["w_bone_clockwork_3","w_bone_clockwork"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_bone_clockwork"},
{"id":"w_bone_clockwork_5","sort":737,"kind":"minor","name":"Summon","branch":"Bone Clockwork","x":1262,"y":187,"links":["w_bone_clockwork_4"],"fx":{"summon_dmg":0.06},"tags":["Summon"],"ring":"w_bone_clockwork"},
{"id":"w_bone_clockwork_6","sort":738,"kind":"minor","name":"Armor","branch":"Bone Clockwork","x":1332,"y":201,"links":["w_bone_clockwork_5","w_rot_and_ruin_4"],"fx":{"def_pct":0.06},"tags":["Armor"],"ring":"w_bone_clockwork"},
{"id":"w_gate_2","sort":739,"kind":"gate","name":"Moon Gate","branch":"Gates","x":1089,"y":217,"links":["w_bone_clockwork_4","w_reapers_edge_2","w_spare_parts_5"],"req_level":15,"flavor":"Two stones that remember each other.","gate":"w_gate_6"},
{"id":"w_grow_night_walker","sort":740,"kind":"grow","name":"Night Walker","branch":"Growing","x":1569,"y":312,"links":["w_bone_clockwork_1"],"req_level":12,"fx":{"night:dmg":0.12},"flavor":"The road knows your step in the dark.","grow":{"deed":"night","goal":60,"steps":6}},
{"id":"w_key_blood_price","sort":741,"kind":"keystone","name":"Blood Price","branch":"Keystone","x":1810,"y":360,"links":["w_p131"],"req_level":20,"fx":{"hp_pct":-0.05,"lifesteal":0.04,"spell_pct":0.25},"flavor":"Every spell is paid in red.","rule":"Your skills cost no mana. Each one costs 5% of your max health instead (never your last point).","rule_key":"blood_price"},
{"id":"w_p131","sort":742,"kind":"travel","name":"Dexterity","branch":"Travel","x":1688,"y":342,"links":["w_grow_night_walker"],"fx":{"a_dex":4}},
{"id":"w_hexcraft","sort":743,"kind":"notable","name":"Hexcraft","branch":"Hexcraft","x":1089,"y":728,"fx":{"weaken":0.05,"dmg_shadow":0.06},"tags":["Shadow","Spell"],"ring_fx":{"weaken":0.025,"dmg_shadow":0.03},"flavor":"Curses whispered in two old tongues.","ring_n":6},
{"id":"w_hexcraft_1","sort":744,"kind":"minor","name":"Shadow","branch":"Hexcraft","x":1149,"y":768,"links":["w_hexcraft_6","w_hexcraft"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_hexcraft"},
{"id":"w_hexcraft_2","sort":745,"kind":"minor","name":"Spell","branch":"Hexcraft","x":1085,"y":800,"links":["w_hexcraft_1","w_frost_script_4"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_hexcraft"},
{"id":"w_sigil_chorus","sort":746,"kind":"sigil","name":"Chorus Sigil","branch":"Hexcraft","x":1025,"y":760,"links":["w_hexcraft_2"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"rule":"Unlocks the Chorus Sigil for your skills (Song, buff, healing or shield skills): Its healing, shields and buffs reach your whole party, and buffs last 1 turn longer.","sigil":"chorus","ring":"w_hexcraft"},
{"id":"w_hexcraft_4","sort":747,"kind":"minor","name":"Spell","branch":"Hexcraft","x":1029,"y":688,"links":["w_sigil_chorus","w_hexcraft"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_hexcraft"},
{"id":"w_hexcraft_5","sort":748,"kind":"minor","name":"Shadow","branch":"Hexcraft","x":1094,"y":656,"links":["w_hexcraft_4"],"fx":{"dmg_shadow":0.05},"tags":["Shadow"],"ring":"w_hexcraft"},
{"id":"w_hexcraft_6","sort":749,"kind":"minor","name":"Spell","branch":"Hexcraft","x":1154,"y":696,"links":["w_hexcraft_5","w_pressure_valve_4"],"fx":{"spell_pct":0.04},"tags":["Spell"],"ring":"w_hexcraft"},
{"id":"w_fork_long_shadow_play","sort":750,"kind":"fork","name":"Long Shadow Play","branch":"Long or Loud","x":894,"y":617,"links":["w_hexcraft_4","w_spare_parts_2","w_deep_well_5"],"req_level":10,"fx":{"state:turns":1},"flavor":"Let it burn a little longer.","fork":"long_or_loud"},
{"id":"w_fork_loud_finish","sort":751,"kind":"fork","name":"Loud Finish","branch":"Long or Loud","x":952,"y":617,"links":["w_hexcraft_4","w_spare_parts_2","w_deep_well_5"],"req_level":10,"fx":{"combo:dmg":0.15},"flavor":"If you end it, end it loudly.","fork":"long_or_loud"},
{"id":"w_combo_second_guard","sort":752,"kind":"combo","name":"Second Guard","branch":"Combo and answer","x":1330,"y":889,"links":["w_hexcraft_1"],"req_level":24,"fx":{"ans:two":1},"flavor":"One hand answers. The other was waiting too."},
{"id":"w_key_overpressure","sort":753,"kind":"keystone","name":"Overpressure","branch":"Keystone","x":1534,"y":1025,"links":["w_p132"],"req_level":20,"fx":{"combo:dmg":0.5,"plain:dmg":-0.35},"flavor":"Hold it. Hold it. Now."},
{"id":"w_p132","sort":754,"kind":"travel","name":"Intellect","branch":"Travel","x":1429,"y":962,"links":["w_combo_second_guard"],"fx":{"a_int":4}},
{"id":"w_written_stars","sort":755,"kind":"notable","name":"Written Stars","branch":"Written Stars","x":728,"y":1089,"fx":{"dmg_arcane":0.06,"crit":0.02},"tags":["Arcane","Crit"],"ring_fx":{"dmg_arcane":0.03,"crit":0.01},"flavor":"Read them slowly. They are long dead.","ring_n":6},
{"id":"w_written_stars_1","sort":756,"kind":"minor","name":"Arcane","branch":"Written Stars","x":768,"y":1149,"links":["w_written_stars_6","w_written_stars"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_written_stars"},
{"id":"w_written_stars_2","sort":757,"kind":"minor","name":"Crit","branch":"Written Stars","x":696,"y":1154,"links":["w_written_stars_1","w_fair_omen_4"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_written_stars"},
{"id":"w_written_stars_3","sort":758,"kind":"minor","name":"Arcane","branch":"Written Stars","x":656,"y":1094,"links":["w_written_stars_2"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_written_stars"},
{"id":"w_written_stars_4","sort":759,"kind":"minor","name":"Crit","branch":"Written Stars","x":688,"y":1029,"links":["w_written_stars_3","w_written_stars"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_written_stars"},
{"id":"w_written_stars_5","sort":760,"kind":"minor","name":"Arcane","branch":"Written Stars","x":760,"y":1025,"links":["w_written_stars_4"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_written_stars"},
{"id":"w_written_stars_6","sort":761,"kind":"minor","name":"Crit","branch":"Written Stars","x":800,"y":1085,"links":["w_written_stars_5","w_arc_lightning_4"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_written_stars"},
{"id":"w_gate_3","sort":762,"kind":"gate","name":"Rune Gate","branch":"Gates","x":617,"y":923,"links":["w_written_stars_4","w_deep_well_2","w_third_eye_5"],"req_level":15,"flavor":"Two stones that remember each other.","gate":"w_gate_7"},
{"id":"w_grow_hundred_echoes","sort":763,"kind":"grow","name":"Hundred Echoes","branch":"Growing","x":889,"y":1330,"links":["w_written_stars_1"],"req_level":12,"fx":{"combo:dmg":0.14},"flavor":"The hundredth sounds nothing like the first.","grow":{"deed":"combos","goal":100,"steps":10}},
{"id":"w_key_glass_lantern","sort":764,"kind":"keystone","name":"Glass Lantern","branch":"Keystone","x":1025,"y":1534,"links":["w_p133"],"req_level":20,"fx":{"hp_pct":-0.3,"spell_pct":0.15},"flavor":"The brightest flame, the thinnest glass.","rule":"Your spells always land a critical hit.","rule_key":"glass_lantern"},
{"id":"w_p133","sort":765,"kind":"travel","name":"Spirit","branch":"Travel","x":952,"y":1436,"links":["w_grow_hundred_echoes"],"fx":{"a_spi":4}},
{"id":"w_runed_ward","sort":766,"kind":"notable","name":"Runed Ward","branch":"Runed Ward","x":256,"y":1285,"fx":{"res_all":0.05,"dmg_arcane":0.06},"tags":["Resist","Arcane"],"ring_fx":{"res_all":0.025,"dmg_arcane":0.03},"flavor":"Chapel runes over a mage's door.","ring_n":6},
{"id":"w_runed_ward_1","sort":767,"kind":"minor","name":"Resist","branch":"Runed Ward","x":270,"y":1355,"links":["w_runed_ward_6","w_runed_ward"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_runed_ward"},
{"id":"w_runed_ward_2","sort":768,"kind":"minor","name":"Arcane","branch":"Runed Ward","x":201,"y":1332,"links":["w_runed_ward_1","w_holy_wrath_4"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_runed_ward"},
{"id":"w_sigil_swift","sort":769,"kind":"sigil","name":"Swift Sigil","branch":"Runed Ward","x":187,"y":1262,"links":["w_runed_ward_2"],"fx":{"res_all":0.03},"tags":["Resist"],"rule":"Unlocks the Swift Sigil for your skills (Any skill with a cooldown of 2 or more): Cooldown 1 turn shorter, power 15% lower.","sigil":"swift","ring":"w_runed_ward"},
{"id":"w_runed_ward_4","sort":770,"kind":"minor","name":"Arcane","branch":"Runed Ward","x":242,"y":1214,"links":["w_sigil_swift","w_runed_ward"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_runed_ward"},
{"id":"w_runed_ward_5","sort":771,"kind":"minor","name":"Resist","branch":"Runed Ward","x":310,"y":1237,"links":["w_runed_ward_4"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_runed_ward"},
{"id":"w_runed_ward_6","sort":772,"kind":"minor","name":"Arcane","branch":"Runed Ward","x":324,"y":1308,"links":["w_runed_ward_5","w_ill_omen_4"],"fx":{"dmg_arcane":0.05},"tags":["Arcane"],"ring":"w_runed_ward"},
{"id":"w_fork_ready_shield","sort":773,"kind":"fork","name":"Ready Shield","branch":"Shield or Spur","x":188,"y":1089,"links":["w_runed_ward_4","w_p134","w_shepherds_ward_5"],"req_level":10,"fx":{"ans:rest":1},"flavor":"Up again before the echo dies.","fork":"shield_or_spur"},
{"id":"w_fork_sharp_spur","sort":774,"kind":"fork","name":"Sharp Spur","branch":"Shield or Spur","x":246,"y":1089,"links":["w_runed_ward_4","w_p134","w_shepherds_ward_5"],"req_level":10,"fx":{"ans:pow":0.35},"flavor":"They will think twice. They will not get a third.","fork":"shield_or_spur"},
{"id":"w_p134","sort":775,"kind":"travel","name":"Intellect","branch":"Travel","x":254,"y":1027,"links":["w_third_eye_2"],"fx":{"a_int":4}},
{"id":"w_curse_blood_pact","sort":776,"kind":"curse","name":"Blood Pact","branch":"Cursed","x":312,"y":1569,"links":["w_runed_ward_1"],"req_level":18,"fx":{"spell_pct":0.24,"skill:hp":0.02},"flavor":"The ink is warm. It is always warm."},
{"id":"w_key_loaded_dice","sort":777,"kind":"keystone","name":"Loaded Dice","branch":"Keystone","x":360,"y":1810,"links":["w_p135"],"req_level":20,"fx":{"crit":0.3,"crit_dmg":-0.4},"flavor":"They always land well. They never land big."},
{"id":"w_p135","sort":778,"kind":"travel","name":"Spirit","branch":"Travel","x":330,"y":1691,"links":["w_curse_blood_pact"],"fx":{"a_spi":4}},
{"id":"w_evening_bell","sort":779,"kind":"notable","name":"Evening Bell","branch":"Evening Bell","x":-256,"y":1285,"fx":{"heal_power":0.06,"res_all":0.04},"tags":["Party","Resist"],"ring_fx":{"heal_power":0.03,"res_all":0.02},"flavor":"It rings for whoever is still outside.","ring_n":6},
{"id":"w_evening_bell_1","sort":780,"kind":"minor","name":"Party","branch":"Evening Bell","x":-270,"y":1355,"links":["w_evening_bell_6","w_evening_bell"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_evening_bell"},
{"id":"w_evening_bell_2","sort":781,"kind":"minor","name":"Resist","branch":"Evening Bell","x":-324,"y":1308,"links":["w_evening_bell_1","w_borrowed_time_4"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_evening_bell"},
{"id":"w_evening_bell_3","sort":782,"kind":"minor","name":"Party","branch":"Evening Bell","x":-310,"y":1237,"links":["w_evening_bell_2"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_evening_bell"},
{"id":"w_evening_bell_4","sort":783,"kind":"minor","name":"Resist","branch":"Evening Bell","x":-242,"y":1214,"links":["w_evening_bell_3","w_evening_bell"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_evening_bell"},
{"id":"w_evening_bell_5","sort":784,"kind":"minor","name":"Party","branch":"Evening Bell","x":-187,"y":1262,"links":["w_evening_bell_4"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_evening_bell"},
{"id":"w_evening_bell_6","sort":785,"kind":"minor","name":"Resist","branch":"Evening Bell","x":-201,"y":1332,"links":["w_evening_bell_5","w_shadow_rites_4"],"fx":{"res_all":0.03},"tags":["Resist"],"ring":"w_evening_bell"},
{"id":"w_gate_4","sort":786,"kind":"gate","name":"Ash Gate","branch":"Gates","x":-217,"y":1089,"links":["w_evening_bell_4","w_shepherds_ward_2","w_slow_hour_5","w_gate_0"],"req_level":15,"flavor":"Two stones that remember each other.","gate":"w_gate_0"},
{"id":"w_combo_second_spark","sort":787,"kind":"combo","name":"Second Spark","branch":"Combo and answer","x":-312,"y":1569,"links":["w_evening_bell_1"],"req_level":20,"fx":{"combo:keep":1},"flavor":"The first fire of the day never goes out at once."},
{"id":"w_key_one_voice","sort":788,"kind":"keystone","name":"One Voice","branch":"Keystone","x":-360,"y":1810,"links":["w_p136"],"req_level":20,"fx":{"heal_power":0.25},"flavor":"Sing alone, and sing louder than a choir.","rule":"Your healing, shield and buff skills reach your whole party and their buffs last 2 turns longer. Your damage skills deal 25% less.","rule_key":"one_voice"},
{"id":"w_p136","sort":789,"kind":"travel","name":"Spirit","branch":"Travel","x":-342,"y":1688,"links":["w_combo_second_spark"],"fx":{"a_spi":4}},
{"id":"w_hymn_and_choir","sort":790,"kind":"notable","name":"Hymn and Choir","branch":"Hymn and Choir","x":-728,"y":1089,"fx":{"ally_dmg":0.05,"heal_power":0.08},"tags":["Song","Party"],"ring_fx":{"ally_dmg":0.025,"heal_power":0.04},"flavor":"Hymns and tavern songs share more notes than priests admit.","ring_n":6},
{"id":"w_hymn_and_choir_1","sort":791,"kind":"minor","name":"Song","branch":"Hymn and Choir","x":-768,"y":1149,"links":["w_hymn_and_choir_6","w_hymn_and_choir"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_hymn_and_choir"},
{"id":"w_hymn_and_choir_2","sort":792,"kind":"minor","name":"Party","branch":"Hymn and Choir","x":-800,"y":1085,"links":["w_hymn_and_choir_1","w_crescendo_4"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_hymn_and_choir"},
{"id":"w_sigil_stone","sort":793,"kind":"sigil","name":"Brand of Stone","branch":"Hymn and Choir","x":-760,"y":1025,"links":["w_hymn_and_choir_2"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"rule":"Unlocks the Brand of Stone for your skills (Damage skills): The skill deals physical damage instead of its own type.","sigil":"stone","ring":"w_hymn_and_choir"},
{"id":"w_hymn_and_choir_4","sort":794,"kind":"minor","name":"Party","branch":"Hymn and Choir","x":-688,"y":1029,"links":["w_sigil_stone","w_hymn_and_choir"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_hymn_and_choir"},
{"id":"w_hymn_and_choir_5","sort":795,"kind":"minor","name":"Song","branch":"Hymn and Choir","x":-656,"y":1094,"links":["w_hymn_and_choir_4"],"fx":{"skill_pct":0.03,"heal_power":0.03},"tags":["Song"],"ring":"w_hymn_and_choir"},
{"id":"w_hymn_and_choir_6","sort":796,"kind":"minor","name":"Party","branch":"Hymn and Choir","x":-696,"y":1154,"links":["w_hymn_and_choir_5","w_sandstorm_4"],"fx":{"heal_power":0.04},"tags":["Party"],"ring":"w_hymn_and_choir"},
{"id":"w_fork_lone_hunter","sort":797,"kind":"fork","name":"Lone Hunter","branch":"Lone or Pack","x":-646,"y":923,"links":["w_hymn_and_choir_4","w_p137","w_tavern_tales_5"],"req_level":10,"fx":{"solo:dmg":0.1},"flavor":"Nobody to wait for, nobody to bury.","fork":"lone_or_pack"},
{"id":"w_fork_pack_hunter","sort":798,"kind":"fork","name":"Pack Hunter","branch":"Lone or Pack","x":-588,"y":923,"links":["w_hymn_and_choir_4","w_p137","w_tavern_tales_5"],"req_level":10,"fx":{"ally:dmg":0.05},"flavor":"Everything is easier with teeth on both sides.","fork":"lone_or_pack"},
{"id":"w_p137","sort":799,"kind":"travel","name":"Resolve","branch":"Travel","x":-552,"y":916,"links":["w_slow_hour_2"],"fx":{"a_res":4}},
{"id":"w_grow_giant_slayer","sort":800,"kind":"grow","name":"Giant Slayer","branch":"Growing","x":-889,"y":1330,"links":["w_hymn_and_choir_1"],"req_level":15,"fx":{"boss_pct":0.14},"flavor":"The bigger they are, the longer the song about it.","grow":{"deed":"boss","goal":40,"steps":8}},
{"id":"w_key_last_hour","sort":801,"kind":"keystone","name":"Last Hour","branch":"Keystone","x":-1025,"y":1534,"links":["w_p138"],"req_level":20,"fx":{"late:dmg":0.65,"early:dmg":-0.25},"flavor":"Let them tire. Then let them learn."},
{"id":"w_p138","sort":802,"kind":"travel","name":"Dexterity","branch":"Travel","x":-962,"y":1429,"links":["w_grow_giant_slayer"],"fx":{"a_dex":4}},
{"id":"w_old_rope","sort":803,"kind":"notable","name":"Old Rope","branch":"Old Rope","x":-1089,"y":728,"fx":{"crit":0.02,"loot_pct":0.05},"tags":["Crit","Wealth"],"ring_fx":{"crit":0.01,"loot_pct":0.025},"flavor":"Every trick begins with an old rope.","ring_n":6},
{"id":"w_old_rope_1","sort":804,"kind":"minor","name":"Crit","branch":"Old Rope","x":-1149,"y":768,"links":["w_old_rope_6","w_old_rope"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_old_rope"},
{"id":"w_old_rope_2","sort":805,"kind":"minor","name":"Wealth","branch":"Old Rope","x":-1154,"y":696,"links":["w_old_rope_1"],"fx":{"loot_pct":0.03},"tags":["Wealth"],"ring":"w_old_rope"},
{"id":"w_old_rope_3","sort":806,"kind":"minor","name":"Crit","branch":"Old Rope","x":-1094,"y":656,"links":["w_old_rope_2","w_wild_hollow_7"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_old_rope"},
{"id":"w_old_rope_4","sort":807,"kind":"minor","name":"Wealth","branch":"Old Rope","x":-1029,"y":688,"links":["w_old_rope_3","w_old_rope"],"fx":{"gold_pct":0.04},"tags":["Wealth"],"ring":"w_old_rope"},
{"id":"w_old_rope_5","sort":808,"kind":"minor","name":"Crit","branch":"Old Rope","x":-1025,"y":760,"links":["w_old_rope_4"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_old_rope"},
{"id":"w_old_rope_6","sort":809,"kind":"minor","name":"Wealth","branch":"Old Rope","x":-1085,"y":800,"links":["w_old_rope_5","w_dirty_tricks_4"],"fx":{"xp_pct":0.03},"tags":["Wealth"],"ring":"w_old_rope"},
{"id":"w_gate_5","sort":810,"kind":"gate","name":"Moss Gate","branch":"Gates","x":-923,"y":617,"links":["w_old_rope_4","w_tavern_tales_2","w_gate_1"],"req_level":15,"flavor":"Two stones that remember each other.","gate":"w_gate_1"},
{"id":"w_combo_marked_prey","sort":811,"kind":"combo","name":"Marked Prey","branch":"Combo and answer","x":-1330,"y":889,"links":["w_old_rope_1"],"req_level":15,"fx":{"start:mark":1},"flavor":"You chose it before it saw you."},
{"id":"w_key_thousand_cuts","sort":812,"kind":"keystone","name":"Thousand Cuts","branch":"Keystone","x":-1534,"y":1025,"links":["w_p139"],"req_level":20,"fx":{"crit":-1,"double_strike":0.15},"flavor":"Never the perfect blow. Just one more.","rule":"Your damage skills hit twice as many times, at 55% power each. You can never land a critical hit.","rule_key":"thousand_cuts"},
{"id":"w_p139","sort":813,"kind":"travel","name":"Agility","branch":"Travel","x":-1436,"y":952,"links":["w_combo_marked_prey"],"fx":{"a_agi":4}},
{"id":"w_quick_fingers","sort":814,"kind":"notable","name":"Quick Fingers","branch":"Quick Fingers","x":-1285,"y":256,"fx":{"crit":0.03,"ranged_pct":0.04},"tags":["Crit","Ranged"],"ring_fx":{"crit":0.015,"ranged_pct":0.02},"flavor":"A plucked string, a loosed arrow.","ring_n":6},
{"id":"w_quick_fingers_1","sort":815,"kind":"minor","name":"Crit","branch":"Quick Fingers","x":-1355,"y":270,"links":["w_quick_fingers_6","w_quick_fingers"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_quick_fingers"},
{"id":"w_quick_fingers_2","sort":816,"kind":"minor","name":"Ranged","branch":"Quick Fingers","x":-1332,"y":201,"links":["w_quick_fingers_1","w_venom_barbs_4"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_quick_fingers"},
{"id":"w_sigil_frost","sort":817,"kind":"sigil","name":"Brand of Frost","branch":"Quick Fingers","x":-1262,"y":187,"links":["w_quick_fingers_2"],"fx":{"crit":0.015},"tags":["Crit"],"rule":"Unlocks the Brand of Frost for your skills (Damage skills): The skill deals frost damage and chills the foe (10% weaker for 2 turns) if it does not weaken already.","sigil":"frost","ring":"w_quick_fingers"},
{"id":"w_quick_fingers_4","sort":818,"kind":"minor","name":"Ranged","branch":"Quick Fingers","x":-1214,"y":242,"links":["w_sigil_frost","w_quick_fingers"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_quick_fingers"},
{"id":"w_quick_fingers_5","sort":819,"kind":"minor","name":"Crit","branch":"Quick Fingers","x":-1237,"y":310,"links":["w_quick_fingers_4","w_wild_hollow_3"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_quick_fingers"},
{"id":"w_quick_fingers_6","sort":820,"kind":"minor","name":"Ranged","branch":"Quick Fingers","x":-1308,"y":324,"links":["w_quick_fingers_5"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_quick_fingers"},
{"id":"w_fork_heavy_purse","sort":821,"kind":"fork","name":"Heavy Purse","branch":"Coin or Luck","x":-1118,"y":217,"links":["w_quick_fingers_4","w_fleet_foot_5"],"req_level":10,"fx":{"gold_pct":0.18},"flavor":"It hits the table with a good sound.","fork":"coin_or_luck"},
{"id":"w_fork_lucky_find","sort":822,"kind":"fork","name":"Lucky Find","branch":"Coin or Luck","x":-1060,"y":217,"links":["w_quick_fingers_4","w_fleet_foot_5"],"req_level":10,"fx":{"loot_pct":0.12},"flavor":"You only looked under the leaves.","fork":"coin_or_luck"},
{"id":"w_curse_restless_grave","sort":823,"kind":"curse","name":"Restless Grave","branch":"Cursed","x":-1569,"y":312,"links":["w_quick_fingers_1"],"req_level":18,"fx":{"heal_power":-0.25,"kill:heal":0.1,"kill:mana":0.06},"flavor":"You buried it. It did not stay buried, and neither do you."},
{"id":"w_key_lost_road","sort":824,"kind":"keystone","name":"Lost Road","branch":"Keystone","x":-1810,"y":360,"links":["w_p140"],"req_level":20,"fx":{"gold_pct":0.3,"loot_pct":0.25,"xp_pct":0.1,"any:dmg":-0.12},"flavor":"The best things were never on the map."},
{"id":"w_p140","sort":825,"kind":"travel","name":"Dexterity","branch":"Travel","x":-1691,"y":330,"links":["w_curse_restless_grave"],"fx":{"a_dex":4}},
{"id":"w_hunters_word","sort":826,"kind":"notable","name":"Hunter's Word","branch":"Hunter's Word","x":-1285,"y":-256,"fx":{"ranged_pct":0.05,"block":0.03},"tags":["Ranged","Block"],"ring_fx":{"ranged_pct":0.025,"block":0.015},"flavor":"You never leave a wounded animal in the woods.","ring_n":6},
{"id":"w_hunters_word_1","sort":827,"kind":"minor","name":"Ranged","branch":"Hunter's Word","x":-1355,"y":-270,"links":["w_hunters_word_6","w_hunters_word"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_hunters_word"},
{"id":"w_hunters_word_2","sort":828,"kind":"minor","name":"Block","branch":"Hunter's Word","x":-1308,"y":-324,"links":["w_hunters_word_1","w_iron_word_4"],"fx":{"block":0.02},"tags":["Block"],"ring":"w_hunters_word"},
{"id":"w_hunters_word_3","sort":829,"kind":"minor","name":"Ranged","branch":"Hunter's Word","x":-1237,"y":-310,"links":["w_hunters_word_2"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_hunters_word"},
{"id":"w_hunters_word_4","sort":830,"kind":"minor","name":"Block","branch":"Hunter's Word","x":-1214,"y":-242,"links":["w_hunters_word_3","w_hunters_word"],"fx":{"block":0.02},"tags":["Block"],"ring":"w_hunters_word"},
{"id":"w_hunters_word_5","sort":831,"kind":"minor","name":"Ranged","branch":"Hunter's Word","x":-1262,"y":-187,"links":["w_hunters_word_4"],"fx":{"ranged_pct":0.04},"tags":["Ranged"],"ring":"w_hunters_word"},
{"id":"w_hunters_word_6","sort":832,"kind":"minor","name":"Block","branch":"Hunter's Word","x":-1332,"y":-201,"links":["w_hunters_word_5","w_hunters_pack_4"],"fx":{"block":0.02},"tags":["Block"],"ring":"w_hunters_word"},
{"id":"w_gate_6","sort":833,"kind":"gate","name":"Moon Gate","branch":"Gates","x":-1089,"y":-217,"links":["w_hunters_word_4","w_fleet_foot_2","w_first_vow_5","w_gate_2"],"req_level":15,"flavor":"Two stones that remember each other.","gate":"w_gate_2"},
{"id":"w_grow_long_road","sort":834,"kind":"grow","name":"Long Road","branch":"Growing","x":-1569,"y":-312,"links":["w_hunters_word_1"],"req_level":10,"fx":{"xp_pct":0.06,"hunt_speed":0.05,"gold_pct":0.06},"flavor":"A thousand miles, and the boots still fit.","grow":{"deed":"wins","goal":500,"steps":10}},
{"id":"w_key_last_ember","sort":835,"kind":"keystone","name":"Last Ember","branch":"Keystone","x":-1810,"y":-360,"links":["w_p141"],"req_level":20,"fx":{"regen":-0.01,"hp_pct":-0.15},"flavor":"Burn bright; you will not burn long.","rule":"While you are under 35% health, all your damage is doubled.","rule_key":"last_ember"},
{"id":"w_p141","sort":836,"kind":"travel","name":"Strength","branch":"Travel","x":-1688,"y":-342,"links":["w_grow_long_road"],"fx":{"a_str":4}},
{"id":"w_hunters_reflex","sort":837,"kind":"notable","name":"Hunter's Reflex","branch":"Hunter's Reflex","x":-1089,"y":-728,"fx":{"crit":0.02,"dodge":0.02},"tags":["Dodge","Crit"],"ring_fx":{"crit":0.01,"dodge":0.01},"flavor":"Step aside, and answer.","ring_n":6},
{"id":"w_hunters_reflex_1","sort":838,"kind":"minor","name":"Dodge","branch":"Hunter's Reflex","x":-1149,"y":-768,"links":["w_hunters_reflex_6","w_hunters_reflex"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_hunters_reflex"},
{"id":"w_hunters_reflex_2","sort":839,"kind":"minor","name":"Crit","branch":"Hunter's Reflex","x":-1085,"y":-800,"links":["w_hunters_reflex_1","w_still_mind_4"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_hunters_reflex"},
{"id":"w_sigil_storm","sort":840,"kind":"sigil","name":"Storm Sigil","branch":"Hunter's Reflex","x":-1025,"y":-760,"links":["w_hunters_reflex_2"],"fx":{"dodge":0.015},"tags":["Dodge"],"rule":"Unlocks the Storm Sigil for your skills (Damage skills): The skill deals lightning damage and stuns the foe, but its cooldown is 2 turns longer.","sigil":"storm","ring":"w_hunters_reflex"},
{"id":"w_hunters_reflex_4","sort":841,"kind":"minor","name":"Crit","branch":"Hunter's Reflex","x":-1029,"y":-688,"links":["w_sigil_storm","w_hunters_reflex"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_hunters_reflex"},
{"id":"w_hunters_reflex_5","sort":842,"kind":"minor","name":"Dodge","branch":"Hunter's Reflex","x":-1094,"y":-656,"links":["w_hunters_reflex_4"],"fx":{"dodge":0.015},"tags":["Dodge"],"ring":"w_hunters_reflex"},
{"id":"w_hunters_reflex_6","sort":843,"kind":"minor","name":"Crit","branch":"Hunter's Reflex","x":-1154,"y":-696,"links":["w_hunters_reflex_5","w_heavy_heart_4"],"fx":{"crit":0.015},"tags":["Crit"],"ring":"w_hunters_reflex"},
{"id":"w_fork_stone","sort":844,"kind":"fork","name":"Stone","branch":"Stone or Reed","x":-952,"y":-617,"links":["w_hunters_reflex_4","w_first_vow_2","w_p142"],"req_level":10,"fx":{"def_pct":0.14},"flavor":"The storm breaks on it.","fork":"stone_or_reed"},
{"id":"w_fork_reed","sort":845,"kind":"fork","name":"Reed","branch":"Stone or Reed","x":-894,"y":-617,"links":["w_hunters_reflex_4","w_first_vow_2","w_p142"],"req_level":10,"fx":{"dodge":0.045},"flavor":"The storm passes over it.","fork":"stone_or_reed"},
{"id":"w_p142","sort":846,"kind":"travel","name":"Dexterity","branch":"Travel","x":-862,"y":-640,"links":["w_iron_body_5"],"fx":{"a_dex":4}},
{"id":"w_curse_hollow_crown","sort":847,"kind":"curse","name":"Hollow Crown","branch":"Cursed","x":-1330,"y":-889,"links":["w_hunters_reflex_1"],"req_level":18,"fx":{"hp_pct":0.24,"heal_power":-0.4},"flavor":"It makes you bigger. There is just less of you inside."},
{"id":"w_key_held_breath","sort":848,"kind":"keystone","name":"Held Breath","branch":"Keystone","x":-1534,"y":-1025,"links":["w_p143"],"req_level":20,"fx":{"early:dmg":0.6,"any:taken":0.08},"flavor":"One breath in. Everything goes out with it."},
{"id":"w_p143","sort":849,"kind":"travel","name":"Agility","branch":"Travel","x":-1429,"y":-962,"links":["w_curse_hollow_crown"],"fx":{"a_agi":4}},
{"id":"w_drill_yard","sort":850,"kind":"notable","name":"Drill Yard","branch":"Drill Yard","x":-728,"y":-1089,"fx":{"melee_pct":0.06,"acc":0.03},"tags":["Melee","Physical"],"ring_fx":{"melee_pct":0.03,"acc":0.015},"flavor":"Again. Again. Again.","ring_n":6},
{"id":"w_drill_yard_1","sort":851,"kind":"minor","name":"Melee","branch":"Drill Yard","x":-768,"y":-1149,"links":["w_drill_yard_6","w_drill_yard"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_drill_yard"},
{"id":"w_drill_yard_2","sort":852,"kind":"minor","name":"Physical","branch":"Drill Yard","x":-696,"y":-1154,"links":["w_drill_yard_1","w_drilled_ranks_4"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_drill_yard"},
{"id":"w_drill_yard_3","sort":853,"kind":"minor","name":"Melee","branch":"Drill Yard","x":-656,"y":-1094,"links":["w_drill_yard_2"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_drill_yard"},
{"id":"w_drill_yard_4","sort":854,"kind":"minor","name":"Physical","branch":"Drill Yard","x":-688,"y":-1029,"links":["w_drill_yard_3","w_drill_yard"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_drill_yard"},
{"id":"w_drill_yard_5","sort":855,"kind":"minor","name":"Melee","branch":"Drill Yard","x":-760,"y":-1025,"links":["w_drill_yard_4"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_drill_yard"},
{"id":"w_drill_yard_6","sort":856,"kind":"minor","name":"Physical","branch":"Drill Yard","x":-800,"y":-1085,"links":["w_drill_yard_5","w_wind_step_4"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_drill_yard"},
{"id":"w_gate_7","sort":857,"kind":"gate","name":"Rune Gate","branch":"Gates","x":-617,"y":-923,"links":["w_drill_yard_4","w_iron_body_2","w_field_orders_5","w_gate_3"],"req_level":15,"flavor":"Two stones that remember each other.","gate":"w_gate_3"},
{"id":"w_combo_spoils_of_the_broken","sort":858,"kind":"combo","name":"Spoils of the Broken","branch":"Combo and answer","x":-889,"y":-1330,"links":["w_drill_yard_1"],"req_level":15,"fx":{"broke:heal":0.08,"broke:mana":0.08},"flavor":"When a stance falls, everything in its pockets falls too."},
{"id":"w_key_unbroken","sort":859,"kind":"keystone","name":"Unbroken","branch":"Keystone","x":-1025,"y":-1534,"links":["w_p144"],"req_level":20,"fx":{"dodge":-0.1,"hp_pct":0.08,"tenacity":1},"flavor":"Stunned? Not today. Not ever.","rule":"You shrug off stuns (+100% tenacity). Every skill's cooldown is 1 turn longer.","rule_key":"unbroken"},
{"id":"w_p144","sort":860,"kind":"travel","name":"Strength","branch":"Travel","x":-952,"y":-1436,"links":["w_combo_spoils_of_the_broken"],"fx":{"a_str":4}},
{"id":"w_brawler","sort":861,"kind":"notable","name":"Brawler","branch":"Brawler","x":-256,"y":-1285,"fx":{"boss_pct":0.04,"melee_pct":0.08},"tags":["Melee","Physical"],"ring_fx":{"boss_pct":0.02,"melee_pct":0.04},"flavor":"Tavern-floor fighting, monastery-polished.","ring_n":6},
{"id":"w_brawler_1","sort":862,"kind":"minor","name":"Melee","branch":"Brawler","x":-270,"y":-1355,"links":["w_brawler_6","w_brawler"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_brawler"},
{"id":"w_brawler_2","sort":863,"kind":"minor","name":"Physical","branch":"Brawler","x":-201,"y":-1332,"links":["w_brawler_1","w_shield_wall_5"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_brawler"},
{"id":"w_sigil_echo","sort":864,"kind":"sigil","name":"Echo Sigil","branch":"Brawler","x":-187,"y":-1262,"links":["w_brawler_2"],"fx":{"melee_pct":0.04},"tags":["Melee"],"rule":"Unlocks the Echo Sigil for your skills (Damage skills): The skill strikes one more time at 40% of a hit's power. Cooldown 1 turn longer.","sigil":"echo","ring":"w_brawler"},
{"id":"w_brawler_4","sort":865,"kind":"minor","name":"Physical","branch":"Brawler","x":-242,"y":-1214,"links":["w_sigil_echo","w_brawler"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_brawler"},
{"id":"w_brawler_5","sort":866,"kind":"minor","name":"Melee","branch":"Brawler","x":-310,"y":-1237,"links":["w_brawler_4"],"fx":{"melee_pct":0.04},"tags":["Melee"],"ring":"w_brawler"},
{"id":"w_brawler_6","sort":867,"kind":"minor","name":"Physical","branch":"Brawler","x":-324,"y":-1308,"links":["w_brawler_5","w_vanguard_4"],"fx":{"dmg_physical":0.05},"tags":["Physical"],"ring":"w_brawler"},
{"id":"w_fork_breaker","sort":868,"kind":"fork","name":"Breaker","branch":"Break or Bury","x":-246,"y":-1089,"links":["w_brawler_4","w_field_orders_2","w_p145"],"req_level":10,"fx":{"combo:crack":1},"flavor":"Every stance has a loose stone in it.","fork":"break_or_bury"},
{"id":"w_fork_gravedigger","sort":869,"kind":"fork","name":"Gravedigger","branch":"Break or Bury","x":-188,"y":-1089,"links":["w_brawler_4","w_field_orders_2","w_p145"],"req_level":10,"fx":{"broke:turns":1},"flavor":"They are down. See that they stay down.","fork":"break_or_bury"},
{"id":"w_p145","sort":870,"kind":"travel","name":"Vitality","branch":"Travel","x":-160,"y":-1052,"links":["w_iron_hide_5"],"fx":{"a_vit":4}},
{"id":"w_grow_shield_brother","sort":871,"kind":"grow","name":"Shield Brother","branch":"Growing","x":-312,"y":-1569,"links":["w_brawler_1"],"req_level":12,"fx":{"ally_dmg":0.1,"heal_power":0.08,"ally_hp":0.06},"flavor":"You have stopped counting who saved whom.","grow":{"deed":"party","goal":60,"steps":6}},
{"id":"w_titans_grip","sort":872,"kind":"keystone","name":"Titan's Grip","branch":"Keystone","x":-360,"y":-1810,"links":["w_p146"],"req_level":20,"fx":{"atk_pct":0.05},"tags":["Melee","Physical"],"flavor":"Two great blades, and the arms to swing both.","rule":"Titan's Grip: you can wield two two-handed weapons, one in each hand. Together they hit for (first + second) / 2 x 1.35, at 10% slower attacks.","rule_key":"titans_grip"},
{"id":"w_p146","sort":873,"kind":"travel","name":"Strength","branch":"Travel","x":-330,"y":-1691,"links":["w_grow_shield_brother"],"fx":{"a_str":4}},
{"id":"w_o_bastion_eternal","sort":874,"kind":"notable","name":"Bastion Eternal","branch":"Bastion Eternal","x":-168,"y":-2003,"req_level":50,"fx":{"block":0.06,"def_pct":0.2,"res_all":0.04},"tags":["Armor","Block"],"ring_fx":{"block":0.03,"def_pct":0.1,"res_all":0.02},"flavor":"Walls fall. You were never a wall.","ring_n":6},
{"id":"w_o_bastion_eternal_1","sort":875,"kind":"minor","name":"Armor","branch":"Bastion Eternal","x":-174,"y":-2075,"links":["w_o_bastion_eternal_6","w_o_bastion_eternal"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_bastion_eternal"},
{"id":"w_o_bastion_eternal_2","sort":876,"kind":"minor","name":"Block","branch":"Bastion Eternal","x":-109,"y":-2044,"links":["w_o_bastion_eternal_1"],"req_level":41,"fx":{"block":0.025},"tags":["Block"],"ring":"w_o_bastion_eternal"},
{"id":"w_o_bastion_eternal_3","sort":877,"kind":"minor","name":"Armor","branch":"Bastion Eternal","x":-103,"y":-1972,"links":["w_o_bastion_eternal_2"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_bastion_eternal"},
{"id":"w_o_bastion_eternal_4","sort":878,"kind":"minor","name":"Block","branch":"Bastion Eternal","x":-162,"y":-1931,"links":["w_o_bastion_eternal_3","w_o_bastion_eternal","w_heavy_hand_8"],"req_level":41,"fx":{"block":0.025},"tags":["Block"],"ring":"w_o_bastion_eternal"},
{"id":"w_o_bastion_eternal_5","sort":879,"kind":"minor","name":"Armor","branch":"Bastion Eternal","x":-227,"y":-1962,"links":["w_o_bastion_eternal_4"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_bastion_eternal"},
{"id":"w_o_bastion_eternal_6","sort":880,"kind":"minor","name":"Block","branch":"Bastion Eternal","x":-233,"y":-2034,"links":["w_o_bastion_eternal_5"],"req_level":41,"fx":{"block":0.025},"tags":["Block"],"ring":"w_o_bastion_eternal"},
{"id":"w_o_giants_reach","sort":881,"kind":"notable","name":"Giant's Reach","branch":"Giant's Reach","x":168,"y":-2003,"req_level":50,"fx":{"pen":0.03,"melee_pct":0.16,"dmg_physical":0.08},"tags":["Melee","Physical"],"ring_fx":{"pen":0.015,"melee_pct":0.08,"dmg_physical":0.04},"flavor":"Swung from the shoulder of a mountain.","ring_n":6},
{"id":"w_o_giants_reach_1","sort":882,"kind":"minor","name":"Melee","branch":"Giant's Reach","x":174,"y":-2075,"links":["w_o_giants_reach_6","w_o_giants_reach"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_giants_reach"},
{"id":"w_o_giants_reach_2","sort":883,"kind":"minor","name":"Physical","branch":"Giant's Reach","x":233,"y":-2034,"links":["w_o_giants_reach_1"],"req_level":41,"fx":{"dmg_physical":0.06},"tags":["Physical"],"ring":"w_o_giants_reach"},
{"id":"w_o_giants_reach_3","sort":884,"kind":"minor","name":"Melee","branch":"Giant's Reach","x":227,"y":-1962,"links":["w_o_giants_reach_2"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_giants_reach"},
{"id":"w_o_giants_reach_4","sort":885,"kind":"minor","name":"Physical","branch":"Giant's Reach","x":162,"y":-1931,"links":["w_o_giants_reach_3","w_o_giants_reach","w_heavy_hand_2"],"req_level":41,"fx":{"dmg_physical":0.06},"tags":["Physical"],"ring":"w_o_giants_reach"},
{"id":"w_o_giants_reach_5","sort":886,"kind":"minor","name":"Melee","branch":"Giant's Reach","x":103,"y":-1972,"links":["w_o_giants_reach_4"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_giants_reach"},
{"id":"w_o_giants_reach_6","sort":887,"kind":"minor","name":"Physical","branch":"Giant's Reach","x":109,"y":-2044,"links":["w_o_giants_reach_5"],"req_level":41,"fx":{"dmg_physical":0.06},"tags":["Physical"],"ring":"w_o_giants_reach"},
{"id":"w_o_key_last_bastion","sort":888,"kind":"keystone","name":"Last Bastion","branch":"Keystone","x":0,"y":-2290,"links":["w_p147","w_p148"],"req_level":60,"fx":{"hp_pct":0.3,"atk_pct":-0.15,"def_pct":0.2},"flavor":"You will not fall first. You will not fall at all."},
{"id":"w_p147","sort":889,"kind":"travel","name":"Vitality","branch":"Travel","x":-55,"y":-2167,"links":["w_o_bastion_eternal_2"],"req_level":41,"fx":{"a_vit":6}},
{"id":"w_p148","sort":890,"kind":"travel","name":"Vitality","branch":"Travel","x":55,"y":-2167,"links":["w_o_giants_reach_6"],"req_level":41,"fx":{"a_vit":6}},
{"id":"w_o_thousand_faces","sort":891,"kind":"notable","name":"Thousand Faces","branch":"Thousand Faces","x":611,"y":-1915,"req_level":50,"fx":{"dmg_shadow":0.14,"dodge":0.03},"tags":["Shadow","Dodge"],"ring_fx":{"dmg_shadow":0.07,"dodge":0.015},"flavor":"None of them is yours, and all of them are.","ring_n":6},
{"id":"w_o_thousand_faces_1","sort":892,"kind":"minor","name":"Shadow","branch":"Thousand Faces","x":633,"y":-1983,"links":["w_o_thousand_faces_6","w_o_thousand_faces"],"req_level":41,"fx":{"dmg_shadow":0.063},"tags":["Shadow"],"ring":"w_o_thousand_faces"},
{"id":"w_o_thousand_faces_2","sort":893,"kind":"minor","name":"Dodge","branch":"Thousand Faces","x":681,"y":-1930,"links":["w_o_thousand_faces_1"],"req_level":41,"fx":{"dodge":0.019},"tags":["Dodge"],"ring":"w_o_thousand_faces"},
{"id":"w_o_thousand_faces_3","sort":894,"kind":"minor","name":"Shadow","branch":"Thousand Faces","x":660,"y":-1862,"links":["w_o_thousand_faces_2"],"req_level":41,"fx":{"dmg_shadow":0.063},"tags":["Shadow"],"ring":"w_o_thousand_faces"},
{"id":"w_o_thousand_faces_4","sort":895,"kind":"minor","name":"Dodge","branch":"Thousand Faces","x":589,"y":-1846,"links":["w_o_thousand_faces_3","w_o_thousand_faces","w_echo_chamber_8"],"req_level":41,"fx":{"dodge":0.019},"tags":["Dodge"],"ring":"w_o_thousand_faces"},
{"id":"w_o_thousand_faces_5","sort":896,"kind":"minor","name":"Shadow","branch":"Thousand Faces","x":541,"y":-1900,"links":["w_o_thousand_faces_4"],"req_level":41,"fx":{"dmg_shadow":0.063},"tags":["Shadow"],"ring":"w_o_thousand_faces"},
{"id":"w_o_thousand_faces_6","sort":897,"kind":"minor","name":"Dodge","branch":"Thousand Faces","x":563,"y":-1968,"links":["w_o_thousand_faces_5"],"req_level":41,"fx":{"dodge":0.019},"tags":["Dodge"],"ring":"w_o_thousand_faces"},
{"id":"w_o_stolen_thunder","sort":898,"kind":"notable","name":"Stolen Thunder","branch":"Stolen Thunder","x":922,"y":-1786,"req_level":50,"fx":{"melee_pct":0.14,"double_strike":0.05},"tags":["Melee","Crit"],"ring_fx":{"melee_pct":0.07,"double_strike":0.025},"flavor":"You liked their finishing blow. Now it is your finishing blow.","ring_n":6},
{"id":"w_o_stolen_thunder_1","sort":899,"kind":"minor","name":"Melee","branch":"Stolen Thunder","x":955,"y":-1850,"links":["w_o_stolen_thunder_6","w_o_stolen_thunder"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_stolen_thunder"},
{"id":"w_o_stolen_thunder_2","sort":900,"kind":"minor","name":"Crit","branch":"Stolen Thunder","x":994,"y":-1790,"links":["w_o_stolen_thunder_1"],"req_level":41,"fx":{"crit":0.019},"tags":["Crit"],"ring":"w_o_stolen_thunder"},
{"id":"w_o_stolen_thunder_3","sort":901,"kind":"minor","name":"Melee","branch":"Stolen Thunder","x":961,"y":-1726,"links":["w_o_stolen_thunder_2"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_stolen_thunder"},
{"id":"w_o_stolen_thunder_4","sort":902,"kind":"minor","name":"Crit","branch":"Stolen Thunder","x":889,"y":-1722,"links":["w_o_stolen_thunder_3","w_o_stolen_thunder","w_echo_chamber_2"],"req_level":41,"fx":{"crit":0.019},"tags":["Crit"],"ring":"w_o_stolen_thunder"},
{"id":"w_o_stolen_thunder_5","sort":903,"kind":"minor","name":"Melee","branch":"Stolen Thunder","x":850,"y":-1783,"links":["w_o_stolen_thunder_4"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_stolen_thunder"},
{"id":"w_o_stolen_thunder_6","sort":904,"kind":"minor","name":"Crit","branch":"Stolen Thunder","x":883,"y":-1847,"links":["w_o_stolen_thunder_5"],"req_level":41,"fx":{"crit":0.019},"tags":["Crit"],"ring":"w_o_stolen_thunder"},
{"id":"w_o_key_nobody","sort":905,"kind":"keystone","name":"Nobody","branch":"Keystone","x":876,"y":-2116,"links":["w_p149","w_p150"],"req_level":60,"fx":{"skill_pct":0.25,"double_strike":0.1,"def_pct":-0.25},"flavor":"Who hit you? Nobody. Nobody at all."},
{"id":"w_p149","sort":906,"kind":"travel","name":"Intellect","branch":"Travel","x":788,"y":-2013,"links":["w_o_thousand_faces_2"],"req_level":41,"fx":{"a_int":6}},
{"id":"w_p150","sort":907,"kind":"travel","name":"Intellect","branch":"Travel","x":897,"y":-1982,"links":["w_o_stolen_thunder_6"],"req_level":41,"fx":{"a_int":6}},
{"id":"w_o_elder_grove","sort":908,"kind":"notable","name":"Elder Grove","branch":"Elder Grove","x":1297,"y":-1535,"req_level":50,"fx":{"regen":0.004,"hp_pct":0.06,"heal_power":0.18},"tags":["Recovery","Life"],"ring_fx":{"regen":0.002,"hp_pct":0.03,"heal_power":0.09},"flavor":"Roots older than the kingdoms drink with you.","ring_n":6},
{"id":"w_o_elder_grove_1","sort":909,"kind":"minor","name":"Recovery","branch":"Elder Grove","x":1344,"y":-1590,"links":["w_o_elder_grove_6","w_o_elder_grove"],"req_level":41,"fx":{"regen":0.003},"tags":["Recovery"],"ring":"w_o_elder_grove"},
{"id":"w_o_elder_grove_2","sort":910,"kind":"minor","name":"Life","branch":"Elder Grove","x":1368,"y":-1522,"links":["w_o_elder_grove_1"],"req_level":41,"fx":{"hp_pct":0.05},"tags":["Life"],"ring":"w_o_elder_grove"},
{"id":"w_o_elder_grove_3","sort":911,"kind":"minor","name":"Recovery","branch":"Elder Grove","x":1322,"y":-1467,"links":["w_o_elder_grove_2"],"req_level":41,"fx":{"regen":0.003},"tags":["Recovery"],"ring":"w_o_elder_grove"},
{"id":"w_o_elder_grove_4","sort":912,"kind":"minor","name":"Life","branch":"Elder Grove","x":1251,"y":-1480,"links":["w_o_elder_grove_3","w_o_elder_grove","w_wild_shapes_8"],"req_level":41,"fx":{"hp_pct":0.05},"tags":["Life"],"ring":"w_o_elder_grove"},
{"id":"w_o_elder_grove_5","sort":913,"kind":"minor","name":"Recovery","branch":"Elder Grove","x":1227,"y":-1548,"links":["w_o_elder_grove_4"],"req_level":41,"fx":{"regen":0.003},"tags":["Recovery"],"ring":"w_o_elder_grove"},
{"id":"w_o_elder_grove_6","sort":914,"kind":"minor","name":"Life","branch":"Elder Grove","x":1273,"y":-1603,"links":["w_o_elder_grove_5"],"req_level":41,"fx":{"hp_pct":0.05},"tags":["Life"],"ring":"w_o_elder_grove"},
{"id":"w_o_primal_fury","sort":915,"kind":"notable","name":"Primal Fury","branch":"Primal Fury","x":1535,"y":-1297,"req_level":50,"fx":{"crit":0.02,"melee_pct":0.12,"dmg_lightning":0.1},"tags":["Melee","Lightning"],"ring_fx":{"crit":0.01,"melee_pct":0.06,"dmg_lightning":0.05},"flavor":"The storm and the wolf share one throat.","ring_n":6},
{"id":"w_o_primal_fury_1","sort":916,"kind":"minor","name":"Melee","branch":"Primal Fury","x":1590,"y":-1344,"links":["w_o_primal_fury_6","w_o_primal_fury"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_primal_fury"},
{"id":"w_o_primal_fury_2","sort":917,"kind":"minor","name":"Lightning","branch":"Primal Fury","x":1603,"y":-1273,"links":["w_o_primal_fury_1"],"req_level":41,"fx":{"dmg_lightning":0.06},"tags":["Lightning"],"ring":"w_o_primal_fury"},
{"id":"w_o_primal_fury_3","sort":918,"kind":"minor","name":"Melee","branch":"Primal Fury","x":1548,"y":-1227,"links":["w_o_primal_fury_2"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_primal_fury"},
{"id":"w_o_primal_fury_4","sort":919,"kind":"minor","name":"Lightning","branch":"Primal Fury","x":1480,"y":-1251,"links":["w_o_primal_fury_3","w_o_primal_fury","w_wild_shapes_2"],"req_level":41,"fx":{"dmg_lightning":0.06},"tags":["Lightning"],"ring":"w_o_primal_fury"},
{"id":"w_o_primal_fury_5","sort":920,"kind":"minor","name":"Melee","branch":"Primal Fury","x":1467,"y":-1322,"links":["w_o_primal_fury_4"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_primal_fury"},
{"id":"w_o_primal_fury_6","sort":921,"kind":"minor","name":"Lightning","branch":"Primal Fury","x":1522,"y":-1368,"links":["w_o_primal_fury_5"],"req_level":41,"fx":{"dmg_lightning":0.06},"tags":["Lightning"],"ring":"w_o_primal_fury"},
{"id":"w_o_key_heart_of_the_wild","sort":922,"kind":"keystone","name":"Heart of the Wild","branch":"Keystone","x":1619,"y":-1619,"links":["w_p151","w_p152"],"req_level":60,"fx":{"hp_pct":0.15,"mana_pct":-0.25,"melee_pct":0.2},"flavor":"Forget the words. Remember the teeth."},
{"id":"w_p151","sort":923,"kind":"travel","name":"Vitality","branch":"Travel","x":1491,"y":-1578,"links":["w_o_elder_grove_2"],"req_level":41,"fx":{"a_vit":6}},
{"id":"w_p152","sort":924,"kind":"travel","name":"Vitality","branch":"Travel","x":1586,"y":-1488,"links":["w_o_primal_fury_6"],"req_level":41,"fx":{"a_vit":6}},
{"id":"w_o_high_noon","sort":925,"kind":"notable","name":"High Noon","branch":"High Noon","x":1786,"y":-922,"req_level":50,"fx":{"melee_pct":0.12,"dmg_fire":0.12},"tags":["Melee","Fire"],"ring_fx":{"melee_pct":0.06,"dmg_fire":0.06},"flavor":"The light leaves them nowhere to stand.","ring_n":6},
{"id":"w_o_high_noon_1","sort":926,"kind":"minor","name":"Melee","branch":"High Noon","x":1850,"y":-955,"links":["w_o_high_noon_6","w_o_high_noon"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_high_noon"},
{"id":"w_o_high_noon_2","sort":927,"kind":"minor","name":"Fire","branch":"High Noon","x":1847,"y":-883,"links":["w_o_high_noon_1"],"req_level":41,"fx":{"dmg_fire":0.063},"tags":["Fire"],"ring":"w_o_high_noon"},
{"id":"w_o_high_noon_3","sort":928,"kind":"minor","name":"Melee","branch":"High Noon","x":1783,"y":-850,"links":["w_o_high_noon_2"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_high_noon"},
{"id":"w_o_high_noon_4","sort":929,"kind":"minor","name":"Fire","branch":"High Noon","x":1722,"y":-889,"links":["w_o_high_noon_3","w_o_high_noon","w_dusk_and_dawn_8"],"req_level":41,"fx":{"dmg_fire":0.063},"tags":["Fire"],"ring":"w_o_high_noon"},
{"id":"w_o_high_noon_5","sort":930,"kind":"minor","name":"Melee","branch":"High Noon","x":1726,"y":-961,"links":["w_o_high_noon_4"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_high_noon"},
{"id":"w_o_high_noon_6","sort":931,"kind":"minor","name":"Fire","branch":"High Noon","x":1790,"y":-994,"links":["w_o_high_noon_5"],"req_level":41,"fx":{"dmg_fire":0.063},"tags":["Fire"],"ring":"w_o_high_noon"},
{"id":"w_o_deep_midnight","sort":932,"kind":"notable","name":"Deep Midnight","branch":"Deep Midnight","x":1915,"y":-611,"req_level":50,"fx":{"dmg_shadow":0.14,"crit":0.03},"tags":["Shadow","Crit"],"ring_fx":{"dmg_shadow":0.07,"crit":0.015},"flavor":"The hour when even wolves go home.","ring_n":6},
{"id":"w_o_deep_midnight_1","sort":933,"kind":"minor","name":"Shadow","branch":"Deep Midnight","x":1983,"y":-633,"links":["w_o_deep_midnight_6","w_o_deep_midnight"],"req_level":41,"fx":{"dmg_shadow":0.063},"tags":["Shadow"],"ring":"w_o_deep_midnight"},
{"id":"w_o_deep_midnight_2","sort":934,"kind":"minor","name":"Crit","branch":"Deep Midnight","x":1968,"y":-563,"links":["w_o_deep_midnight_1"],"req_level":41,"fx":{"crit":0.019},"tags":["Crit"],"ring":"w_o_deep_midnight"},
{"id":"w_o_deep_midnight_3","sort":935,"kind":"minor","name":"Shadow","branch":"Deep Midnight","x":1900,"y":-541,"links":["w_o_deep_midnight_2"],"req_level":41,"fx":{"dmg_shadow":0.063},"tags":["Shadow"],"ring":"w_o_deep_midnight"},
{"id":"w_o_deep_midnight_4","sort":936,"kind":"minor","name":"Crit","branch":"Deep Midnight","x":1846,"y":-589,"links":["w_o_deep_midnight_3","w_o_deep_midnight","w_dusk_and_dawn_2"],"req_level":41,"fx":{"crit":0.019},"tags":["Crit"],"ring":"w_o_deep_midnight"},
{"id":"w_o_deep_midnight_5","sort":937,"kind":"minor","name":"Shadow","branch":"Deep Midnight","x":1862,"y":-660,"links":["w_o_deep_midnight_4"],"req_level":41,"fx":{"dmg_shadow":0.063},"tags":["Shadow"],"ring":"w_o_deep_midnight"},
{"id":"w_o_deep_midnight_6","sort":938,"kind":"minor","name":"Crit","branch":"Deep Midnight","x":1930,"y":-681,"links":["w_o_deep_midnight_5"],"req_level":41,"fx":{"crit":0.019},"tags":["Crit"],"ring":"w_o_deep_midnight"},
{"id":"w_o_key_eclipse","sort":939,"kind":"keystone","name":"Eclipse","branch":"Keystone","x":2116,"y":-876,"links":["w_p153","w_p154"],"req_level":60,"fx":{"hp_pct":-0.2,"night:dmg":0.45,"day:dmg":0.15},"flavor":"For one long minute, both of you were awake."},
{"id":"w_p153","sort":940,"kind":"travel","name":"Spirit","branch":"Travel","x":1982,"y":-902,"links":["w_o_high_noon_2"],"req_level":41,"fx":{"a_spi":6}},
{"id":"w_p154","sort":941,"kind":"travel","name":"Spirit","branch":"Travel","x":2007,"y":-794,"links":["w_o_deep_midnight_6"],"req_level":41,"fx":{"a_spi":6}},
{"id":"w_o_legion_unending","sort":942,"kind":"notable","name":"Legion Unending","branch":"Legion Unending","x":2003,"y":-168,"req_level":50,"fx":{"summon_hp":0.16,"dmg_shadow":0.06,"summon_dmg":0.16},"tags":["Summon","Shadow"],"ring_fx":{"summon_hp":0.08,"dmg_shadow":0.03,"summon_dmg":0.08},"flavor":"The hollow empties. Every one of them answers.","ring_n":6},
{"id":"w_o_legion_unending_1","sort":943,"kind":"minor","name":"Summon","branch":"Legion Unending","x":2075,"y":-174,"links":["w_o_legion_unending_6","w_o_legion_unending"],"req_level":41,"fx":{"summon_dmg":0.075},"tags":["Summon"],"ring":"w_o_legion_unending"},
{"id":"w_o_legion_unending_2","sort":944,"kind":"minor","name":"Shadow","branch":"Legion Unending","x":2044,"y":-109,"links":["w_o_legion_unending_1"],"req_level":41,"fx":{"dmg_shadow":0.06},"tags":["Shadow"],"ring":"w_o_legion_unending"},
{"id":"w_o_legion_unending_3","sort":945,"kind":"minor","name":"Summon","branch":"Legion Unending","x":1972,"y":-103,"links":["w_o_legion_unending_2"],"req_level":41,"fx":{"summon_dmg":0.075},"tags":["Summon"],"ring":"w_o_legion_unending"},
{"id":"w_o_legion_unending_4","sort":946,"kind":"minor","name":"Shadow","branch":"Legion Unending","x":1931,"y":-162,"links":["w_o_legion_unending_3","w_o_legion_unending","w_grave_legion_8"],"req_level":41,"fx":{"dmg_shadow":0.06},"tags":["Shadow"],"ring":"w_o_legion_unending"},
{"id":"w_o_legion_unending_5","sort":947,"kind":"minor","name":"Summon","branch":"Legion Unending","x":1962,"y":-227,"links":["w_o_legion_unending_4"],"req_level":41,"fx":{"summon_dmg":0.075},"tags":["Summon"],"ring":"w_o_legion_unending"},
{"id":"w_o_legion_unending_6","sort":948,"kind":"minor","name":"Shadow","branch":"Legion Unending","x":2034,"y":-233,"links":["w_o_legion_unending_5"],"req_level":41,"fx":{"dmg_shadow":0.06},"tags":["Shadow"],"ring":"w_o_legion_unending"},
{"id":"w_o_plague_lord","sort":949,"kind":"notable","name":"Plague Lord","branch":"Plague Lord","x":2003,"y":168,"req_level":50,"fx":{"weaken":0.03,"spell_pct":0.08,"dmg_poison":0.14},"tags":["Poison","Spell"],"ring_fx":{"weaken":0.015,"spell_pct":0.04,"dmg_poison":0.07},"flavor":"Where you walk, the grass grows grey.","ring_n":6},
{"id":"w_o_plague_lord_1","sort":950,"kind":"minor","name":"Poison","branch":"Plague Lord","x":2075,"y":174,"links":["w_o_plague_lord_6","w_o_plague_lord"],"req_level":41,"fx":{"dmg_poison":0.06},"tags":["Poison"],"ring":"w_o_plague_lord"},
{"id":"w_o_plague_lord_2","sort":951,"kind":"minor","name":"Spell","branch":"Plague Lord","x":2034,"y":233,"links":["w_o_plague_lord_1"],"req_level":41,"fx":{"spell_pct":0.05},"tags":["Spell"],"ring":"w_o_plague_lord"},
{"id":"w_o_plague_lord_3","sort":952,"kind":"minor","name":"Poison","branch":"Plague Lord","x":1962,"y":227,"links":["w_o_plague_lord_2"],"req_level":41,"fx":{"dmg_poison":0.06},"tags":["Poison"],"ring":"w_o_plague_lord"},
{"id":"w_o_plague_lord_4","sort":953,"kind":"minor","name":"Spell","branch":"Plague Lord","x":1931,"y":162,"links":["w_o_plague_lord_3","w_o_plague_lord","w_grave_legion_2"],"req_level":41,"fx":{"spell_pct":0.05},"tags":["Spell"],"ring":"w_o_plague_lord"},
{"id":"w_o_plague_lord_5","sort":954,"kind":"minor","name":"Poison","branch":"Plague Lord","x":1972,"y":103,"links":["w_o_plague_lord_4"],"req_level":41,"fx":{"dmg_poison":0.06},"tags":["Poison"],"ring":"w_o_plague_lord"},
{"id":"w_o_plague_lord_6","sort":955,"kind":"minor","name":"Spell","branch":"Plague Lord","x":2044,"y":109,"links":["w_o_plague_lord_5"],"req_level":41,"fx":{"spell_pct":0.05},"tags":["Spell"],"ring":"w_o_plague_lord"},
{"id":"w_o_key_lichs_bargain","sort":956,"kind":"keystone","name":"Lich's Bargain","branch":"Keystone","x":2290,"y":0,"links":["w_p155","w_p156"],"req_level":60,"fx":{"hp_pct":-0.2,"lifesteal":0.05,"spell_pct":0.3},"flavor":"You traded the heartbeat. You never missed it."},
{"id":"w_p155","sort":957,"kind":"travel","name":"Resolve","branch":"Travel","x":2161,"y":-42,"links":["w_o_legion_unending_2"],"req_level":41,"fx":{"a_res":6}},
{"id":"w_p156","sort":958,"kind":"travel","name":"Resolve","branch":"Travel","x":2164,"y":47,"links":["w_o_plague_lord_6"],"req_level":41,"fx":{"a_res":6}},
{"id":"w_o_siege_bolts","sort":959,"kind":"notable","name":"Siege Bolts","branch":"Siege Bolts","x":1915,"y":611,"req_level":50,"fx":{"ranged_pct":0.14,"pen":0.04},"tags":["Ranged","Physical"],"ring_fx":{"ranged_pct":0.07,"pen":0.02},"flavor":"Made for gates. They work on everything else too.","ring_n":6},
{"id":"w_o_siege_bolts_1","sort":960,"kind":"minor","name":"Ranged","branch":"Siege Bolts","x":1983,"y":633,"links":["w_o_siege_bolts_6","w_o_siege_bolts"],"req_level":41,"fx":{"ranged_pct":0.05},"tags":["Ranged"],"ring":"w_o_siege_bolts"},
{"id":"w_o_siege_bolts_2","sort":961,"kind":"minor","name":"Physical","branch":"Siege Bolts","x":1930,"y":681,"links":["w_o_siege_bolts_1"],"req_level":41,"fx":{"dmg_physical":0.063},"tags":["Physical"],"ring":"w_o_siege_bolts"},
{"id":"w_o_siege_bolts_3","sort":962,"kind":"minor","name":"Ranged","branch":"Siege Bolts","x":1862,"y":660,"links":["w_o_siege_bolts_2"],"req_level":41,"fx":{"ranged_pct":0.05},"tags":["Ranged"],"ring":"w_o_siege_bolts"},
{"id":"w_o_siege_bolts_4","sort":963,"kind":"minor","name":"Physical","branch":"Siege Bolts","x":1846,"y":589,"links":["w_o_siege_bolts_3","w_o_siege_bolts","w_brass_works_8"],"req_level":41,"fx":{"dmg_physical":0.063},"tags":["Physical"],"ring":"w_o_siege_bolts"},
{"id":"w_o_siege_bolts_5","sort":964,"kind":"minor","name":"Ranged","branch":"Siege Bolts","x":1900,"y":541,"links":["w_o_siege_bolts_4"],"req_level":41,"fx":{"ranged_pct":0.05},"tags":["Ranged"],"ring":"w_o_siege_bolts"},
{"id":"w_o_siege_bolts_6","sort":965,"kind":"minor","name":"Physical","branch":"Siege Bolts","x":1968,"y":563,"links":["w_o_siege_bolts_5"],"req_level":41,"fx":{"dmg_physical":0.063},"tags":["Physical"],"ring":"w_o_siege_bolts"},
{"id":"w_o_steam_lord","sort":966,"kind":"notable","name":"Steam Lord","branch":"Steam Lord","x":1786,"y":922,"req_level":50,"fx":{"dmg_fire":0.14,"def_pct":0.08},"tags":["Fire","Armor"],"ring_fx":{"dmg_fire":0.07,"def_pct":0.04},"flavor":"A furnace on two legs.","ring_n":6},
{"id":"w_o_steam_lord_1","sort":967,"kind":"minor","name":"Fire","branch":"Steam Lord","x":1850,"y":955,"links":["w_o_steam_lord_6","w_o_steam_lord"],"req_level":41,"fx":{"dmg_fire":0.063},"tags":["Fire"],"ring":"w_o_steam_lord"},
{"id":"w_o_steam_lord_2","sort":968,"kind":"minor","name":"Armor","branch":"Steam Lord","x":1790,"y":994,"links":["w_o_steam_lord_1"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_steam_lord"},
{"id":"w_o_steam_lord_3","sort":969,"kind":"minor","name":"Fire","branch":"Steam Lord","x":1726,"y":961,"links":["w_o_steam_lord_2"],"req_level":41,"fx":{"dmg_fire":0.063},"tags":["Fire"],"ring":"w_o_steam_lord"},
{"id":"w_o_steam_lord_4","sort":970,"kind":"minor","name":"Armor","branch":"Steam Lord","x":1722,"y":889,"links":["w_o_steam_lord_3","w_o_steam_lord","w_brass_works_2"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_steam_lord"},
{"id":"w_o_steam_lord_5","sort":971,"kind":"minor","name":"Fire","branch":"Steam Lord","x":1783,"y":850,"links":["w_o_steam_lord_4"],"req_level":41,"fx":{"dmg_fire":0.063},"tags":["Fire"],"ring":"w_o_steam_lord"},
{"id":"w_o_steam_lord_6","sort":972,"kind":"minor","name":"Armor","branch":"Steam Lord","x":1847,"y":883,"links":["w_o_steam_lord_5"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_steam_lord"},
{"id":"w_o_key_grand_engine","sort":973,"kind":"keystone","name":"Grand Engine","branch":"Keystone","x":2116,"y":876,"links":["w_p157","w_p158"],"req_level":60,"fx":{"skill_pct":0.3,"mana_pct":-0.2,"dodge":-0.1},"flavor":"It cannot be stopped. It also cannot turn."},
{"id":"w_p157","sort":974,"kind":"travel","name":"Intellect","branch":"Travel","x":2023,"y":779,"links":["w_o_siege_bolts_2"],"req_level":41,"fx":{"a_int":6}},
{"id":"w_p158","sort":975,"kind":"travel","name":"Intellect","branch":"Travel","x":1981,"y":891,"links":["w_o_steam_lord_6"],"req_level":41,"fx":{"a_int":6}},
{"id":"w_o_archmages_well","sort":976,"kind":"notable","name":"Archmage's Well","branch":"Archmage's Well","x":1535,"y":1297,"req_level":50,"fx":{"mregen":0.012,"mana_pct":0.2,"spell_pct":0.08},"tags":["Mana","Spell"],"ring_fx":{"mregen":0.006,"mana_pct":0.1,"spell_pct":0.04},"flavor":"The well has a bottom. You have not found it.","ring_n":6},
{"id":"w_o_archmages_well_1","sort":977,"kind":"minor","name":"Mana","branch":"Archmage's Well","x":1590,"y":1344,"links":["w_o_archmages_well_6","w_o_archmages_well"],"req_level":41,"fx":{"mana_pct":0.06},"tags":["Mana"],"ring":"w_o_archmages_well"},
{"id":"w_o_archmages_well_2","sort":978,"kind":"minor","name":"Spell","branch":"Archmage's Well","x":1522,"y":1368,"links":["w_o_archmages_well_1"],"req_level":41,"fx":{"spell_pct":0.05},"tags":["Spell"],"ring":"w_o_archmages_well"},
{"id":"w_o_archmages_well_3","sort":979,"kind":"minor","name":"Mana","branch":"Archmage's Well","x":1467,"y":1322,"links":["w_o_archmages_well_2"],"req_level":41,"fx":{"mana_pct":0.06},"tags":["Mana"],"ring":"w_o_archmages_well"},
{"id":"w_o_archmages_well_4","sort":980,"kind":"minor","name":"Spell","branch":"Archmage's Well","x":1480,"y":1251,"links":["w_o_archmages_well_3","w_o_archmages_well","w_ember_lore_8"],"req_level":41,"fx":{"spell_pct":0.05},"tags":["Spell"],"ring":"w_o_archmages_well"},
{"id":"w_o_archmages_well_5","sort":981,"kind":"minor","name":"Mana","branch":"Archmage's Well","x":1548,"y":1227,"links":["w_o_archmages_well_4"],"req_level":41,"fx":{"mana_pct":0.06},"tags":["Mana"],"ring":"w_o_archmages_well"},
{"id":"w_o_archmages_well_6","sort":982,"kind":"minor","name":"Spell","branch":"Archmage's Well","x":1603,"y":1273,"links":["w_o_archmages_well_5"],"req_level":41,"fx":{"spell_pct":0.05},"tags":["Spell"],"ring":"w_o_archmages_well"},
{"id":"w_o_elemental_lord","sort":983,"kind":"notable","name":"Elemental Lord","branch":"Elemental Lord","x":1297,"y":1535,"req_level":50,"fx":{"dmg_fire":0.1,"dmg_frost":0.1,"dmg_lightning":0.1},"tags":["Fire","Frost"],"ring_fx":{"dmg_fire":0.05,"dmg_frost":0.05,"dmg_lightning":0.05},"flavor":"Fire, frost and storm, all at once, all yours.","ring_n":6},
{"id":"w_o_elemental_lord_1","sort":984,"kind":"minor","name":"Fire","branch":"Elemental Lord","x":1344,"y":1590,"links":["w_o_elemental_lord_6","w_o_elemental_lord"],"req_level":41,"fx":{"dmg_fire":0.06},"tags":["Fire"],"ring":"w_o_elemental_lord"},
{"id":"w_o_elemental_lord_2","sort":985,"kind":"minor","name":"Frost","branch":"Elemental Lord","x":1273,"y":1603,"links":["w_o_elemental_lord_1"],"req_level":41,"fx":{"dmg_frost":0.06},"tags":["Frost"],"ring":"w_o_elemental_lord"},
{"id":"w_o_elemental_lord_3","sort":986,"kind":"minor","name":"Fire","branch":"Elemental Lord","x":1227,"y":1548,"links":["w_o_elemental_lord_2"],"req_level":41,"fx":{"dmg_fire":0.06},"tags":["Fire"],"ring":"w_o_elemental_lord"},
{"id":"w_o_elemental_lord_4","sort":987,"kind":"minor","name":"Frost","branch":"Elemental Lord","x":1251,"y":1480,"links":["w_o_elemental_lord_3","w_o_elemental_lord","w_ember_lore_2"],"req_level":41,"fx":{"dmg_frost":0.06},"tags":["Frost"],"ring":"w_o_elemental_lord"},
{"id":"w_o_elemental_lord_5","sort":988,"kind":"minor","name":"Fire","branch":"Elemental Lord","x":1322,"y":1467,"links":["w_o_elemental_lord_4"],"req_level":41,"fx":{"dmg_fire":0.06},"tags":["Fire"],"ring":"w_o_elemental_lord"},
{"id":"w_o_elemental_lord_6","sort":989,"kind":"minor","name":"Frost","branch":"Elemental Lord","x":1368,"y":1522,"links":["w_o_elemental_lord_5"],"req_level":41,"fx":{"dmg_frost":0.06},"tags":["Frost"],"ring":"w_o_elemental_lord"},
{"id":"w_o_key_singularity","sort":990,"kind":"keystone","name":"Singularity","branch":"Keystone","x":1619,"y":1619,"links":["w_p159","w_p160"],"req_level":60,"fx":{"crit":0.04,"hp_pct":-0.1,"mana_pct":-0.3,"spell_pct":0.4},"flavor":"All of it, into one point."},
{"id":"w_p159","sort":991,"kind":"travel","name":"Spirit","branch":"Travel","x":1571,"y":1494,"links":["w_o_archmages_well_2"],"req_level":41,"fx":{"a_spi":6}},
{"id":"w_p160","sort":992,"kind":"travel","name":"Spirit","branch":"Travel","x":1498,"y":1560,"links":["w_o_elemental_lord_6"],"req_level":41,"fx":{"a_spi":6}},
{"id":"w_o_fates_hand","sort":993,"kind":"notable","name":"Fate's Hand","branch":"Fate's Hand","x":922,"y":1786,"req_level":50,"fx":{"crit":0.04,"spell_pct":0.1},"tags":["Crit","Spell"],"ring_fx":{"crit":0.02,"spell_pct":0.05},"flavor":"Five cards, and all of them say the same thing.","ring_n":6},
{"id":"w_o_fates_hand_1","sort":994,"kind":"minor","name":"Crit","branch":"Fate's Hand","x":955,"y":1850,"links":["w_o_fates_hand_6","w_o_fates_hand"],"req_level":41,"fx":{"crit":0.019},"tags":["Crit"],"ring":"w_o_fates_hand"},
{"id":"w_o_fates_hand_2","sort":995,"kind":"minor","name":"Spell","branch":"Fate's Hand","x":883,"y":1847,"links":["w_o_fates_hand_1"],"req_level":41,"fx":{"spell_pct":0.05},"tags":["Spell"],"ring":"w_o_fates_hand"},
{"id":"w_o_fates_hand_3","sort":996,"kind":"minor","name":"Crit","branch":"Fate's Hand","x":850,"y":1783,"links":["w_o_fates_hand_2"],"req_level":41,"fx":{"crit":0.019},"tags":["Crit"],"ring":"w_o_fates_hand"},
{"id":"w_o_fates_hand_4","sort":997,"kind":"minor","name":"Spell","branch":"Fate's Hand","x":889,"y":1722,"links":["w_o_fates_hand_3","w_o_fates_hand","w_marked_deck_8"],"req_level":41,"fx":{"spell_pct":0.05},"tags":["Spell"],"ring":"w_o_fates_hand"},
{"id":"w_o_fates_hand_5","sort":998,"kind":"minor","name":"Crit","branch":"Fate's Hand","x":961,"y":1726,"links":["w_o_fates_hand_4"],"req_level":41,"fx":{"crit":0.019},"tags":["Crit"],"ring":"w_o_fates_hand"},
{"id":"w_o_fates_hand_6","sort":999,"kind":"minor","name":"Spell","branch":"Fate's Hand","x":994,"y":1790,"links":["w_o_fates_hand_5"],"req_level":41,"fx":{"spell_pct":0.05},"tags":["Spell"],"ring":"w_o_fates_hand"},
{"id":"w_o_second_sight","sort":1000,"kind":"notable","name":"Second Sight","branch":"Second Sight","x":611,"y":1915,"req_level":50,"fx":{"dmg_arcane":0.12,"res_all":0.05},"tags":["Arcane","Resist"],"ring_fx":{"dmg_arcane":0.06,"res_all":0.025},"flavor":"You flinch a heartbeat before the blow is thrown.","ring_n":6},
{"id":"w_o_second_sight_1","sort":1001,"kind":"minor","name":"Arcane","branch":"Second Sight","x":633,"y":1983,"links":["w_o_second_sight_6","w_o_second_sight"],"req_level":41,"fx":{"dmg_arcane":0.063},"tags":["Arcane"],"ring":"w_o_second_sight"},
{"id":"w_o_second_sight_2","sort":1002,"kind":"minor","name":"Resist","branch":"Second Sight","x":563,"y":1968,"links":["w_o_second_sight_1"],"req_level":41,"fx":{"res_all":0.038},"tags":["Resist"],"ring":"w_o_second_sight"},
{"id":"w_o_second_sight_3","sort":1003,"kind":"minor","name":"Arcane","branch":"Second Sight","x":541,"y":1900,"links":["w_o_second_sight_2"],"req_level":41,"fx":{"dmg_arcane":0.063},"tags":["Arcane"],"ring":"w_o_second_sight"},
{"id":"w_o_second_sight_4","sort":1004,"kind":"minor","name":"Resist","branch":"Second Sight","x":589,"y":1846,"links":["w_o_second_sight_3","w_o_second_sight","w_marked_deck_2"],"req_level":41,"fx":{"res_all":0.038},"tags":["Resist"],"ring":"w_o_second_sight"},
{"id":"w_o_second_sight_5","sort":1005,"kind":"minor","name":"Arcane","branch":"Second Sight","x":660,"y":1862,"links":["w_o_second_sight_4"],"req_level":41,"fx":{"dmg_arcane":0.063},"tags":["Arcane"],"ring":"w_o_second_sight"},
{"id":"w_o_second_sight_6","sort":1006,"kind":"minor","name":"Resist","branch":"Second Sight","x":681,"y":1930,"links":["w_o_second_sight_5"],"req_level":41,"fx":{"res_all":0.038},"tags":["Resist"],"ring":"w_o_second_sight"},
{"id":"w_o_key_written_fate","sort":1007,"kind":"keystone","name":"Written Fate","branch":"Keystone","x":876,"y":2116,"links":["w_p161","w_p162"],"req_level":60,"fx":{"crit":0.15,"crit_dmg":0.3,"hp_pct":-0.18},"flavor":"It was always going to end like this. You read ahead."},
{"id":"w_p161","sort":1008,"kind":"travel","name":"Intellect","branch":"Travel","x":874,"y":1981,"links":["w_o_fates_hand_2"],"req_level":41,"fx":{"a_int":6}},
{"id":"w_p162","sort":1009,"kind":"travel","name":"Intellect","branch":"Travel","x":780,"y":2022,"links":["w_o_second_sight_6"],"req_level":41,"fx":{"a_int":6}},
{"id":"w_o_saints_halo","sort":1010,"kind":"notable","name":"Saint's Halo","branch":"Saint's Halo","x":168,"y":2003,"req_level":50,"fx":{"ally_hp":0.06,"res_all":0.06,"heal_power":0.18},"tags":["Party","Resist"],"ring_fx":{"ally_hp":0.03,"res_all":0.03,"heal_power":0.09},"flavor":"They see the light and walk toward it.","ring_n":6},
{"id":"w_o_saints_halo_1","sort":1011,"kind":"minor","name":"Party","branch":"Saint's Halo","x":174,"y":2075,"links":["w_o_saints_halo_6","w_o_saints_halo"],"req_level":41,"fx":{"heal_power":0.05},"tags":["Party"],"ring":"w_o_saints_halo"},
{"id":"w_o_saints_halo_2","sort":1012,"kind":"minor","name":"Resist","branch":"Saint's Halo","x":109,"y":2044,"links":["w_o_saints_halo_1"],"req_level":41,"fx":{"res_all":0.035},"tags":["Resist"],"ring":"w_o_saints_halo"},
{"id":"w_o_saints_halo_3","sort":1013,"kind":"minor","name":"Party","branch":"Saint's Halo","x":103,"y":1972,"links":["w_o_saints_halo_2"],"req_level":41,"fx":{"heal_power":0.05},"tags":["Party"],"ring":"w_o_saints_halo"},
{"id":"w_o_saints_halo_4","sort":1014,"kind":"minor","name":"Resist","branch":"Saint's Halo","x":162,"y":1931,"links":["w_o_saints_halo_3","w_o_saints_halo","w_chapel_light_8"],"req_level":41,"fx":{"res_all":0.035},"tags":["Resist"],"ring":"w_o_saints_halo"},
{"id":"w_o_saints_halo_5","sort":1015,"kind":"minor","name":"Party","branch":"Saint's Halo","x":227,"y":1962,"links":["w_o_saints_halo_4"],"req_level":41,"fx":{"heal_power":0.05},"tags":["Party"],"ring":"w_o_saints_halo"},
{"id":"w_o_saints_halo_6","sort":1016,"kind":"minor","name":"Resist","branch":"Saint's Halo","x":233,"y":2034,"links":["w_o_saints_halo_5"],"req_level":41,"fx":{"res_all":0.035},"tags":["Resist"],"ring":"w_o_saints_halo"},
{"id":"w_o_wrath_of_heaven","sort":1017,"kind":"notable","name":"Wrath of Heaven","branch":"Wrath of Heaven","x":-168,"y":2003,"req_level":50,"fx":{"crit":0.02,"boss_pct":0.08,"dmg_arcane":0.14},"tags":["Arcane","Crit"],"ring_fx":{"crit":0.01,"boss_pct":0.04,"dmg_arcane":0.07},"flavor":"Some sins are answered at once.","ring_n":6},
{"id":"w_o_wrath_of_heaven_1","sort":1018,"kind":"minor","name":"Arcane","branch":"Wrath of Heaven","x":-174,"y":2075,"links":["w_o_wrath_of_heaven_6","w_o_wrath_of_heaven"],"req_level":41,"fx":{"dmg_arcane":0.06},"tags":["Arcane"],"ring":"w_o_wrath_of_heaven"},
{"id":"w_o_wrath_of_heaven_2","sort":1019,"kind":"minor","name":"Crit","branch":"Wrath of Heaven","x":-233,"y":2034,"links":["w_o_wrath_of_heaven_1"],"req_level":41,"fx":{"crit":0.018},"tags":["Crit"],"ring":"w_o_wrath_of_heaven"},
{"id":"w_o_wrath_of_heaven_3","sort":1020,"kind":"minor","name":"Arcane","branch":"Wrath of Heaven","x":-227,"y":1962,"links":["w_o_wrath_of_heaven_2"],"req_level":41,"fx":{"dmg_arcane":0.06},"tags":["Arcane"],"ring":"w_o_wrath_of_heaven"},
{"id":"w_o_wrath_of_heaven_4","sort":1021,"kind":"minor","name":"Crit","branch":"Wrath of Heaven","x":-162,"y":1931,"links":["w_o_wrath_of_heaven_3","w_o_wrath_of_heaven","w_chapel_light_2"],"req_level":41,"fx":{"crit":0.018},"tags":["Crit"],"ring":"w_o_wrath_of_heaven"},
{"id":"w_o_wrath_of_heaven_5","sort":1022,"kind":"minor","name":"Arcane","branch":"Wrath of Heaven","x":-103,"y":1972,"links":["w_o_wrath_of_heaven_4"],"req_level":41,"fx":{"dmg_arcane":0.06},"tags":["Arcane"],"ring":"w_o_wrath_of_heaven"},
{"id":"w_o_wrath_of_heaven_6","sort":1023,"kind":"minor","name":"Crit","branch":"Wrath of Heaven","x":-109,"y":2044,"links":["w_o_wrath_of_heaven_5"],"req_level":41,"fx":{"crit":0.018},"tags":["Crit"],"ring":"w_o_wrath_of_heaven"},
{"id":"w_o_key_martyrs_vow","sort":1024,"kind":"keystone","name":"Martyr's Vow","branch":"Keystone","x":0,"y":2290,"links":["w_p163","w_p164"],"req_level":60,"fx":{"res_all":0.08,"spell_pct":-0.15,"heal_power":0.35},"flavor":"Every wound you take, one of them does not."},
{"id":"w_p163","sort":1025,"kind":"travel","name":"Intellect","branch":"Travel","x":54,"y":2167,"links":["w_o_saints_halo_2"],"req_level":41,"fx":{"a_int":6}},
{"id":"w_p164","sort":1026,"kind":"travel","name":"Intellect","branch":"Travel","x":-39,"y":2160,"links":["w_o_wrath_of_heaven_6"],"req_level":41,"fx":{"a_int":6}},
{"id":"w_o_stopped_clock","sort":1027,"kind":"notable","name":"Stopped Clock","branch":"Stopped Clock","x":-611,"y":1915,"req_level":50,"fx":{"res_all":0.06,"hp_pct":0.08},"tags":["Resist","Life"],"ring_fx":{"res_all":0.03,"hp_pct":0.04},"flavor":"Right twice a day, and unbeaten the rest of it.","ring_n":6},
{"id":"w_o_stopped_clock_1","sort":1028,"kind":"minor","name":"Resist","branch":"Stopped Clock","x":-633,"y":1983,"links":["w_o_stopped_clock_6","w_o_stopped_clock"],"req_level":41,"fx":{"res_all":0.038},"tags":["Resist"],"ring":"w_o_stopped_clock"},
{"id":"w_o_stopped_clock_2","sort":1029,"kind":"minor","name":"Life","branch":"Stopped Clock","x":-681,"y":1930,"links":["w_o_stopped_clock_1"],"req_level":41,"fx":{"hp_pct":0.05},"tags":["Life"],"ring":"w_o_stopped_clock"},
{"id":"w_o_stopped_clock_3","sort":1030,"kind":"minor","name":"Resist","branch":"Stopped Clock","x":-660,"y":1862,"links":["w_o_stopped_clock_2"],"req_level":41,"fx":{"res_all":0.038},"tags":["Resist"],"ring":"w_o_stopped_clock"},
{"id":"w_o_stopped_clock_4","sort":1031,"kind":"minor","name":"Life","branch":"Stopped Clock","x":-589,"y":1846,"links":["w_o_stopped_clock_3","w_o_stopped_clock","w_turning_glass_8"],"req_level":41,"fx":{"hp_pct":0.05},"tags":["Life"],"ring":"w_o_stopped_clock"},
{"id":"w_o_stopped_clock_5","sort":1032,"kind":"minor","name":"Resist","branch":"Stopped Clock","x":-541,"y":1900,"links":["w_o_stopped_clock_4"],"req_level":41,"fx":{"res_all":0.038},"tags":["Resist"],"ring":"w_o_stopped_clock"},
{"id":"w_o_stopped_clock_6","sort":1033,"kind":"minor","name":"Life","branch":"Stopped Clock","x":-563,"y":1968,"links":["w_o_stopped_clock_5"],"req_level":41,"fx":{"hp_pct":0.05},"tags":["Life"],"ring":"w_o_stopped_clock"},
{"id":"w_o_sands_of_ages","sort":1034,"kind":"notable","name":"Sands of Ages","branch":"Sands of Ages","x":-922,"y":1786,"req_level":50,"fx":{"dmg_arcane":0.12,"mana_pct":0.12},"tags":["Arcane","Mana"],"ring_fx":{"dmg_arcane":0.06,"mana_pct":0.06},"flavor":"Each grain used to be a king.","ring_n":6},
{"id":"w_o_sands_of_ages_1","sort":1035,"kind":"minor","name":"Arcane","branch":"Sands of Ages","x":-955,"y":1850,"links":["w_o_sands_of_ages_6","w_o_sands_of_ages"],"req_level":41,"fx":{"dmg_arcane":0.063},"tags":["Arcane"],"ring":"w_o_sands_of_ages"},
{"id":"w_o_sands_of_ages_2","sort":1036,"kind":"minor","name":"Mana","branch":"Sands of Ages","x":-994,"y":1790,"links":["w_o_sands_of_ages_1"],"req_level":41,"fx":{"mana_pct":0.063},"tags":["Mana"],"ring":"w_o_sands_of_ages"},
{"id":"w_o_sands_of_ages_3","sort":1037,"kind":"minor","name":"Arcane","branch":"Sands of Ages","x":-961,"y":1726,"links":["w_o_sands_of_ages_2"],"req_level":41,"fx":{"dmg_arcane":0.063},"tags":["Arcane"],"ring":"w_o_sands_of_ages"},
{"id":"w_o_sands_of_ages_4","sort":1038,"kind":"minor","name":"Mana","branch":"Sands of Ages","x":-889,"y":1722,"links":["w_o_sands_of_ages_3","w_o_sands_of_ages","w_turning_glass_2"],"req_level":41,"fx":{"mana_pct":0.063},"tags":["Mana"],"ring":"w_o_sands_of_ages"},
{"id":"w_o_sands_of_ages_5","sort":1039,"kind":"minor","name":"Arcane","branch":"Sands of Ages","x":-850,"y":1783,"links":["w_o_sands_of_ages_4"],"req_level":41,"fx":{"dmg_arcane":0.063},"tags":["Arcane"],"ring":"w_o_sands_of_ages"},
{"id":"w_o_sands_of_ages_6","sort":1040,"kind":"minor","name":"Mana","branch":"Sands of Ages","x":-883,"y":1847,"links":["w_o_sands_of_ages_5"],"req_level":41,"fx":{"mana_pct":0.063},"tags":["Mana"],"ring":"w_o_sands_of_ages"},
{"id":"w_o_key_no_tomorrow","sort":1041,"kind":"keystone","name":"No Tomorrow","branch":"Keystone","x":-876,"y":2116,"links":["w_p165","w_p166"],"req_level":60,"fx":{"hp_pct":0.1,"late:dmg":0.5,"early:dmg":-0.2},"flavor":"There is only this hour, and it is running out for them."},
{"id":"w_p165","sort":1042,"kind":"travel","name":"Resolve","branch":"Travel","x":-779,"y":2023,"links":["w_o_stopped_clock_2"],"req_level":41,"fx":{"a_res":6}},
{"id":"w_p166","sort":1043,"kind":"travel","name":"Resolve","branch":"Travel","x":-882,"y":1981,"links":["w_o_sands_of_ages_6"],"req_level":41,"fx":{"a_res":6}},
{"id":"w_o_legendary_ballad","sort":1044,"kind":"notable","name":"Legendary Ballad","branch":"Legendary Ballad","x":-1297,"y":1535,"req_level":50,"fx":{"ally_dmg":0.08,"skill_pct":0.1,"heal_power":0.06},"tags":["Song","Party"],"ring_fx":{"ally_dmg":0.04,"skill_pct":0.05,"heal_power":0.03},"flavor":"Sung in every tavern on every continent.","ring_n":6},
{"id":"w_o_legendary_ballad_1","sort":1045,"kind":"minor","name":"Song","branch":"Legendary Ballad","x":-1344,"y":1590,"links":["w_o_legendary_ballad_6","w_o_legendary_ballad"],"req_level":41,"fx":{"skill_pct":0.04,"heal_power":0.04},"tags":["Song"],"ring":"w_o_legendary_ballad"},
{"id":"w_o_legendary_ballad_2","sort":1046,"kind":"minor","name":"Party","branch":"Legendary Ballad","x":-1368,"y":1522,"links":["w_o_legendary_ballad_1"],"req_level":41,"fx":{"heal_power":0.05},"tags":["Party"],"ring":"w_o_legendary_ballad"},
{"id":"w_o_legendary_ballad_3","sort":1047,"kind":"minor","name":"Song","branch":"Legendary Ballad","x":-1322,"y":1467,"links":["w_o_legendary_ballad_2"],"req_level":41,"fx":{"skill_pct":0.04,"heal_power":0.04},"tags":["Song"],"ring":"w_o_legendary_ballad"},
{"id":"w_o_legendary_ballad_4","sort":1048,"kind":"minor","name":"Party","branch":"Legendary Ballad","x":-1251,"y":1480,"links":["w_o_legendary_ballad_3","w_o_legendary_ballad","w_war_songs_8"],"req_level":41,"fx":{"heal_power":0.05},"tags":["Party"],"ring":"w_o_legendary_ballad"},
{"id":"w_o_legendary_ballad_5","sort":1049,"kind":"minor","name":"Song","branch":"Legendary Ballad","x":-1227,"y":1548,"links":["w_o_legendary_ballad_4"],"req_level":41,"fx":{"skill_pct":0.04,"heal_power":0.04},"tags":["Song"],"ring":"w_o_legendary_ballad"},
{"id":"w_o_legendary_ballad_6","sort":1050,"kind":"minor","name":"Party","branch":"Legendary Ballad","x":-1273,"y":1603,"links":["w_o_legendary_ballad_5"],"req_level":41,"fx":{"heal_power":0.05},"tags":["Party"],"ring":"w_o_legendary_ballad"},
{"id":"w_o_golden_tongue","sort":1051,"kind":"notable","name":"Golden Tongue","branch":"Golden Tongue","x":-1535,"y":1297,"req_level":50,"fx":{"crit":0.02,"xp_pct":0.06,"gold_pct":0.12},"tags":["Wealth","Crit"],"ring_fx":{"crit":0.01,"xp_pct":0.03,"gold_pct":0.06},"flavor":"Paid in coin, in drinks and in stories.","ring_n":6},
{"id":"w_o_golden_tongue_1","sort":1052,"kind":"minor","name":"Wealth","branch":"Golden Tongue","x":-1590,"y":1344,"links":["w_o_golden_tongue_6","w_o_golden_tongue"],"req_level":41,"fx":{"gold_pct":0.05},"tags":["Wealth"],"ring":"w_o_golden_tongue"},
{"id":"w_o_golden_tongue_2","sort":1053,"kind":"minor","name":"Crit","branch":"Golden Tongue","x":-1603,"y":1273,"links":["w_o_golden_tongue_1"],"req_level":41,"fx":{"crit":0.018},"tags":["Crit"],"ring":"w_o_golden_tongue"},
{"id":"w_o_golden_tongue_3","sort":1054,"kind":"minor","name":"Wealth","branch":"Golden Tongue","x":-1548,"y":1227,"links":["w_o_golden_tongue_2"],"req_level":41,"fx":{"gold_pct":0.05},"tags":["Wealth"],"ring":"w_o_golden_tongue"},
{"id":"w_o_golden_tongue_4","sort":1055,"kind":"minor","name":"Crit","branch":"Golden Tongue","x":-1480,"y":1251,"links":["w_o_golden_tongue_3","w_o_golden_tongue","w_war_songs_2"],"req_level":41,"fx":{"crit":0.018},"tags":["Crit"],"ring":"w_o_golden_tongue"},
{"id":"w_o_golden_tongue_5","sort":1056,"kind":"minor","name":"Wealth","branch":"Golden Tongue","x":-1467,"y":1322,"links":["w_o_golden_tongue_4"],"req_level":41,"fx":{"gold_pct":0.05},"tags":["Wealth"],"ring":"w_o_golden_tongue"},
{"id":"w_o_golden_tongue_6","sort":1057,"kind":"minor","name":"Crit","branch":"Golden Tongue","x":-1522,"y":1368,"links":["w_o_golden_tongue_5"],"req_level":41,"fx":{"crit":0.018},"tags":["Crit"],"ring":"w_o_golden_tongue"},
{"id":"w_o_key_swan_song","sort":1058,"kind":"keystone","name":"Swan Song","branch":"Keystone","x":-1619,"y":1619,"links":["w_p167","w_p168"],"req_level":60,"fx":{"hp_pct":-0.15,"skill_pct":0.3,"double_strike":0.08},"flavor":"Your best song is always the last one."},
{"id":"w_p167","sort":1059,"kind":"travel","name":"Spirit","branch":"Travel","x":-1492,"y":1576,"links":["w_o_legendary_ballad_2"],"req_level":41,"fx":{"a_spi":6}},
{"id":"w_p168","sort":1060,"kind":"travel","name":"Spirit","branch":"Travel","x":-1554,"y":1500,"links":["w_o_golden_tongue_6"],"req_level":41,"fx":{"a_spi":6}},
{"id":"w_o_apex_hunter","sort":1061,"kind":"notable","name":"Apex Hunter","branch":"Apex Hunter","x":-2003,"y":168,"req_level":50,"fx":{"acc":0.03,"crit_dmg":0.2,"ranged_pct":0.14},"tags":["Ranged","Crit"],"ring_fx":{"acc":0.015,"crit_dmg":0.1,"ranged_pct":0.07},"flavor":"Everything in the forest knows your name.","ring_n":6},
{"id":"w_o_apex_hunter_1","sort":1062,"kind":"minor","name":"Ranged","branch":"Apex Hunter","x":-2075,"y":174,"links":["w_o_apex_hunter_6","w_o_apex_hunter"],"req_level":41,"fx":{"ranged_pct":0.05},"tags":["Ranged"],"ring":"w_o_apex_hunter"},
{"id":"w_o_apex_hunter_2","sort":1063,"kind":"minor","name":"Crit","branch":"Apex Hunter","x":-2044,"y":109,"links":["w_o_apex_hunter_1"],"req_level":41,"fx":{"crit":0.018},"tags":["Crit"],"ring":"w_o_apex_hunter"},
{"id":"w_o_apex_hunter_3","sort":1064,"kind":"minor","name":"Ranged","branch":"Apex Hunter","x":-1972,"y":103,"links":["w_o_apex_hunter_2"],"req_level":41,"fx":{"ranged_pct":0.05},"tags":["Ranged"],"ring":"w_o_apex_hunter"},
{"id":"w_o_apex_hunter_4","sort":1065,"kind":"minor","name":"Crit","branch":"Apex Hunter","x":-1931,"y":162,"links":["w_o_apex_hunter_3","w_o_apex_hunter","w_longbow_8"],"req_level":41,"fx":{"crit":0.018},"tags":["Crit"],"ring":"w_o_apex_hunter"},
{"id":"w_o_apex_hunter_5","sort":1066,"kind":"minor","name":"Ranged","branch":"Apex Hunter","x":-1962,"y":227,"links":["w_o_apex_hunter_4"],"req_level":41,"fx":{"ranged_pct":0.05},"tags":["Ranged"],"ring":"w_o_apex_hunter"},
{"id":"w_o_apex_hunter_6","sort":1067,"kind":"minor","name":"Crit","branch":"Apex Hunter","x":-2034,"y":233,"links":["w_o_apex_hunter_5"],"req_level":41,"fx":{"crit":0.018},"tags":["Crit"],"ring":"w_o_apex_hunter"},
{"id":"w_o_ghost_of_the_wilds","sort":1068,"kind":"notable","name":"Ghost of the Wilds","branch":"Ghost of the Wilds","x":-2003,"y":-168,"req_level":50,"fx":{"dodge":0.04,"dmg_poison":0.1,"hunt_speed":0.05},"tags":["Dodge","Poison"],"ring_fx":{"dodge":0.02,"dmg_poison":0.05,"hunt_speed":0.025},"flavor":"Seen once, by the last thing that saw you.","ring_n":6},
{"id":"w_o_ghost_of_the_wilds_1","sort":1069,"kind":"minor","name":"Dodge","branch":"Ghost of the Wilds","x":-2075,"y":-174,"links":["w_o_ghost_of_the_wilds_6","w_o_ghost_of_the_wilds"],"req_level":41,"fx":{"dodge":0.018},"tags":["Dodge"],"ring":"w_o_ghost_of_the_wilds"},
{"id":"w_o_ghost_of_the_wilds_2","sort":1070,"kind":"minor","name":"Poison","branch":"Ghost of the Wilds","x":-2034,"y":-233,"links":["w_o_ghost_of_the_wilds_1"],"req_level":41,"fx":{"dmg_poison":0.06},"tags":["Poison"],"ring":"w_o_ghost_of_the_wilds"},
{"id":"w_o_ghost_of_the_wilds_3","sort":1071,"kind":"minor","name":"Dodge","branch":"Ghost of the Wilds","x":-1962,"y":-227,"links":["w_o_ghost_of_the_wilds_2"],"req_level":41,"fx":{"dodge":0.018},"tags":["Dodge"],"ring":"w_o_ghost_of_the_wilds"},
{"id":"w_o_ghost_of_the_wilds_4","sort":1072,"kind":"minor","name":"Poison","branch":"Ghost of the Wilds","x":-1931,"y":-162,"links":["w_o_ghost_of_the_wilds_3","w_o_ghost_of_the_wilds","w_longbow_2"],"req_level":41,"fx":{"dmg_poison":0.06},"tags":["Poison"],"ring":"w_o_ghost_of_the_wilds"},
{"id":"w_o_ghost_of_the_wilds_5","sort":1073,"kind":"minor","name":"Dodge","branch":"Ghost of the Wilds","x":-1972,"y":-103,"links":["w_o_ghost_of_the_wilds_4"],"req_level":41,"fx":{"dodge":0.018},"tags":["Dodge"],"ring":"w_o_ghost_of_the_wilds"},
{"id":"w_o_ghost_of_the_wilds_6","sort":1074,"kind":"minor","name":"Poison","branch":"Ghost of the Wilds","x":-2044,"y":-109,"links":["w_o_ghost_of_the_wilds_5"],"req_level":41,"fx":{"dmg_poison":0.06},"tags":["Poison"],"ring":"w_o_ghost_of_the_wilds"},
{"id":"w_o_key_one_arrow","sort":1075,"kind":"keystone","name":"One Arrow","branch":"Keystone","x":-2290,"y":0,"links":["w_p169","w_p170"],"req_level":60,"fx":{"crit_dmg":0.6,"first_strike":0.3,"double_strike":-0.2},"flavor":"You only ever needed the one."},
{"id":"w_p169","sort":1076,"kind":"travel","name":"Agility","branch":"Travel","x":-2173,"y":67,"links":["w_o_apex_hunter_2"],"req_level":41,"fx":{"a_agi":6}},
{"id":"w_p170","sort":1077,"kind":"travel","name":"Agility","branch":"Travel","x":-2167,"y":-55,"links":["w_o_ghost_of_the_wilds_6"],"req_level":41,"fx":{"a_agi":6}},
{"id":"w_o_living_wall","sort":1078,"kind":"notable","name":"Living Wall","branch":"Living Wall","x":-1915,"y":-611,"req_level":50,"fx":{"block":0.06,"def_pct":0.14},"tags":["Block","Armor"],"ring_fx":{"block":0.03,"def_pct":0.07},"flavor":"You swore nobody would pass.","ring_n":6},
{"id":"w_o_living_wall_1","sort":1079,"kind":"minor","name":"Block","branch":"Living Wall","x":-1983,"y":-633,"links":["w_o_living_wall_6","w_o_living_wall"],"req_level":41,"fx":{"block":0.025},"tags":["Block"],"ring":"w_o_living_wall"},
{"id":"w_o_living_wall_2","sort":1080,"kind":"minor","name":"Armor","branch":"Living Wall","x":-1930,"y":-681,"links":["w_o_living_wall_1"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_living_wall"},
{"id":"w_o_living_wall_3","sort":1081,"kind":"minor","name":"Block","branch":"Living Wall","x":-1862,"y":-660,"links":["w_o_living_wall_2"],"req_level":41,"fx":{"block":0.025},"tags":["Block"],"ring":"w_o_living_wall"},
{"id":"w_o_living_wall_4","sort":1082,"kind":"minor","name":"Armor","branch":"Living Wall","x":-1846,"y":-589,"links":["w_o_living_wall_3","w_o_living_wall","w_kept_promise_8"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_living_wall"},
{"id":"w_o_living_wall_5","sort":1083,"kind":"minor","name":"Block","branch":"Living Wall","x":-1900,"y":-541,"links":["w_o_living_wall_4"],"req_level":41,"fx":{"block":0.025},"tags":["Block"],"ring":"w_o_living_wall"},
{"id":"w_o_living_wall_6","sort":1084,"kind":"minor","name":"Armor","branch":"Living Wall","x":-1968,"y":-563,"links":["w_o_living_wall_5"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_living_wall"},
{"id":"w_o_judges_hand","sort":1085,"kind":"notable","name":"Judge's Hand","branch":"Judge's Hand","x":-1786,"y":-922,"req_level":50,"fx":{"melee_pct":0.14,"boss_pct":0.08},"tags":["Melee","Physical"],"ring_fx":{"melee_pct":0.07,"boss_pct":0.04},"flavor":"The sentence was read out years ago.","ring_n":6},
{"id":"w_o_judges_hand_1","sort":1086,"kind":"minor","name":"Melee","branch":"Judge's Hand","x":-1850,"y":-955,"links":["w_o_judges_hand_6","w_o_judges_hand"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_judges_hand"},
{"id":"w_o_judges_hand_2","sort":1087,"kind":"minor","name":"Physical","branch":"Judge's Hand","x":-1790,"y":-994,"links":["w_o_judges_hand_1"],"req_level":41,"fx":{"dmg_physical":0.063},"tags":["Physical"],"ring":"w_o_judges_hand"},
{"id":"w_o_judges_hand_3","sort":1088,"kind":"minor","name":"Melee","branch":"Judge's Hand","x":-1726,"y":-961,"links":["w_o_judges_hand_2"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_judges_hand"},
{"id":"w_o_judges_hand_4","sort":1089,"kind":"minor","name":"Physical","branch":"Judge's Hand","x":-1722,"y":-889,"links":["w_o_judges_hand_3","w_o_judges_hand","w_kept_promise_2"],"req_level":41,"fx":{"dmg_physical":0.063},"tags":["Physical"],"ring":"w_o_judges_hand"},
{"id":"w_o_judges_hand_5","sort":1090,"kind":"minor","name":"Melee","branch":"Judge's Hand","x":-1783,"y":-850,"links":["w_o_judges_hand_4"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_judges_hand"},
{"id":"w_o_judges_hand_6","sort":1091,"kind":"minor","name":"Physical","branch":"Judge's Hand","x":-1847,"y":-883,"links":["w_o_judges_hand_5"],"req_level":41,"fx":{"dmg_physical":0.063},"tags":["Physical"],"ring":"w_o_judges_hand"},
{"id":"w_o_key_final_oath","sort":1092,"kind":"keystone","name":"Final Oath","branch":"Keystone","x":-2116,"y":-876,"links":["w_p171","w_p172"],"req_level":60,"fx":{"boss_pct":0.3,"melee_pct":0.15,"dodge":-0.15},"flavor":"One of you will not walk away. You swore it."},
{"id":"w_p171","sort":1093,"kind":"travel","name":"Resolve","branch":"Travel","x":-2034,"y":-768,"links":["w_o_living_wall_2"],"req_level":41,"fx":{"a_res":6}},
{"id":"w_p172","sort":1094,"kind":"travel","name":"Resolve","branch":"Travel","x":-1982,"y":-895,"links":["w_o_judges_hand_6"],"req_level":41,"fx":{"a_res":6}},
{"id":"w_o_diamond_body","sort":1095,"kind":"notable","name":"Diamond Body","branch":"Diamond Body","x":-1535,"y":-1297,"req_level":50,"fx":{"hp_pct":0.08,"def_pct":0.14,"unarmed":0.06},"tags":["Armor","Life"],"ring_fx":{"hp_pct":0.04,"def_pct":0.07,"unarmed":0.03},"flavor":"A blade rings off the skin like a bell.","ring_n":6},
{"id":"w_o_diamond_body_1","sort":1096,"kind":"minor","name":"Armor","branch":"Diamond Body","x":-1590,"y":-1344,"links":["w_o_diamond_body_6","w_o_diamond_body"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_diamond_body"},
{"id":"w_o_diamond_body_2","sort":1097,"kind":"minor","name":"Life","branch":"Diamond Body","x":-1522,"y":-1368,"links":["w_o_diamond_body_1"],"req_level":41,"fx":{"hp_pct":0.05},"tags":["Life"],"ring":"w_o_diamond_body"},
{"id":"w_o_diamond_body_3","sort":1098,"kind":"minor","name":"Armor","branch":"Diamond Body","x":-1467,"y":-1322,"links":["w_o_diamond_body_2"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_diamond_body"},
{"id":"w_o_diamond_body_4","sort":1099,"kind":"minor","name":"Life","branch":"Diamond Body","x":-1480,"y":-1251,"links":["w_o_diamond_body_3","w_o_diamond_body","w_empty_hand_8"],"req_level":41,"fx":{"hp_pct":0.05},"tags":["Life"],"ring":"w_o_diamond_body"},
{"id":"w_o_diamond_body_5","sort":1100,"kind":"minor","name":"Armor","branch":"Diamond Body","x":-1548,"y":-1227,"links":["w_o_diamond_body_4"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_diamond_body"},
{"id":"w_o_diamond_body_6","sort":1101,"kind":"minor","name":"Life","branch":"Diamond Body","x":-1603,"y":-1273,"links":["w_o_diamond_body_5"],"req_level":41,"fx":{"hp_pct":0.05},"tags":["Life"],"ring":"w_o_diamond_body"},
{"id":"w_o_thousand_hands","sort":1102,"kind":"notable","name":"Thousand Hands","branch":"Thousand Hands","x":-1297,"y":-1535,"req_level":50,"fx":{"dodge":0.02,"unarmed":0.12,"double_strike":0.06},"tags":["Melee","Dodge"],"ring_fx":{"dodge":0.01,"unarmed":0.06,"double_strike":0.03},"flavor":"They counted nine hundred. They were wrong.","ring_n":6},
{"id":"w_o_thousand_hands_1","sort":1103,"kind":"minor","name":"Melee","branch":"Thousand Hands","x":-1344,"y":-1590,"links":["w_o_thousand_hands_6","w_o_thousand_hands"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_thousand_hands"},
{"id":"w_o_thousand_hands_2","sort":1104,"kind":"minor","name":"Dodge","branch":"Thousand Hands","x":-1273,"y":-1603,"links":["w_o_thousand_hands_1"],"req_level":41,"fx":{"dodge":0.018},"tags":["Dodge"],"ring":"w_o_thousand_hands"},
{"id":"w_o_thousand_hands_3","sort":1105,"kind":"minor","name":"Melee","branch":"Thousand Hands","x":-1227,"y":-1548,"links":["w_o_thousand_hands_2"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_thousand_hands"},
{"id":"w_o_thousand_hands_4","sort":1106,"kind":"minor","name":"Dodge","branch":"Thousand Hands","x":-1251,"y":-1480,"links":["w_o_thousand_hands_3","w_o_thousand_hands","w_empty_hand_2"],"req_level":41,"fx":{"dodge":0.018},"tags":["Dodge"],"ring":"w_o_thousand_hands"},
{"id":"w_o_thousand_hands_5","sort":1107,"kind":"minor","name":"Melee","branch":"Thousand Hands","x":-1322,"y":-1467,"links":["w_o_thousand_hands_4"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_thousand_hands"},
{"id":"w_o_thousand_hands_6","sort":1108,"kind":"minor","name":"Dodge","branch":"Thousand Hands","x":-1368,"y":-1522,"links":["w_o_thousand_hands_5"],"req_level":41,"fx":{"dodge":0.018},"tags":["Dodge"],"ring":"w_o_thousand_hands"},
{"id":"w_o_key_perfect_emptiness","sort":1109,"kind":"keystone","name":"Perfect Emptiness","branch":"Keystone","x":-1619,"y":-1619,"links":["w_p173","w_p174"],"req_level":60,"fx":{"dodge":0.08,"def_pct":-0.25,"double_strike":0.1},"flavor":"Nothing to hit. Nothing to hold. Nothing."},
{"id":"w_p173","sort":1110,"kind":"travel","name":"Dexterity","branch":"Travel","x":-1582,"y":-1489,"links":["w_o_diamond_body_2"],"req_level":41,"fx":{"a_dex":6}},
{"id":"w_p174","sort":1111,"kind":"travel","name":"Dexterity","branch":"Travel","x":-1497,"y":-1562,"links":["w_o_thousand_hands_6"],"req_level":41,"fx":{"a_dex":6}},
{"id":"w_o_war_council","sort":1112,"kind":"notable","name":"War Council","branch":"War Council","x":-922,"y":-1786,"req_level":50,"fx":{"ally_dmg":0.12,"ally_hp":0.1},"tags":["Party","Recovery"],"ring_fx":{"ally_dmg":0.06,"ally_hp":0.05},"flavor":"Everyone at this table came back.","ring_n":6},
{"id":"w_o_war_council_1","sort":1113,"kind":"minor","name":"Party","branch":"War Council","x":-955,"y":-1850,"links":["w_o_war_council_6","w_o_war_council"],"req_level":41,"fx":{"heal_power":0.05},"tags":["Party"],"ring":"w_o_war_council"},
{"id":"w_o_war_council_2","sort":1114,"kind":"minor","name":"Recovery","branch":"War Council","x":-883,"y":-1847,"links":["w_o_war_council_1"],"req_level":41,"fx":{"regen":0.003},"tags":["Recovery"],"ring":"w_o_war_council"},
{"id":"w_o_war_council_3","sort":1115,"kind":"minor","name":"Party","branch":"War Council","x":-850,"y":-1783,"links":["w_o_war_council_2"],"req_level":41,"fx":{"heal_power":0.05},"tags":["Party"],"ring":"w_o_war_council"},
{"id":"w_o_war_council_4","sort":1116,"kind":"minor","name":"Recovery","branch":"War Council","x":-889,"y":-1722,"links":["w_o_war_council_3","w_o_war_council","w_battle_standard_8"],"req_level":41,"fx":{"regen":0.003},"tags":["Recovery"],"ring":"w_o_war_council"},
{"id":"w_o_war_council_5","sort":1117,"kind":"minor","name":"Party","branch":"War Council","x":-961,"y":-1726,"links":["w_o_war_council_4"],"req_level":41,"fx":{"heal_power":0.05},"tags":["Party"],"ring":"w_o_war_council"},
{"id":"w_o_war_council_6","sort":1118,"kind":"minor","name":"Recovery","branch":"War Council","x":-994,"y":-1790,"links":["w_o_war_council_5"],"req_level":41,"fx":{"regen":0.003},"tags":["Recovery"],"ring":"w_o_war_council"},
{"id":"w_o_iron_column","sort":1119,"kind":"notable","name":"Iron Column","branch":"Iron Column","x":-611,"y":-1915,"req_level":50,"fx":{"melee_pct":0.12,"block":0.05},"tags":["Melee","Block"],"ring_fx":{"melee_pct":0.06,"block":0.025},"flavor":"It only goes forward.","ring_n":6},
{"id":"w_o_iron_column_1","sort":1120,"kind":"minor","name":"Melee","branch":"Iron Column","x":-633,"y":-1983,"links":["w_o_iron_column_6","w_o_iron_column"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_iron_column"},
{"id":"w_o_iron_column_2","sort":1121,"kind":"minor","name":"Block","branch":"Iron Column","x":-563,"y":-1968,"links":["w_o_iron_column_1"],"req_level":41,"fx":{"block":0.025},"tags":["Block"],"ring":"w_o_iron_column"},
{"id":"w_o_iron_column_3","sort":1122,"kind":"minor","name":"Melee","branch":"Iron Column","x":-541,"y":-1900,"links":["w_o_iron_column_2"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_iron_column"},
{"id":"w_o_iron_column_4","sort":1123,"kind":"minor","name":"Block","branch":"Iron Column","x":-589,"y":-1846,"links":["w_o_iron_column_3","w_o_iron_column","w_battle_standard_2"],"req_level":41,"fx":{"block":0.025},"tags":["Block"],"ring":"w_o_iron_column"},
{"id":"w_o_iron_column_5","sort":1124,"kind":"minor","name":"Melee","branch":"Iron Column","x":-660,"y":-1862,"links":["w_o_iron_column_4"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_iron_column"},
{"id":"w_o_iron_column_6","sort":1125,"kind":"minor","name":"Block","branch":"Iron Column","x":-681,"y":-1930,"links":["w_o_iron_column_5"],"req_level":41,"fx":{"block":0.025},"tags":["Block"],"ring":"w_o_iron_column"},
{"id":"w_o_key_crown_of_banners","sort":1126,"kind":"keystone","name":"Crown of Banners","branch":"Keystone","x":-876,"y":-2116,"links":["w_p175","w_p176"],"req_level":60,"fx":{"ally_dmg":0.3,"heal_power":0.15,"atk_pct":-0.1},"flavor":"Forty flags behind you, and one voice in front."},
{"id":"w_p175","sort":1127,"kind":"travel","name":"Spirit","branch":"Travel","x":-861,"y":-1981,"links":["w_o_war_council_2"],"req_level":41,"fx":{"a_spi":6}},
{"id":"w_p176","sort":1128,"kind":"travel","name":"Spirit","branch":"Travel","x":-773,"y":-2029,"links":["w_o_iron_column_6"],"req_level":41,"fx":{"a_spi":6}},
{"id":"w_o_wildwall","sort":1129,"kind":"notable","name":"Wildwall","branch":"Wildwall","x":423,"y":-2128,"req_level":55,"fx":{"regen":0.002,"hp_pct":0.08,"def_pct":0.08},"tags":["Life","Armor"],"ring_fx":{"regen":0.001,"hp_pct":0.04,"def_pct":0.04},"flavor":"Bark and iron, grown together.","ring_n":6},
{"id":"w_o_wildwall_1","sort":1130,"kind":"minor","name":"Life","branch":"Wildwall","x":437,"y":-2199,"links":["w_o_wildwall_6","w_o_wildwall"],"req_level":41,"fx":{"hp_pct":0.05},"tags":["Life"],"ring":"w_o_wildwall"},
{"id":"w_o_wildwall_2","sort":1131,"kind":"minor","name":"Armor","branch":"Wildwall","x":492,"y":-2151,"links":["w_o_wildwall_1"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_wildwall"},
{"id":"w_o_wildwall_3","sort":1132,"kind":"minor","name":"Life","branch":"Wildwall","x":477,"y":-2081,"links":["w_o_wildwall_2","w_o_thousand_faces_6"],"req_level":41,"fx":{"hp_pct":0.05},"tags":["Life"],"ring":"w_o_wildwall"},
{"id":"w_o_wildwall_4","sort":1133,"kind":"minor","name":"Armor","branch":"Wildwall","x":409,"y":-2058,"links":["w_o_wildwall_3","w_o_wildwall"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_wildwall"},
{"id":"w_o_wildwall_5","sort":1134,"kind":"minor","name":"Life","branch":"Wildwall","x":355,"y":-2105,"links":["w_o_wildwall_4","w_o_giants_reach_2"],"req_level":41,"fx":{"hp_pct":0.05},"tags":["Life"],"ring":"w_o_wildwall"},
{"id":"w_o_wildwall_6","sort":1135,"kind":"minor","name":"Armor","branch":"Wildwall","x":369,"y":-2176,"links":["w_o_wildwall_5"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_wildwall"},
{"id":"w_o_grave_garden","sort":1136,"kind":"notable","name":"Grave Garden","branch":"Grave Garden","x":2128,"y":-423,"req_level":55,"fx":{"dmg_poison":0.08,"summon_dmg":0.08},"tags":["Poison","Summon"],"ring_fx":{"dmg_poison":0.04,"summon_dmg":0.04},"flavor":"Plant the dead. Something always comes up.","ring_n":6},
{"id":"w_o_grave_garden_1","sort":1137,"kind":"minor","name":"Poison","branch":"Grave Garden","x":2199,"y":-437,"links":["w_o_grave_garden_6","w_o_grave_garden"],"req_level":41,"fx":{"dmg_poison":0.06},"tags":["Poison"],"ring":"w_o_grave_garden"},
{"id":"w_o_grave_garden_2","sort":1138,"kind":"minor","name":"Summon","branch":"Grave Garden","x":2176,"y":-369,"links":["w_o_grave_garden_1"],"req_level":41,"fx":{"summon_dmg":0.075},"tags":["Summon"],"ring":"w_o_grave_garden"},
{"id":"w_o_grave_garden_3","sort":1139,"kind":"minor","name":"Poison","branch":"Grave Garden","x":2105,"y":-355,"links":["w_o_grave_garden_2","w_o_legion_unending_6"],"req_level":41,"fx":{"dmg_poison":0.06},"tags":["Poison"],"ring":"w_o_grave_garden"},
{"id":"w_o_grave_garden_4","sort":1140,"kind":"minor","name":"Summon","branch":"Grave Garden","x":2058,"y":-409,"links":["w_o_grave_garden_3","w_o_grave_garden"],"req_level":41,"fx":{"summon_dmg":0.075},"tags":["Summon"],"ring":"w_o_grave_garden"},
{"id":"w_o_grave_garden_5","sort":1141,"kind":"minor","name":"Poison","branch":"Grave Garden","x":2081,"y":-477,"links":["w_o_grave_garden_4","w_o_deep_midnight_2"],"req_level":41,"fx":{"dmg_poison":0.06},"tags":["Poison"],"ring":"w_o_grave_garden"},
{"id":"w_o_grave_garden_6","sort":1142,"kind":"minor","name":"Summon","branch":"Grave Garden","x":2151,"y":-492,"links":["w_o_grave_garden_5"],"req_level":41,"fx":{"summon_dmg":0.075},"tags":["Summon"],"ring":"w_o_grave_garden"},
{"id":"w_o_forbidden_script","sort":1143,"kind":"notable","name":"Forbidden Script","branch":"Forbidden Script","x":1804,"y":1206,"req_level":55,"fx":{"spell_pct":0.06,"dmg_shadow":0.08},"tags":["Shadow","Spell"],"ring_fx":{"spell_pct":0.03,"dmg_shadow":0.04},"flavor":"Written on bone, read by candle.","ring_n":6},
{"id":"w_o_forbidden_script_1","sort":1144,"kind":"minor","name":"Shadow","branch":"Forbidden Script","x":1864,"y":1246,"links":["w_o_forbidden_script_6","w_o_forbidden_script"],"req_level":41,"fx":{"dmg_shadow":0.06},"tags":["Shadow"],"ring":"w_o_forbidden_script"},
{"id":"w_o_forbidden_script_2","sort":1145,"kind":"minor","name":"Spell","branch":"Forbidden Script","x":1800,"y":1277,"links":["w_o_forbidden_script_1"],"req_level":41,"fx":{"spell_pct":0.05},"tags":["Spell"],"ring":"w_o_forbidden_script"},
{"id":"w_o_forbidden_script_3","sort":1146,"kind":"minor","name":"Shadow","branch":"Forbidden Script","x":1740,"y":1237,"links":["w_o_forbidden_script_2","w_o_archmages_well_6"],"req_level":41,"fx":{"dmg_shadow":0.06},"tags":["Shadow"],"ring":"w_o_forbidden_script"},
{"id":"w_o_forbidden_script_4","sort":1147,"kind":"minor","name":"Spell","branch":"Forbidden Script","x":1744,"y":1166,"links":["w_o_forbidden_script_3","w_o_forbidden_script"],"req_level":41,"fx":{"spell_pct":0.05},"tags":["Spell"],"ring":"w_o_forbidden_script"},
{"id":"w_o_forbidden_script_5","sort":1148,"kind":"minor","name":"Shadow","branch":"Forbidden Script","x":1809,"y":1134,"links":["w_o_forbidden_script_4","w_o_steam_lord_2"],"req_level":41,"fx":{"dmg_shadow":0.06},"tags":["Shadow"],"ring":"w_o_forbidden_script"},
{"id":"w_o_forbidden_script_6","sort":1149,"kind":"minor","name":"Spell","branch":"Forbidden Script","x":1869,"y":1174,"links":["w_o_forbidden_script_5"],"req_level":41,"fx":{"spell_pct":0.05},"tags":["Spell"],"ring":"w_o_forbidden_script"},
{"id":"w_o_cathedral_runes","sort":1150,"kind":"notable","name":"Cathedral Runes","branch":"Cathedral Runes","x":423,"y":2128,"req_level":55,"fx":{"res_all":0.05,"dmg_arcane":0.08},"tags":["Arcane","Resist"],"ring_fx":{"res_all":0.025,"dmg_arcane":0.04},"flavor":"The old chapels were never only chapels.","ring_n":6},
{"id":"w_o_cathedral_runes_1","sort":1151,"kind":"minor","name":"Arcane","branch":"Cathedral Runes","x":437,"y":2199,"links":["w_o_cathedral_runes_6","w_o_cathedral_runes"],"req_level":41,"fx":{"dmg_arcane":0.06},"tags":["Arcane"],"ring":"w_o_cathedral_runes"},
{"id":"w_o_cathedral_runes_2","sort":1152,"kind":"minor","name":"Resist","branch":"Cathedral Runes","x":369,"y":2176,"links":["w_o_cathedral_runes_1"],"req_level":41,"fx":{"res_all":0.035},"tags":["Resist"],"ring":"w_o_cathedral_runes"},
{"id":"w_o_cathedral_runes_3","sort":1153,"kind":"minor","name":"Arcane","branch":"Cathedral Runes","x":355,"y":2105,"links":["w_o_cathedral_runes_2","w_o_saints_halo_6"],"req_level":41,"fx":{"dmg_arcane":0.06},"tags":["Arcane"],"ring":"w_o_cathedral_runes"},
{"id":"w_o_cathedral_runes_4","sort":1154,"kind":"minor","name":"Resist","branch":"Cathedral Runes","x":409,"y":2058,"links":["w_o_cathedral_runes_3","w_o_cathedral_runes"],"req_level":41,"fx":{"res_all":0.035},"tags":["Resist"],"ring":"w_o_cathedral_runes"},
{"id":"w_o_cathedral_runes_5","sort":1155,"kind":"minor","name":"Arcane","branch":"Cathedral Runes","x":477,"y":2081,"links":["w_o_cathedral_runes_4","w_o_second_sight_2"],"req_level":41,"fx":{"dmg_arcane":0.06},"tags":["Arcane"],"ring":"w_o_cathedral_runes"},
{"id":"w_o_cathedral_runes_6","sort":1156,"kind":"minor","name":"Resist","branch":"Cathedral Runes","x":492,"y":2151,"links":["w_o_cathedral_runes_5"],"req_level":41,"fx":{"res_all":0.035},"tags":["Resist"],"ring":"w_o_cathedral_runes"},
{"id":"w_o_choir_of_ages","sort":1157,"kind":"notable","name":"Choir of Ages","branch":"Choir of Ages","x":-1206,"y":1804,"req_level":55,"fx":{"ally_dmg":0.06,"heal_power":0.1},"tags":["Song","Party"],"ring_fx":{"ally_dmg":0.03,"heal_power":0.05},"flavor":"Every voice that ever sang here sings again.","ring_n":6},
{"id":"w_o_choir_of_ages_1","sort":1158,"kind":"minor","name":"Song","branch":"Choir of Ages","x":-1246,"y":1864,"links":["w_o_choir_of_ages_6","w_o_choir_of_ages"],"req_level":41,"fx":{"skill_pct":0.04,"heal_power":0.04},"tags":["Song"],"ring":"w_o_choir_of_ages"},
{"id":"w_o_choir_of_ages_2","sort":1159,"kind":"minor","name":"Party","branch":"Choir of Ages","x":-1277,"y":1800,"links":["w_o_choir_of_ages_1"],"req_level":41,"fx":{"heal_power":0.05},"tags":["Party"],"ring":"w_o_choir_of_ages"},
{"id":"w_o_choir_of_ages_3","sort":1160,"kind":"minor","name":"Song","branch":"Choir of Ages","x":-1237,"y":1740,"links":["w_o_choir_of_ages_2","w_o_legendary_ballad_6"],"req_level":41,"fx":{"skill_pct":0.04,"heal_power":0.04},"tags":["Song"],"ring":"w_o_choir_of_ages"},
{"id":"w_o_choir_of_ages_4","sort":1161,"kind":"minor","name":"Party","branch":"Choir of Ages","x":-1166,"y":1744,"links":["w_o_choir_of_ages_3","w_o_choir_of_ages"],"req_level":41,"fx":{"heal_power":0.05},"tags":["Party"],"ring":"w_o_choir_of_ages"},
{"id":"w_o_choir_of_ages_5","sort":1162,"kind":"minor","name":"Song","branch":"Choir of Ages","x":-1134,"y":1809,"links":["w_o_choir_of_ages_4","w_o_sands_of_ages_2"],"req_level":41,"fx":{"skill_pct":0.04,"heal_power":0.04},"tags":["Song"],"ring":"w_o_choir_of_ages"},
{"id":"w_o_choir_of_ages_6","sort":1163,"kind":"minor","name":"Party","branch":"Choir of Ages","x":-1174,"y":1869,"links":["w_o_choir_of_ages_5"],"req_level":41,"fx":{"heal_power":0.05},"tags":["Party"],"ring":"w_o_choir_of_ages"},
{"id":"w_o_shadow_dance","sort":1164,"kind":"notable","name":"Shadow Dance","branch":"Shadow Dance","x":-2128,"y":-423,"req_level":55,"fx":{"crit":0.03,"dodge":0.03},"tags":["Dodge","Crit"],"ring_fx":{"crit":0.015,"dodge":0.015},"flavor":"Two steps where they saw one.","ring_n":6},
{"id":"w_o_shadow_dance_1","sort":1165,"kind":"minor","name":"Dodge","branch":"Shadow Dance","x":-2199,"y":-437,"links":["w_o_shadow_dance_6","w_o_shadow_dance"],"req_level":41,"fx":{"dodge":0.018},"tags":["Dodge"],"ring":"w_o_shadow_dance"},
{"id":"w_o_shadow_dance_2","sort":1166,"kind":"minor","name":"Crit","branch":"Shadow Dance","x":-2151,"y":-492,"links":["w_o_shadow_dance_1"],"req_level":41,"fx":{"crit":0.018},"tags":["Crit"],"ring":"w_o_shadow_dance"},
{"id":"w_o_shadow_dance_3","sort":1167,"kind":"minor","name":"Dodge","branch":"Shadow Dance","x":-2081,"y":-477,"links":["w_o_shadow_dance_2","w_o_living_wall_6"],"req_level":41,"fx":{"dodge":0.018},"tags":["Dodge"],"ring":"w_o_shadow_dance"},
{"id":"w_o_shadow_dance_4","sort":1168,"kind":"minor","name":"Crit","branch":"Shadow Dance","x":-2058,"y":-409,"links":["w_o_shadow_dance_3","w_o_shadow_dance"],"req_level":41,"fx":{"crit":0.018},"tags":["Crit"],"ring":"w_o_shadow_dance"},
{"id":"w_o_shadow_dance_5","sort":1169,"kind":"minor","name":"Dodge","branch":"Shadow Dance","x":-2105,"y":-355,"links":["w_o_shadow_dance_4","w_o_ghost_of_the_wilds_2"],"req_level":41,"fx":{"dodge":0.018},"tags":["Dodge"],"ring":"w_o_shadow_dance"},
{"id":"w_o_shadow_dance_6","sort":1170,"kind":"minor","name":"Crit","branch":"Shadow Dance","x":-2176,"y":-369,"links":["w_o_shadow_dance_5"],"req_level":41,"fx":{"crit":0.018},"tags":["Crit"],"ring":"w_o_shadow_dance"},
{"id":"w_o_iron_discipline","sort":1171,"kind":"notable","name":"Iron Discipline","branch":"Iron Discipline","x":-423,"y":-2128,"req_level":55,"fx":{"def_pct":0.06,"boss_pct":0.05,"melee_pct":0.08},"tags":["Melee","Armor"],"ring_fx":{"def_pct":0.03,"boss_pct":0.025,"melee_pct":0.04},"flavor":"Barracks and monastery both wake before dawn.","ring_n":6},
{"id":"w_o_iron_discipline_1","sort":1172,"kind":"minor","name":"Melee","branch":"Iron Discipline","x":-437,"y":-2199,"links":["w_o_iron_discipline_6","w_o_iron_discipline"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_iron_discipline"},
{"id":"w_o_iron_discipline_2","sort":1173,"kind":"minor","name":"Armor","branch":"Iron Discipline","x":-369,"y":-2176,"links":["w_o_iron_discipline_1"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_iron_discipline"},
{"id":"w_o_iron_discipline_3","sort":1174,"kind":"minor","name":"Melee","branch":"Iron Discipline","x":-355,"y":-2105,"links":["w_o_iron_discipline_2","w_o_bastion_eternal_6"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_iron_discipline"},
{"id":"w_o_iron_discipline_4","sort":1175,"kind":"minor","name":"Armor","branch":"Iron Discipline","x":-409,"y":-2058,"links":["w_o_iron_discipline_3","w_o_iron_discipline"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_iron_discipline"},
{"id":"w_o_iron_discipline_5","sort":1176,"kind":"minor","name":"Melee","branch":"Iron Discipline","x":-477,"y":-2081,"links":["w_o_iron_discipline_4","w_o_iron_column_2"],"req_level":41,"fx":{"melee_pct":0.05},"tags":["Melee"],"ring":"w_o_iron_discipline"},
{"id":"w_o_iron_discipline_6","sort":1177,"kind":"minor","name":"Armor","branch":"Iron Discipline","x":-492,"y":-2151,"links":["w_o_iron_discipline_5"],"req_level":41,"fx":{"def_pct":0.075},"tags":["Armor"],"ring":"w_o_iron_discipline"},
{"id":"w_o_storm_fletching","sort":1178,"kind":"notable","name":"Storm Fletching","branch":"Storm Fletching","x":-1931,"y":800,"req_level":55,"fx":{"ranged_pct":0.06,"dmg_lightning":0.08},"tags":["Ranged","Lightning"],"ring_fx":{"ranged_pct":0.03,"dmg_lightning":0.04},"flavor":"Feathers taken from a thunderbird.","ring_n":6},
{"id":"w_o_storm_fletching_1","sort":1179,"kind":"minor","name":"Ranged","branch":"Storm Fletching","x":-1997,"y":827,"links":["w_o_storm_fletching_6","w_o_storm_fletching"],"req_level":41,"fx":{"ranged_pct":0.05},"tags":["Ranged"],"ring":"w_o_storm_fletching"},
{"id":"w_o_storm_fletching_2","sort":1180,"kind":"minor","name":"Lightning","branch":"Storm Fletching","x":-1988,"y":756,"links":["w_o_storm_fletching_1"],"req_level":41,"fx":{"dmg_lightning":0.06},"tags":["Lightning"],"ring":"w_o_storm_fletching"},
{"id":"w_o_storm_fletching_3","sort":1181,"kind":"minor","name":"Ranged","branch":"Storm Fletching","x":-1922,"y":728,"links":["w_o_storm_fletching_2","w_p182"],"req_level":41,"fx":{"ranged_pct":0.05},"tags":["Ranged"],"ring":"w_o_storm_fletching"},
{"id":"w_o_storm_fletching_4","sort":1182,"kind":"minor","name":"Lightning","branch":"Storm Fletching","x":-1864,"y":772,"links":["w_o_storm_fletching_3","w_o_storm_fletching"],"req_level":41,"fx":{"dmg_lightning":0.06},"tags":["Lightning"],"ring":"w_o_storm_fletching"},
{"id":"w_o_storm_fletching_5","sort":1183,"kind":"minor","name":"Ranged","branch":"Storm Fletching","x":-1874,"y":844,"links":["w_o_storm_fletching_4","w_p179"],"req_level":41,"fx":{"ranged_pct":0.05},"tags":["Ranged"],"ring":"w_o_storm_fletching"},
{"id":"w_o_storm_fletching_6","sort":1184,"kind":"minor","name":"Lightning","branch":"Storm Fletching","x":-1940,"y":871,"links":["w_o_storm_fletching_5"],"req_level":41,"fx":{"dmg_lightning":0.06},"tags":["Lightning"],"ring":"w_o_storm_fletching"},
{"id":"w_p177","sort":1185,"kind":"travel","name":"Spirit","branch":"Travel","x":-1606,"y":1111,"links":["w_o_golden_tongue_3"],"req_level":41,"fx":{"a_spi":6}},
{"id":"w_p178","sort":1186,"kind":"travel","name":"Dexterity","branch":"Travel","x":-1680,"y":1009,"links":["w_p177"],"req_level":41,"fx":{"a_dex":6}},
{"id":"w_p179","sort":1187,"kind":"travel","name":"Spirit","branch":"Travel","x":-1769,"y":920,"links":["w_p178"],"req_level":41,"fx":{"a_spi":6}},
{"id":"w_p180","sort":1188,"kind":"travel","name":"Agility","branch":"Travel","x":-1977,"y":355,"links":["w_o_apex_hunter_5"],"req_level":41,"fx":{"a_agi":6}},
{"id":"w_p181","sort":1189,"kind":"travel","name":"Dexterity","branch":"Travel","x":-1976,"y":481,"links":["w_p180"],"req_level":41,"fx":{"a_dex":6}},
{"id":"w_p182","sort":1190,"kind":"travel","name":"Agility","branch":"Travel","x":-1957,"y":605,"links":["w_p181"],"req_level":41,"fx":{"a_agi":6}}
]$web$);

-- Where every hero stood, before the ground moves. Only once: a re-run just refreshes the nodes.
drop table if exists web_own;
create temp table web_own as
  select cp.character_id, cp.perk_id from public.character_perks cp join public.perks p on p.id = cp.perk_id
   where p.class = 'web' and p.kind <> 'start' and not exists (select 1 from public.perks where id = 'w_start_mimic');
delete from public.character_perks cp where exists (select 1 from web_own o where o.character_id = cp.character_id and o.perk_id = cp.perk_id);

insert into public.perks (id, tier, sort, name, flavor, effect, per_rank, max_rank, class, branch, kind, x, y, links, req_level, rule, rule_key, tags, fx,
                          start_class, sigil, req_start, ring, ring_fx, ring_n, fork, gate, grow)
select id, 1, sort, name, flavor, 'multi', 0, 1, 'web', branch, kind, x, y, coalesce(links, '{}'), coalesce(req_level, 1), rule, rule_key, coalesce(tags, '{}'), coalesce(fx, '{}'),
       start_class, sigil, req_start, ring, ring_fx, ring_n, fork, gate, grow from web_new
on conflict (id) do update set sort = excluded.sort, name = excluded.name, flavor = excluded.flavor, branch = excluded.branch, kind = excluded.kind, x = excluded.x, y = excluded.y,
  links = excluded.links, req_level = excluded.req_level, rule = excluded.rule, rule_key = excluded.rule_key, tags = excluded.tags, fx = excluded.fx, start_class = excluded.start_class,
  sigil = excluded.sigil, req_start = excluded.req_start, ring = excluded.ring, ring_fx = excluded.ring_fx, ring_n = excluded.ring_n, fork = excluded.fork, gate = excluded.gate, grow = excluded.grow;
-- Roads that are no longer there. (A re-run never takes a node somebody owns.)
delete from public.perks p where p.class = 'web' and not exists (select 1 from web_new n where n.id = p.id)
   and not exists (select 1 from public.character_perks cp where cp.perk_id = p.id);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What a hero has done (growing nodes)
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.hero_deeds (
  character_id uuid primary key references public.characters (id) on delete cascade,
  d jsonb not null default '{}');   -- wins, night, boss, party (won fights), blows (taken), combos
alter table public.hero_deeds enable row level security;   -- no policy: get_my_state() tells a hero their own
revoke all on public.hero_deeds from anon, authenticated;

/* How far a growing node is grown: 0 to 1, in whole steps. */
create or replace function public.grow_part(d jsonb, g jsonb) returns numeric
language plpgsql immutable as $$
begin
  if g is null then return 1; end if;
  return floor(least(1, coalesce((d ->> (g ->> 'deed'))::numeric, 0) / greatest(1, (g ->> 'goal')::numeric)) * (g ->> 'steps')::numeric) / (g ->> 'steps')::numeric;
end $$;

create or replace function public.deeds_add(cid uuid, o jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if cid is null or o is null or o = '{}'::jsonb then return; end if;
  insert into public.hero_deeds as h (character_id, d) values (cid, o)
  on conflict (character_id) do update set d = h.d || (
    select jsonb_object_agg(e.key, least(1000000000, coalesce((h.d ->> e.key)::bigint, 0) + e.value::bigint)) from jsonb_each_text(excluded.d) e);
end $$;

/* A won fight counts for what grows. The fight itself keeps the tally of combos and blows in h_state.tl. */
create or replace function public.battle_deeds() returns trigger
language plpgsql security definer set search_path = public as $$
declare tl jsonb := coalesce(new.h_state -> 'tl', '{}'::jsonb); o jsonb := '{"wins": 1}';
begin
  if new.character_id is null or old.status <> 'active' or new.status <> 'won' then return new; end if;
  if public.world_night(now()) then o := o || '{"night": 1}'; end if;
  if new.kind = 'boss' then o := o || '{"boss": 1}'; end if;
  if new.group_id is not null then o := o || '{"party": 1}'; end if;
  if tl ? 'b' then o := o || jsonb_build_object('blows', tl -> 'b'); end if;
  if tl ? 'c' then o := o || jsonb_build_object('combos', tl -> 'c'); end if;
  perform public.deeds_add(new.character_id, o);
  return new;
end $$;
drop trigger if exists battle_deeds on public.battles;
create trigger battle_deeds after update of status on public.battles for each row execute function public.battle_deeds();

-- Hunting while away: the fights that are not played one by one count too, with what such a fight usually brings.
select pg_temp.patch('public.auto_ff_wins(uuid,bigint,text,integer,numeric)', '  perform public.war_kills(cid, c.location, n);',
$p$  perform public.deeds_add(cid, jsonb_build_object('wins', n, 'blows', 4 * n, 'combos', n)   /* v0347 deeds */
    || case when public.world_night(now()) then jsonb_build_object('night', n) else '{}'::jsonb end
    || case when m.kind = 'boss' then jsonb_build_object('boss', n) else '{}'::jsonb end);
  perform public.war_kills(cid, c.location, n);$p$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. What a hero's nodes add up to
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.perk_bonus_map(cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare dd jsonb := (select h.d from public.hero_deeds h where h.character_id = cid);
begin
  return (select q.v from (
select coalesce(jsonb_object_agg(b.eff, b.v), '{}'::jsonb) from (
    select a.eff, sum(a.v) as v from (
      select p.effect as eff, cp.rank * p.per_rank as v
        from public.character_perks cp join public.perks p on p.id = cp.perk_id
       where cp.character_id = cid
      union all
      select e.key, cp.rank * (e.value #>> '{}')::numeric * public.grow_part(dd, p.grow)
                    * case when p.mastery is not null and (e.value #>> '{}')::numeric > 0 then 1 + public.mastery_boost(cid, p.mastery) else 1 end
        from public.character_perks cp join public.perks p on p.id = cp.perk_id
        cross join lateral jsonb_each(case when jsonb_typeof(p.fx) = 'object' then p.fx else '{}'::jsonb end) e
       where cp.character_id = cid
      union all   -- v0.34.7: full circles
      select e.key, (e.value #>> '{}')::numeric
        from (select p.ring, count(*) n from public.character_perks cp join public.perks p on p.id = cp.perk_id
               where cp.character_id = cid and p.ring is not null group by p.ring) r
        join public.perks m on m.id = r.ring and r.n >= m.ring_n
        cross join lateral jsonb_each(case when jsonb_typeof(m.ring_fx) = 'object' then m.ring_fx else '{}'::jsonb end) e
      union all
      select e.key, (e.value #>> '{}')::numeric
                    * case when (e.value #>> '{}')::numeric > 0 then 1 + public.mastery_boost(cid, m.id) else 1 end
        from public.character_masteries cm join public.masteries m on m.id = cm.mastery_id
        cross join lateral jsonb_each(case when jsonb_typeof(m.effects) = 'object' then m.effects else '{}'::jsonb end) e
       where cm.character_id = cid
      union all
      select e.key, (e.value #>> '{}')::numeric
        from public.inventory i
        cross join lateral jsonb_each(case when jsonb_typeof(i.curse -> 'fx') = 'object' then i.curse -> 'fx' else '{}'::jsonb end) e
       where i.character_id = cid and i.curse is not null and i.equip_slot is not null and coalesce(i.durability, 1) > 0
    ) a where a.eff is not null and a.v is not null group by a.eff) b
  ) q(v) limit 1);
end
$$;

select pg_temp.patch('public.perk_bonus_v0110_each(uuid,text)', 'coalesce((select sum(cp.rank * (p.fx ->> eff)::numeric
', 'coalesce((select sum(cp.rank * (p.fx ->> eff)::numeric * case when p.grow is null then 1 else public.grow_part((select h.d from public.hero_deeds h where h.character_id = cid), p.grow) end
');
select pg_temp.patch('public.perk_bonus_v0110_each(uuid,text)', '       + public.train_bonus(cid, eff)', $p$       + coalesce((select sum((m.ring_fx ->> eff)::numeric)   /* v0347 full circles */
                     from (select p.ring, count(*) n from public.character_perks cp join public.perks p on p.id = cp.perk_id
                            where cp.character_id = cid and p.ring is not null group by p.ring) r
                     join public.perks m on m.id = r.ring and r.n >= m.ring_n where m.ring_fx ? eff), 0)
       + public.train_bonus(cid, eff)$p$);

/* Everything with a "condition:effect" key: nodes, circles, curses, and what is worn. */
create or replace function public.when_map(cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  select jsonb_object_agg(k, v) into r from (
    select k, sum(v) v from (
      select e.key k, (e.value #>> '{}')::numeric v from jsonb_each(public.perk_bonus_map(cid)) e where position(':' in e.key) > 0
      union all
      select e.key, (e.value #>> '{}')::numeric from public.inventory i
        cross join lateral jsonb_each(case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end) e
       where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0 and position(':' in e.key) > 0) x
    group by k having sum(v) <> 0) y;
  return r;
end $$;

create or replace function public.web_dmg(cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare w jsonb := public.when_map(cid);
begin
  return (select q.v from (
select jsonb_build_object(
    'el', (select jsonb_object_agg(t, public.perk_bonus(cid, 'dmg_' || t)) from unnest(array['physical','fire','frost','lightning','poison','shadow','arcane']) t),
    'melee', public.perk_bonus(cid, 'melee_pct'), 'ranged', public.perk_bonus(cid, 'ranged_pct'),
    'rules', to_jsonb(public.hero_rules(cid)))
    || case when w is null then '{}'::jsonb else jsonb_build_object('w', w, 'n', public.world_night(now())) end   /* v0347 */
  ) q(v) limit 1);
end
$$;

/* One value of a fighter's web, 0 if there is none. */
create or replace function public.when_n(web jsonb, k text) returns numeric
language plpgsql immutable as $$
begin
  return coalesce((web -> 'w' ->> k)::numeric, 0);
end $$;

/* The sum of one effect (dmg, taken) over the conditions that hold, as a factor. No caps, soft knees (0129). */
create or replace function public.when_x(web jsonb, eff text, c text[]) returns numeric
language plpgsql immutable as $$
declare s numeric := 0; k text; v numeric; w jsonb := web -> 'w';
begin
  foreach k in array c loop
    v := (w ->> (k || ':' || eff))::numeric;
    if v is not null then s := s + v; end if;
  end loop;
  if s = 0 then return 1; end if;
  if s > 0 then return 1 + public.soft_log(s, 1); end if;
  return 1 - public.soft_up(-s, 0.6);
end $$;

/* The conditions that hold in a fight with a monster. */
create or replace function public.when_battle(b public.battles) returns text[]
language plpgsql stable security definer set search_path = public as $$
declare c text[] := '{any}'; web jsonb := b.hero -> 'web'; n int;
begin
  c := c || case when coalesce((web ->> 'n')::boolean, false) then 'night' else 'day' end;
  if b.monster_hp > b.monster_max_hp * 0.7 then c := c || 'hi'::text; elsif b.monster_hp < b.monster_max_hp * 0.3 then c := c || 'lo'::text; end if;
  if b.hero_hp < b.hero_max_hp * 0.35 then c := c || 'hurt'::text; elsif b.hero_hp >= b.hero_max_hp * 0.95 then c := c || 'full'::text; end if;
  if b.turn <= 2 then c := c || 'early'::text; elsif b.turn >= 8 then c := c || 'late'::text; end if;
  if public.poise_broken(b.m_state, b.turn) then c := c || 'broke'::text; end if;
  if exists (select 1 from jsonb_each(case when jsonb_typeof(b.m_state -> 'cs') = 'object' then b.m_state -> 'cs' else '{}'::jsonb end) s where (s.value ->> 't')::int >= b.turn) then c := c || 'state'::text; end if;
  if b.m_weak_turns > 0 then c := c || 'weak'::text; end if;
  if b.dot_turns > 0 then c := c || 'dot'::text; end if;
  if b.shield > 0 then c := c || 'shield'::text; end if;
  if b.group_id is null then
    c := c || 'solo'::text;
    if b.distance >= 3 then c := c || 'far'::text; elsif b.distance <= 1 then c := c || 'near'::text; end if;
  else
    c := c || case when public.hero_reach(b) >= 3 then 'far' else 'near' end;
    if web -> 'w' ?| array['ally:dmg', 'ally:taken'] then
      select count(*)::int into n from public.battles x where x.group_id = b.group_id and x.id <> b.id and x.status = 'active';
      if n > 0 then c := c || array_fill('ally'::text, array[least(4, n)]); end if;
    end if;
  end if;
  return c;
end $$;

/* The same in the ring, for fighter ai against fighter ti. */
create or replace function public.when_ring(p public.pvp_fights, ai int, ti int) returns text[]
language plpgsql stable security definer set search_path = public as $$
declare c text[] := '{any}'; a jsonb := p.state -> 'f' -> ai; t jsonb := p.state -> 'f' -> ti; rd int := coalesce((p.state ->> 'round')::int, 1); x numeric; n int;
begin
  c := c || case when coalesce((a -> 'web' ->> 'n')::boolean, false) then 'night' else 'day' end;
  x := public.pvp_fn(t, 'hp') / greatest(1, public.pvp_fn(t, 'max'));
  if x > 0.7 then c := c || 'hi'::text; elsif x < 0.3 then c := c || 'lo'::text; end if;
  x := public.pvp_fn(a, 'hp') / greatest(1, public.pvp_fn(a, 'max'));
  if x < 0.35 then c := c || 'hurt'::text; elsif x >= 0.95 then c := c || 'full'::text; end if;
  if rd <= 2 then c := c || 'early'::text; elsif rd >= 8 then c := c || 'late'::text; end if;
  if coalesce((t -> 'po' ->> 'b')::int, -1) >= rd then c := c || 'broke'::text; end if;
  if exists (select 1 from jsonb_each(case when jsonb_typeof(t -> 'cs') = 'object' then t -> 'cs' else '{}'::jsonb end) s where (s.value ->> 't')::int >= rd) then c := c || 'state'::text; end if;
  if coalesce((t -> 'weak' ->> 't')::int, 0) > 0 then c := c || 'weak'::text; end if;
  if jsonb_array_length(case when jsonb_typeof(t -> 'dots') = 'array' then t -> 'dots' else '[]'::jsonb end) > 0 then c := c || 'dot'::text; end if;
  if public.pvp_fn(a, 'shield') > 0 then c := c || 'shield'::text; end if;
  if public.pvp_is_duel(p) then
    c := c || 'solo'::text;
    n := coalesce((p.state ->> 'dist')::int, 1);
    if n >= 3 then c := c || 'far'::text; elsif n <= 1 then c := c || 'near'::text; end if;
  else
    c := c || case when coalesce(public.pvp_fn(a, 'reach'), 1) >= 3 then 'far' else 'near' end;
    select count(*)::int into n from jsonb_array_elements(p.state -> 'f') f where f ->> 'side' = a ->> 'side' and f ->> 'out' is null;
    if n > 1 then c := c || array_fill('ally'::text, array[least(4, n - 1)]); end if;
  end if;
  return c;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. In a fight with monsters
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.battle_web_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare web jsonb := new.hero -> 'web'; n int; rd int := coalesce(new.turn, 1);
begin
  if web is null or web -> 'w' is null then return new; end if;
  if web -> 'w' ? 'start:shield' then
    n := greatest(0, round(new.hero_max_hp * public.when_n(web, 'start:shield')))::int;
    if n > 0 then
      new.shield := coalesce(new.shield, 0) + n;
      new.log := coalesce(new.log, '[]'::jsonb) || public.log_ev(rd, 'hero', 'l_web_start_shield', jsonb_build_array(n), format('You walk in behind a shield of %s.', n));
    end if;
  end if;
  if web -> 'w' ? 'start:mana' then new.mana := least(new.max_mana, new.mana + round(new.max_mana * public.when_n(web, 'start:mana'))::int); end if;
  if public.when_n(web, 'start:mark') > 0 then
    new.m_state := coalesce(new.m_state, '{}'::jsonb) || jsonb_build_object('cs', coalesce(new.m_state -> 'cs', '{}'::jsonb)
      || jsonb_build_object('offbalance', jsonb_build_object('t', rd + public.ct('combo_turns')::int, 'by', new.character_id)));
    new.log := coalesce(new.log, '[]'::jsonb) || public.log_ev(rd, 'hero', 'l_web_start_mark', jsonb_build_array(new.monster_name), format('You chose your moment: %s starts Off balance.', new.monster_name));
  end if;
  return new;
end $$;
drop trigger if exists battle_zzzzz_web_on_insert on public.battles;
create trigger battle_zzzzz_web_on_insert before insert on public.battles for each row execute function public.battle_web_on_insert();

create or replace function public.battle_hit(b public.battles, mult numeric, force_crit boolean, label text, dtype text default 'physical') returns public.battles
language plpgsql security definer set search_path = public as $$
declare w jsonb := b.hero -> 'web'; c text[];
begin
  if public.web_rule(w, 'blight_bloom') then dtype := 'poison'; end if;
  if public.web_rule(w, 'last_ember') and b.hero_hp > 0 and b.hero_hp < b.hero_max_hp * 0.35 then mult := mult * 2; end if;
  if w ? 'w' then   /* v0347 */
    c := public.when_battle(b);
    if not coalesce((b.h_state ->> 'cmb')::boolean, false) then c := c || 'plain'::text; end if;
    mult := mult * public.when_x(w, 'dmg', c);
  end if;
  return public.battle_hit_v0185(b, case when public.poise_broken(b.m_state, b.turn) then public.ct('broken_x') else 1 end /* v0345 */ * mult * public.web_mult(w, dtype, public.hero_reach(b) >= 3), force_crit, label, dtype);
end $$;

select pg_temp.patch('public.battle_hurt(public.battles,numeric,text,boolean)', '  b := public.battle_hurt_v0345(b, raw, dt, p_kill);',
$p$  if b.hero -> 'web' ? 'w' then raw := raw * public.when_x(b.hero -> 'web', 'taken', public.when_battle(b)); end if;   /* v0347 */
  b := public.battle_hurt_v0345(b, raw, dt, p_kill);
  if coalesce((b.h_state ->> 'last')::int, 0) > 0 then b.h_state := b.h_state || jsonb_build_object('tl', coalesce(b.h_state -> 'tl', '{}'::jsonb) || jsonb_build_object('b', coalesce((b.h_state -> 'tl' ->> 'b')::int, 0) + 1)); end if;$p$);

-- A kill gives back health and mana.
create or replace function public.battle_m_down(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); web jsonb := b.hero -> 'web'; ph text := b.m_state ->> 'phase'; rid jsonb := '[]';
begin
  if cm is not null and cm ->> 'c' = 'necromancer' then b := public.b_cm_set(b, public.cm_kill(cm)); end if;
  b := public.battle_m_down_v0170(b);
  if web ? 'w' and web -> 'w' ?| array['kill:heal', 'kill:mana'] and b.hero_hp > 0 and (b.status = 'won' or b.m_state ->> 'phase' is not distinct from ph) then
    b := public.battle_gift(b, public.when_n(web, 'kill:heal'), public.when_n(web, 'kill:mana'));
  end if;
  return b;
end $$;

/* Health and mana (shares of the bars) that a node, a circle or an item gives back in a fight. */
create or replace function public.battle_gift(b public.battles, p_heal numeric, p_mana numeric) returns public.battles
language plpgsql security definer set search_path = public as $$
declare h int := 0; m int := 0;
begin
  if p_heal > 0 and b.hero_hp > 0 then h := least(b.hero_max_hp - b.hero_hp, greatest(1, round(b.hero_max_hp * p_heal * (1 + public.hn(b, 'heal_pow')))))::int; end if;
  if p_mana > 0 then m := least(b.max_mana - b.mana, greatest(1, round(b.max_mana * p_mana)))::int; end if;
  h := greatest(0, h); m := greatest(0, m);
  b.hero_hp := b.hero_hp + h; b.mana := b.mana + m;
  if h > 0 and m > 0 then b.log := b.log || public.log_ev(b.turn, 'hero', 'l_web_gift_both', jsonb_build_array(h, m), format('Strength comes back to you: +%s HP, +%s mana.', h, m));
  elsif h > 0 then b.log := b.log || public.log_ev(b.turn, 'hero', 'l_web_gift_hp', jsonb_build_array(h), format('Strength comes back to you: +%s HP.', h));
  elsif m > 0 then b.log := b.log || public.log_ev(b.turn, 'hero', 'l_web_gift_mana', jsonb_build_array(m), format('Strength comes back to you: +%s mana.', m)); end if;
  return b;
end $$;

-- Poise: a broken foe stays down longer, and gives something back.
select pg_temp.patch('public.battle_crack(public.battles,integer)', '''k'', b.turn, ''b'', b.turn + 1));', '''k'', b.turn, ''b'', b.turn + 1 + public.when_n(b.hero -> ''web'', ''broke:turns'')::int /* v0347 */));');
select pg_temp.patch('public.battle_crack(public.battles,integer)', '  return b;
end ', '  if b.hero -> ''web'' ? ''w'' then b := public.battle_gift(b, public.when_n(b.hero -> ''web'', ''broke:heal''), public.when_n(b.hero -> ''web'', ''broke:mana'')); end if;   /* v0347 */
  return b;
end ');

-- Combos.
select pg_temp.patch('public.battle_use_skill(public.battles,public.skills)', '  op := public.combo_opens(sk);',
$p$  if public.when_n(web, 'skill:hp') > 0 then b := public.cm_apply(b, jsonb_build_array(jsonb_build_object('t', 'hp_cost', 'p', public.when_n(web, 'skill:hp')))); end if;   /* v0347 */
  op := public.combo_opens(sk);$p$);
select pg_temp.patch('public.battle_use_skill(public.battles,public.skills)', 'me text := b.character_id::text; tn int := b.turn;', 'me text := b.character_id::text; tn int := b.turn; web jsonb := b.hero -> ''web''; kept boolean := false;');
select pg_temp.patch('public.battle_use_skill(public.battles,public.skills)', '    b.m_state := b.m_state || jsonb_build_object(''cs'', (b.m_state -> ''cs'') - cl, ''ch'', ch);',
$p$    if web ? 'w' then   /* v0347 */
      pl := public.when_combo(web, pl);
      kept := public.when_n(web, 'combo:keep') > 0 and not coalesce((b.h_state ->> 'kept')::boolean, false);
    end if;
    b.h_state := coalesce(b.h_state, '{}'::jsonb) || jsonb_build_object('cmb', true, 'tl', coalesce(b.h_state -> 'tl', '{}'::jsonb) || jsonb_build_object('c', coalesce((b.h_state -> 'tl' ->> 'c')::int, 0) + 1))
                 || case when kept then '{"kept": true}'::jsonb else '{}'::jsonb end;
    b.m_state := b.m_state || jsonb_build_object('cs', case when kept then b.m_state -> 'cs' else (b.m_state -> 'cs') - cl end, 'ch', ch);$p$);
select pg_temp.patch('public.battle_use_skill(public.battles,public.skills)', '  b := public.battle_use_skill_v0344(b, sk);
  same :=', '  b := public.battle_use_skill_v0344(b, sk);
  b.h_state := b.h_state - ''cmb'';   /* v0347 */
  same :=');
select pg_temp.patch('public.battle_use_skill(public.battles,public.skills)', '    if same and pl ? ''weak'' then rid',
$p$    if pl ? 'shield' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'shield', 'p', pl -> 'shield')); end if;   /* v0347 */
    if kept then b.log := b.log || public.log_ev(tn, 'hero', 'l_web_kept', jsonb_build_array((select s.name from public.combo_states s where s.id = cl)), format('Second Spark: %s does not go out.', (select s.name from public.combo_states s where s.id = cl))); end if;
    if same and pl ? 'weak' then rid$p$);
select pg_temp.patch('public.battle_use_skill(public.battles,public.skills)', '    st := jsonb_build_object(op, jsonb_build_object(''t'', tn + public.ct(''combo_turns'')::int, ''by'', me));',
  '    st := jsonb_build_object(op, jsonb_build_object(''t'', tn + public.ct(''combo_turns'')::int + public.when_n(web, ''state:turns'')::int /* v0347 */, ''by'', me));');

/* What the web adds to a combo plan. */
create or replace function public.when_combo(web jsonb, pl jsonb) returns jsonb
language plpgsql stable set search_path = public as $$
declare v numeric;
begin
  v := public.when_n(web, 'combo:dmg');
  if v <> 0 then pl := pl || jsonb_build_object('b', round((1 + (pl ->> 'b')::numeric) * public.when_x(web, 'dmg', '{combo}') - 1, 3)); end if;
  v := public.when_n(web, 'combo:heal'); if v > 0 then pl := pl || jsonb_build_object('heal', coalesce((pl ->> 'heal')::numeric, 0) + v); end if;
  v := public.when_n(web, 'combo:mana'); if v > 0 then pl := pl || jsonb_build_object('mana', coalesce((pl ->> 'mana')::numeric, 0) + v); end if;
  v := public.when_n(web, 'combo:shield'); if v > 0 then pl := pl || jsonb_build_object('shield', v); end if;
  v := public.when_n(web, 'combo:crack'); if v >= 1 then pl := pl || jsonb_build_object('crack', (pl ->> 'crack')::int + v::int); end if;
  return pl;
end $$;

-- Answers: stronger, sooner, or twice in a row.
/* An answer with its numbers raised by ans:pow. */
create or replace function public.when_answer(web jsonb, fx jsonb) returns jsonb
language plpgsql stable set search_path = public as $$
declare v numeric := public.when_n(web, 'ans:pow'); x numeric; k text;
begin
  if v = 0 then return fx; end if;
  x := 1 + public.soft_log(v, 1);
  foreach k in array array['hit', 'heal', 'shield', 'mana', 'save'] loop
    if fx ? k then fx := fx || jsonb_build_object(k, round((fx ->> k)::numeric * x, 4)); end if;
  end loop;
  if fx ? 'weak' then fx := fx || jsonb_build_object('weak', jsonb_build_array(round(public.soft_up((fx -> 'weak' ->> 0)::numeric * x, 0.6), 4), fx -> 'weak' -> 1)); end if;
  return fx;
end $$;

/* The answer's state after it fired on turn t: when it is ready again. an.u marks the first of two. */
create or replace function public.answer_rest(web jsonb, an jsonb, a public.answers, t int) returns jsonb
language plpgsql stable set search_path = public as $$
begin
  if public.when_n(web, 'ans:two') > 0 and coalesce((an ->> 'u')::int, -99) < t - a.cd then
    return jsonb_build_object('id', a.id, 'r', t + 1, 'u', t);
  end if;
  return jsonb_build_object('id', a.id, 'r', t + greatest(1, a.cd - public.when_n(web, 'ans:rest')::int));
end $$;

select pg_temp.patch('public.answer_play(public.battles,public.answers,integer,text)', 'declare fx jsonb := a.fx;', 'declare fx jsonb := public.when_answer(b.hero -> ''web'', a.fx) /* v0347 */;');
select pg_temp.patch('public.answer_play(public.battles,public.answers,integer,text)', 'jsonb_build_object(''an'', jsonb_build_object(''id'', a.id, ''r'', b.turn + a.cd));', 'jsonb_build_object(''an'', public.answer_rest(b.hero -> ''web'', b.h_state -> ''an'', a, b.turn) /* v0347 */);');

-- ---------------------------------------------------------------------------------------------------------------
-- 5. In the ring
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.pvp_hit_v0345(p public.pvp_fights, ai integer, ti integer, mult numeric, force_crit boolean, label text, dtype text default 'physical', p_pet boolean default false)
returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare a jsonb := p.state -> 'f' -> ai; t jsonb := p.state -> 'f' -> ti; c text[]; k0 text := t ->> 'out'; w jsonb;
begin
  if not p_pet and a is not null then
    if public.web_rule(a -> 'web', 'blight_bloom') then dtype := 'poison'; end if;
    if public.web_rule(a -> 'web', 'last_ember') and public.pvp_fn(a, 'hp') > 0
       and public.pvp_fn(a, 'hp') < public.pvp_fn(a, 'max') * 0.35 then mult := mult * 2; end if;
    mult := mult * public.web_mult(a -> 'web', dtype, coalesce(public.pvp_fn(a, 'reach'), 1) >= 3);
    if a -> 'web' ? 'w' then   /* v0347 */
      c := public.when_ring(p, ai, ti);
      if not coalesce((a ->> 'cmb')::boolean, false) then c := c || 'plain'::text; end if;
      mult := mult * public.when_x(a -> 'web', 'dmg', c);
    end if;
  end if;
  if t -> 'web' ? 'w' then mult := mult * public.when_x(t -> 'web', 'taken', public.when_ring(p, ti, ai)); end if;   /* v0347 */
  if coalesce((t -> 'po' ->> 'b')::int, -1) >= (p.state ->> 'round')::int then mult := mult * public.ct('broken_ring_x'); end if;   /* v0345 */
  p := public.pvp_hit_v0185(p, ai, ti, mult, force_crit, label, dtype, p_pet);
  w := a -> 'web';
  if k0 is null and p.state -> 'f' -> ti ->> 'out' = 'ko' and w ? 'w' and w -> 'w' ?| array['kill:heal', 'kill:mana'] then
    p := public.pvp_gift(p, ai, public.when_n(w, 'kill:heal'), public.when_n(w, 'kill:mana'));
  end if;
  return p;
end $$;

create or replace function public.pvp_gift(p public.pvp_fights, i int, p_heal numeric, p_mana numeric) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i;
begin
  if f ->> 'out' is not null or (p_heal <= 0 and p_mana <= 0) then return p; end if;
  return public.pvp_put(p, i, jsonb_build_object(
    'hp', least(public.pvp_fn(f, 'max'), public.pvp_fn(f, 'hp') + round(public.pvp_fn(f, 'max') * greatest(0, p_heal) * public.pvp_heal_scale())),
    'mana', least(public.pvp_fn(f, 'mmax'), public.pvp_fn(f, 'mana') + round(public.pvp_fn(f, 'mmax') * greatest(0, p_mana)))));
end $$;

select pg_temp.patch('public.pvp_fighter_live(uuid,text)', '  return f;', $p$  if f -> 'web' ? 'w' then   /* v0347 */
    if public.when_n(f -> 'web', 'start:shield') > 0 then
      f := f || jsonb_build_object('shield', public.pvp_fn(f, 'shield') + round(public.pvp_fn(f, 'max') * public.when_n(f -> 'web', 'start:shield') * public.pvp_heal_scale()));
    end if;
    if public.when_n(f -> 'web', 'start:mana') > 0 then
      f := f || jsonb_build_object('mana', least(public.pvp_fn(f, 'mmax'), public.pvp_fn(f, 'mana') + round(public.pvp_fn(f, 'mmax') * public.when_n(f -> 'web', 'start:mana'))));
    end if;
  end if;
  return f;$p$);

-- Who broke it is the fighter whose turn it is.
select pg_temp.patch('public.pvp_crack(public.pvp_fights,integer,integer)', '''n'', mx + 1, ''b'', rnd + 1)));',
$p$'n', mx + 1, 'b', rnd + 1 + public.when_n(p.state -> 'f' -> (p.state ->> 'actor')::int -> 'web', 'broke:turns')::int)));   /* v0347 */
  if (p.state ->> 'actor')::int is distinct from ti and p.state -> 'f' -> (p.state ->> 'actor')::int -> 'web' ? 'w' then
    p := public.pvp_gift(p, (p.state ->> 'actor')::int, public.when_n(p.state -> 'f' -> (p.state ->> 'actor')::int -> 'web', 'broke:heal'), public.when_n(p.state -> 'f' -> (p.state ->> 'actor')::int -> 'web', 'broke:mana'));
  end if;$p$);

select pg_temp.patch('public.pvp_use_skill(public.pvp_fights,integer,integer,public.skills)', 'me text := p.state -> ''f'' -> ai ->> ''id''; hero boolean;', 'me text := p.state -> ''f'' -> ai ->> ''id''; hero boolean; web jsonb := p.state -> ''f'' -> ai -> ''web''; kept boolean := false;');
select pg_temp.patch('public.pvp_use_skill(public.pvp_fights,integer,integer,public.skills)', '  op := public.combo_opens(sk);',
$p$  if public.when_n(web, 'skill:hp') > 0 then   /* v0347 */
    p := public.pvp_put(p, ai, jsonb_build_object('hp', greatest(1, public.pvp_fn(a, 'hp') - round(public.pvp_fn(a, 'max') * public.when_n(web, 'skill:hp')))));
    a := p.state -> 'f' -> ai;
  end if;
  op := public.combo_opens(sk);$p$);
select pg_temp.patch('public.pvp_use_skill(public.pvp_fights,integer,integer,public.skills)', '    p := public.pvp_put(p, ti, jsonb_build_object(''cs'', (t -> ''cs'') - cl));
    p := public.pvp_put(p, ai, jsonb_build_object(''ch'', ch));',
$p$    if web ? 'w' then   /* v0347 */
      pl := public.when_combo(web, pl);
      kept := public.when_n(web, 'combo:keep') > 0 and not coalesce((a ->> 'kept')::boolean, false);
    end if;
    if not kept then p := public.pvp_put(p, ti, jsonb_build_object('cs', (t -> 'cs') - cl)); end if;
    p := public.pvp_put(p, ai, jsonb_build_object('ch', ch, 'cmb', true) || case when kept then '{"kept": true}'::jsonb else '{}'::jsonb end);$p$);
select pg_temp.patch('public.pvp_use_skill(public.pvp_fights,integer,integer,public.skills)', '  p := public.pvp_use_skill_v0344(p, ai, ti, sk);
  a := p.state -> ''f'' -> ai; t := p.state -> ''f'' -> ti;', '  p := public.pvp_use_skill_v0344(p, ai, ti, sk);
  if cl is not null then p := public.pvp_put(p, ai, ''{"cmb": false}''); end if;   /* v0347 */
  a := p.state -> ''f'' -> ai; t := p.state -> ''f'' -> ti;');
select pg_temp.patch('public.pvp_use_skill(public.pvp_fights,integer,integer,public.skills)', '    if pl ? ''weak'' then rid', '    if pl ? ''shield'' then rid := rid || jsonb_build_array(jsonb_build_object(''t'', ''shield'', ''p'', pl -> ''shield'')); end if;   /* v0347 */
    if pl ? ''weak'' then rid');
select pg_temp.patch('public.pvp_use_skill(public.pvp_fights,integer,integer,public.skills)', 'jsonb_build_object(op, jsonb_build_object(''t'', rnd + public.ct(''combo_turns'')::int, ''by'', me))', 'jsonb_build_object(op, jsonb_build_object(''t'', rnd + public.ct(''combo_turns'')::int + public.when_n(web, ''state:turns'')::int /* v0347 */, ''by'', me))');

select pg_temp.patch('public.pvp_answer(public.pvp_fights,integer,integer,integer,public.answers,integer)', 'fx jsonb := a.fx;', 'fx jsonb := public.when_answer(p.state -> ''f'' -> ti -> ''web'', a.fx) /* v0347 */;');
select pg_temp.patch('public.pvp_answer(public.pvp_fights,integer,integer,integer,public.answers,integer)', 'jsonb_build_object(''an'', jsonb_build_object(''id'', a.id, ''r'', rd + a.cd))', 'jsonb_build_object(''an'', public.answer_rest(t -> ''web'', t -> ''an'', a, rd) /* v0347 */)');

-- ---------------------------------------------------------------------------------------------------------------
-- 6. Learning and giving back
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.learn_perk_core(text)', '  if c.level < p.req_level then', $p$  if p.fork is not null and exists (select 1 from public.character_perks cp join public.perks o on o.id = cp.perk_id where cp.character_id = c.id and o.fork = p.fork) then   /* v0347 */
    raise exception 'You stand at a fork and chose the other side. Give that one back first' using detail = public.err_ev('e_fork_taken', '[]'::jsonb);
  end if;
  if p.kind = 'gate' then
    if exists (select 1 from public.character_perks cp join public.perks o on o.id = cp.perk_id where cp.character_id = c.id and o.kind = 'gate') then
      raise exception 'You already hold one pair of gates open. Give it back first' using detail = public.err_ev('e_gate_one_pair', '[]'::jsonb);
    end if;
    if budget - spent < 3 then raise exception 'Opening a pair of gates costs 3 passive points' using detail = public.err_ev('e_gate_costs', '[]'::jsonb); end if;
  end if;
  if c.level < p.req_level then$p$);
select pg_temp.patch('public.learn_perk_core(text)', '  insert into public.character_perks (character_id, perk_id, rank) values (c.id, p.id, 1);',
$p$  insert into public.character_perks (character_id, perk_id, rank) values (c.id, p.id, case when p.kind = 'gate' then 2 else 1 end);
  if p.gate is not null then insert into public.character_perks (character_id, perk_id, rank) values (c.id, p.gate, 1); end if;   /* v0347: both gates, 3 points */$p$);
select pg_temp.patch('public.perk_tree_connected(uuid,text,text)', 'where cp.character_id = cid and p.class = p_tree and p.id <> p_without;', 'where cp.character_id = cid and p.class = p_tree and p.id <> p_without and p.gate is distinct from p_without /* v0347 */;');
select pg_temp.patch('public.perk_tree_connected(uuid,text,text)', 'where cp.character_id = cid and p.class = p_tree and p.id <> p_without
  )', 'where cp.character_id = cid and p.class = p_tree and p.id <> p_without and p.gate is distinct from p_without
  )');
select pg_temp.patch('public.refund_perk(text)', '  delete from public.character_perks where character_id = c.id and perk_id = p.id;', '  delete from public.character_perks where character_id = c.id and perk_id in (p.id, p.gate);   /* v0347: a gate goes with its pair */');

-- The hero's own screen shows how far the growing nodes are.
select pg_temp.patch('public.get_my_state_core()', '    ''perks'', coalesce((select json_object_agg(perk_id, rank)', '    ''deeds'', (select h.d from public.hero_deeds h where h.character_id = c.id),   /* v0347 */
    ''perks'', coalesce((select json_object_agg(perk_id, rank)');

revoke all on function public.deeds_add(uuid, jsonb), public.battle_deeds(), public.when_map(uuid), public.when_battle(public.battles), public.when_ring(public.pvp_fights, int, int),
  public.battle_web_on_insert(), public.battle_gift(public.battles, numeric, numeric), public.pvp_gift(public.pvp_fights, int, numeric, numeric),
  public.grow_part(jsonb, jsonb), public.when_n(jsonb, text), public.when_x(jsonb, text, text[]), public.when_combo(jsonb, jsonb), public.when_answer(jsonb, jsonb),
  public.answer_rest(jsonb, jsonb, public.answers, int) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 7. Every hero moves to the new tree
-- ---------------------------------------------------------------------------------------------------------------
drop table if exists web_adj; drop table if exists web_bfs;
create temp table web_adj as
  select n.id a, l b from web_new n, unnest(n.links) l union select l, n.id from web_new n, unnest(n.links) l;
create index on web_adj (a); create index on web_new (id); create index on web_own (character_id, perk_id);
analyze web_adj; analyze web_new; analyze web_own;
create temp table web_bfs (id text primary key, par text, d int);

/* Grows the new tree from the hero's start towards what they owned: keystones first, then named nodes, then small ones,
   always the nearest next. Never opens a gate, a fork or a curse, and never spends more points than were spent before. */
create or replace function pg_temp.regrow(cid uuid) returns int language plpgsql as $$
declare c public.characters; st text; own text[] := '{}'; tg text[]; left_n int; ph int; dd int; pick text; k text;
begin
  select * into c from public.characters where id = cid;
  st := public.web_start_of(c);
  select count(*)::int into left_n from web_own where character_id = cid;
  if st is null or left_n = 0 then return 0; end if;
  for ph in 1..3 loop
    select coalesce(array_agg(n.id), '{}') into tg from web_own o join web_new n on n.id = o.perk_id
     where o.character_id = cid and coalesce(n.req_level, 1) <= c.level and (case ph when 1 then n.kind = 'keystone' when 2 then n.kind in ('notable', 'sigil') else n.kind = 'minor' end);
    loop
      exit when left_n <= 0;
      delete from web_bfs where true;
      insert into web_bfs select x, null, 0 from unnest(own || st) x;
      dd := 0; pick := null;
      while dd < left_n and pick is null loop
        dd := dd + 1;
        insert into web_bfs (id, par, d)
        select distinct on (e.b) e.b, e.a, dd from web_bfs f join web_adj e on e.a = f.id join web_new n on n.id = e.b
         where f.d = dd - 1 and coalesce(n.req_level, 1) <= c.level and (n.req_start is null or n.req_start = coalesce(c.class, 'wanderer'))
           and (n.kind in ('minor', 'notable', 'travel', 'sigil', 'grow', 'combo') or n.id = any(tg))
           and not exists (select 1 from web_bfs z where z.id = e.b)
         order by e.b, exists (select 1 from web_own o where o.character_id = cid and o.perk_id = e.a) desc, e.a;
        exit when not found;
        select f.id into pick from web_bfs f where f.d = dd and f.id = any(tg) order by f.id limit 1;
      end loop;
      exit when pick is null;
      k := pick;
      while k is not null and not (k = any(own || st)) loop
        own := own || k; left_n := left_n - 1;
        select par into k from web_bfs where id = k;
      end loop;
    end loop;
  end loop;
  insert into public.character_perks (character_id, perk_id, rank) select cid, x, 1 from unnest(own) x;
  return cardinality(own);
end $$;

do $$
declare r record; n int;
begin
  for r in select distinct character_id id from web_own loop
    n := pg_temp.regrow(r.id);
    update public.characters set free_respec_until = greatest(coalesce(free_respec_until, now()), now() + interval '7 days') where id = r.id;
    update public.characters set hp = least(hp, (select max_hp from public.char_stats(r.id))) where id = r.id;
    perform public.write_log(r.id, 'level', 'The skill tree has grown into a new shape. Your nodes were moved to the same places on it, points that were left are yours to spend, and resets are free for 7 days.');
  end loop;
end $$;
drop table web_bfs; drop table web_adj; drop table web_own; drop table web_new;
-- ---- Ukrainian (written by scripts/l10n0257/gen.mjs) ----
-- Interface, patch notes and journal lines (153)
with t(k, uk, src) as (values
  ('Every class shares <strong>one great passive tree, the Thornweb</strong>: 1,191 nodes, on the Skills page under Skill tree. Each class has its <strong>own crest</strong> on the ring. You begin there and can only take nodes that touch one you already own, so you grow outward wherever you like, even deep into another class''s land.', 'Усі класи мають <strong>одне велике пасивне дерево, Тернову Мережу</strong>: 1191 вузол, на сторінці «Уміння» у вкладці «Дерево навичок». Кожен клас має на кільці <strong>власний герб</strong>. Ви починаєте звідти й можете брати лише вузли, що торкаються вже ваших, тож ростете куди забажаєте, навіть углиб земель іншого класу.', 'Every class shares <strong>one great passive tree, the Thornweb</strong>: 1,191 nodes, on the Skills page under Skill tree. Each class has its <strong>own crest</strong> on the ring. You begin there and can only take nodes that touch one you already own, so you grow outward wherever you like, even deep into another class''s land.'),
  ('You get <strong>1 point every level, plus 1 bonus point every 5 levels</strong> (48 by level 40, 84 by level 70). Every node costs 1 point, a pair of gates costs 3.', 'Ви отримуєте <strong>1 очко за рівень і ще 1 кожні 5 рівнів</strong> (48 до 40 рівня, 84 до 70 рівня). Кожен вузол коштує 1 очко, пара брам коштує 3.', 'You get <strong>1 point every level, plus 1 bonus point every 5 levels</strong> (48 by level 40, 84 by level 70). Every node costs 1 point, a pair of gates costs 3.'),
  ('<strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. Seven of these classes are still to come: their crests are closed, their lands are open to everybody. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).', '<strong>На кільці шістнадцять місць</strong>, за годинниковою стрілкою згори: Вартовий, Мімік, Друїд, Двоєдушець, Некромант, Механік, Арканіст, Авгур, Жрець, Хранитель часу, Бард, Дика улоговина, Рейнджер, Клятвеник, Монах, Маршал. Сім із цих класів ще попереду: їхні герби зачинені, а землі відкриті для всіх. Дика улоговина герба не має. Між двома місцями лежить земля, що поєднує обидва, а довкола середини дерева лежать загальні кола (золото й досвід, здоров''я, опори...).', '<strong>The ring has sixteen places</strong>, clockwise from the top: Warden, Mimic, Druid, Twinsoul, Necromancer, Artificer, Arcanist, Augur, Priest, Hourkeeper, Bard, the Wild Hollow, Ranger, Oathsworn, Monk, Marshal. Seven of these classes are still to come: their crests are closed, their lands are open to everybody. The Wild Hollow has no crest. Between two places lies a land that mixes both, and around the middle of the tree lie general circles (gold and XP, health, resistances...).'),
  ('<strong>Small nodes and named nodes</strong>: path nodes give +4 to an attribute, small gems a small bonus, and the named nodes in the middle of the circles a big one. <strong>Diamond Sigil nodes</strong> unlock Sigils for your skills.', '<strong>Малі та іменні вузли</strong>: вузли шляху дають +4 до характеристики, малі самоцвіти дають малий бонус, а іменні вузли посеред кіл дають великий. <strong>Ромбічні вузли Сигіл</strong> відкривають Сигіли для ваших умінь.', '<strong>Small nodes and named nodes</strong>: path nodes give +4 to an attribute, small gems a small bonus, and the named nodes in the middle of the circles a big one. <strong>Diamond Sigil nodes</strong> unlock Sigils for your skills.'),
  ('<strong>Circles</strong>: own every node around a named node and the circle wakes one more power. The panel shows how many you have and what the full circle gives.', '<strong>Кола</strong>: візьміть усі вузли довкола іменного вузла, і коло пробудить ще одну силу. Панель показує, скільки їх у вас є і що дає повне коло.', '<strong>Circles</strong>: own every node around a named node and the circle wakes one more power. The panel shows how many you have and what the full circle gives.'),
  ('<strong>Gates</strong> stand in four pairs on opposite sides of the tree (from level 15). Opening a pair costs 3 points and gives you both gates: you can go on growing from the other side. A hero keeps one pair open. To choose another pair, close yours at your trainer.', '<strong>Брами</strong> стоять чотирма парами на протилежних боках дерева (з 15 рівня). Відкрити пару коштує 3 очки, і ви отримуєте обидві брами: далі можна рости з іншого боку. Герой тримає відкритою одну пару. Щоб обрати іншу, закрийте свою в тренера.', '<strong>Gates</strong> stand in four pairs on opposite sides of the tree (from level 15). Opening a pair costs 3 points and gives you both gates: you can go on growing from the other side. A hero keeps one pair open. To choose another pair, close yours at your trainer.'),
  ('<strong>Forks</strong> (from level 10) hold two powers and you can own one of them. <strong>Growing nodes</strong> get stronger step by step with what your hero does: blows taken, fights won, fights won at night or with a party, bosses defeated, combos landed. Deeds count from the day the new tree came, also before you learn the node.', '<strong>Розвилки</strong> (з 10 рівня) тримають дві сили, і взяти можна одну з них. <strong>Вузли, що ростуть</strong>, крок за кроком міцнішають від того, що робить ваш герой: отримані удари, виграні бої, перемоги вночі або із загоном, здолані боси, виконані комбо. Діяння рахуються від дня, коли з''явилося нове дерево, навіть якщо вузол ви ще не вивчили.', '<strong>Forks</strong> (from level 10) hold two powers and you can own one of them. <strong>Growing nodes</strong> get stronger step by step with what your hero does: blows taken, fights won, fights won at night or with a party, bosses defeated, combos landed. Deeds count from the day the new tree came, also before you learn the node.'),
  ('<strong>Cursed nodes</strong> (from level 18) give a lot and take something. <strong>Combo and answer nodes</strong> change how combos and answers work.', '<strong>Прокляті вузли</strong> (з 18 рівня) багато дають і щось забирають. <strong>Вузли комбо та відповідей</strong> змінюють те, як працюють комбо й відповіді.', '<strong>Cursed nodes</strong> (from level 18) give a lot and take something. <strong>Combo and answer nodes</strong> change how combos and answers work.'),
  ('<strong>At the right moment</strong>: many of the new powers work only when their moment comes, for example at night, by day, while you fight alone, in the first 2 turns, from turn 8 on, or against a foe under 30% health. They add up first and then make your blow stronger once. Past +100% each extra point counts for less. They work in the ring too.', '<strong>У слушну мить</strong>: багато нових сил діють лише тоді, коли настає їхня мить, наприклад уночі, вдень, поки ви б''єтеся наодинці, у перші 2 ходи, з 8 ходу або проти ворога, у якого менш ніж 30% здоров''я. Спершу вони додаються одна до одної, а тоді один раз посилюють ваш удар. Понад +100% кожен наступний відсоток важить менше. На арені вони теж діють.', '<strong>At the right moment</strong>: many of the new powers work only when their moment comes, for example at night, by day, while you fight alone, in the first 2 turns, from turn 8 on, or against a foe under 30% health. They add up first and then make your blow stronger once. Past +100% each extra point counts for less. They work in the ring too.'),
  ('<strong>Keystones</strong> stand on the outer side of the ring (from level 20) and change how you fight at a cost: <em>Iron Oath</em>, <em>Stone Vow</em>, <em>Blight Bloom</em>, <em>Twin Fates</em>, <em>Blood Price</em>, <em>Overpressure</em>, <em>Glass Lantern</em>, <em>Loaded Dice</em>, <em>One Voice</em>, <em>Last Hour</em>, <em>Thousand Cuts</em>, <em>Lost Road</em>, <em>Last Ember</em>, <em>Held Breath</em>, <em>Unbroken</em> and <em>Titan''s Grip</em> (two two-handed weapons). Tap one on the tree to read its rule. <em>Crown of Thorns</em> (reflection counted before armor) is in the Warden''s Shield Wall.', '<strong>Ключові камені</strong> стоять із зовнішнього боку кільця (з 20 рівня) і за певну ціну змінюють те, як ви б''єтеся: <em>Iron Oath</em>, <em>Stone Vow</em>, <em>Blight Bloom</em>, <em>Twin Fates</em>, <em>Blood Price</em>, <em>Overpressure</em>, <em>Glass Lantern</em>, <em>Loaded Dice</em>, <em>One Voice</em>, <em>Last Hour</em>, <em>Thousand Cuts</em>, <em>Lost Road</em>, <em>Last Ember</em>, <em>Held Breath</em>, <em>Unbroken</em> і <em>Titan''s Grip</em> (дві дворучні зброї). Торкніться каменя на дереві, щоб прочитати його правило. <em>Crown of Thorns</em> (відбиття рахується до броні) стоїть у колі «Стіна щитів» Вартового.', '<strong>Keystones</strong> stand on the outer side of the ring (from level 20) and change how you fight at a cost: <em>Iron Oath</em>, <em>Stone Vow</em>, <em>Blight Bloom</em>, <em>Twin Fates</em>, <em>Blood Price</em>, <em>Overpressure</em>, <em>Glass Lantern</em>, <em>Loaded Dice</em>, <em>One Voice</em>, <em>Last Hour</em>, <em>Thousand Cuts</em>, <em>Lost Road</em>, <em>Last Ember</em>, <em>Held Breath</em>, <em>Unbroken</em> and <em>Titan''s Grip</em> (two two-handed weapons). Tap one on the tree to read its rule. <em>Crown of Thorns</em> (reflection counted before armor) is in the Warden''s Shield Wall.'),
  ('<strong>The far edge</strong> (level 41 and up): behind each class lie two circles whose named nodes need level 50, and one more keystone (level 60). It is hidden in fog, which opens where your hero owns a node near it. The land behind your own crest is always in sight.', '<strong>Далекий край</strong> (з 41 рівня): за кожним класом лежать два кола, чиї іменні вузли потребують 50 рівня, і ще один ключовий камінь (60 рівень). Його ховає туман, що розходиться там, де ваш герой має вузол поблизу. Землю за вашим власним гербом видно завжди.', '<strong>The far edge</strong> (level 41 and up): behind each class lie two circles whose named nodes need level 50, and one more keystone (level 60). It is hidden in fog, which opens where your hero owns a node near it. The land behind your own crest is always in sight.'),
  ('<strong>Plan a route</strong>: tap any node and the cheapest road from what you own is drawn in green. <strong>Learn the route</strong> spends all its points at once. The panel names the forks and curses on the way.', '<strong>Сплануйте шлях</strong>: торкніться будь-якого вузла, і найдешевша дорога від ваших вузлів засвітиться зеленим. <strong>Вивчити шлях</strong> витрачає всі потрібні очки одразу. Панель називає розвилки та прокляття на цій дорозі.', '<strong>Plan a route</strong>: tap any node and the cheapest road from what you own is drawn in green. <strong>Learn the route</strong> spends all its points at once. The panel names the forks and curses on the way.'),
  ('<strong>Find and filter</strong> searches names and effects, and lights up a tag or a kind of node. The list shows what it found, the nearest first. <strong>Your effects</strong> adds up everything you own; tap an effect to light up its nodes.', '<strong>Пошук і фільтр</strong> шукає за назвами й ефектами та підсвічує мітку або вид вузла. Список показує знайдене, найближче згори. <strong>Ваші ефекти</strong> підсумовують усе, що ви маєте; торкніться ефекту, щоб підсвітити його вузли.', '<strong>Find and filter</strong> searches names and effects, and lights up a tag or a kind of node. The list shows what it found, the nearest first. <strong>Your effects</strong> adds up everything you own; tap an effect to light up its nodes.'),
  ('<strong>Refunds</strong>: take back a single node at your own class trainer, if nothing you still own would be cut off from your start. It costs 10 gold a level. A full reset is at your trainer too. When the tree changed every hero got <strong>7 days of free resets and refunds</strong> (the date shows on the tree).', '<strong>Повернення</strong>: один вузол можна повернути у свого тренера класу, якщо решта ваших вузлів не втратить зв''язку з початком. Це коштує 10 золота за рівень. Повне скидання теж робить тренер. Коли дерево змінилося, кожен герой отримав <strong>7 днів безкоштовних скидань і повернень</strong> (дату видно на дереві).', '<strong>Refunds</strong>: take back a single node at your own class trainer, if nothing you still own would be cut off from your start. It costs 10 gold a level. A full reset is at your trainer too. When the tree changed every hero got <strong>7 days of free resets and refunds</strong> (the date shows on the tree).'),
  ('<strong>Sigils</strong> go into sockets and change how the skill works. You unlock each one by taking its diamond ◆ node on the Thornweb (they sit in the lands between two classes and around the middle). Each fits only some skills, a skill holds a Sigil once, and only one <em>Brand</em> (a Sigil that changes the damage type) per skill.', '<strong>Сигіли</strong> вставляють у гнізда, і вони змінюють те, як працює вміння. Кожну відкриває її ромбічний вузол ◆ у Терновій Мережі (вони лежать у землях між двома класами та довкола середини). Кожна пасує лише до деяких умінь, одне вміння тримає Сигілу лише раз, і лише одне <em>Тавро</em> (Сигіла, що змінює тип шкоди) на вміння.', '<strong>Sigils</strong> go into sockets and change how the skill works. You unlock each one by taking its diamond ◆ node on the Thornweb (they sit in the lands between two classes and around the middle). Each fits only some skills, a skill holds a Sigil once, and only one <em>Brand</em> (a Sigil that changes the damage type) per skill.'),
  ('is one great tree for every class. You start at your class crest and grow outward: any node that touches one you own can be learned. You get 1 passive point a level and 1 more every 5 levels. Tap a far node to see the cheapest route and learn it in one go.', '— одне велике дерево для всіх класів. Ви починаєте з герба свого класу й ростете назовні: вивчити можна будь-який вузол, що торкається вашого. Ви отримуєте 1 пасивне очко за рівень і ще 1 кожні 5 рівнів. Торкніться далекого вузла, щоб побачити найдешевший шлях і вивчити його за раз.', 'is one great tree for every class. You start at your class crest and grow outward: any node that touches one you own can be learned. You get 1 passive point a level and 1 more every 5 levels. Tap a far node to see the cheapest route and learn it in one go.'),
  ('Circles.', 'Кола.', 'Circles.'),
  ('Own a whole circle and it wakes one more power.', 'Візьміть усе коло, і воно пробудить ще одну силу.', 'Own a whole circle and it wakes one more power.'),
  ('Gates', 'Брами', 'Gates'),
  ('stand in pairs on opposite sides of the tree. Opening a pair costs 3 points and puts you on the other side. You can keep one pair open.', 'стоять парами на протилежних боках дерева. Відкрити пару коштує 3 очки, і ви опиняєтеся на іншому боці. Відкритою можна тримати одну пару.', 'stand in pairs on opposite sides of the tree. Opening a pair costs 3 points and puts you on the other side. You can keep one pair open.'),
  ('Forks', 'Розвилки', 'Forks'),
  ('give you one of two powers, never both.', 'дають одну з двох сил, ніколи обидві.', 'give you one of two powers, never both.'),
  ('Growing', 'Ростуть', 'Growing'),
  ('nodes get stronger with what you do.', '— це вузли, що міцнішають від ваших діянь.', 'nodes get stronger with what you do.'),
  ('nodes give a lot and take something.', 'вузли багато дають і щось забирають.', 'nodes give a lot and take something.'),
  ('Combo and answer', 'Комбо й відповіді', 'Combo and answer'),
  ('nodes change how those work.', 'мають свої вузли, які змінюють те, як вони працюють.', 'nodes change how those work.'),
  ('Keystones', 'Ключові камені', 'Keystones'),
  ('on the outer ring change how you fight. Diamond nodes unlock Sigils. The far edge lies in fog until you own a node near it.', 'на зовнішньому кільці змінюють те, як ви б''єтеся. Ромбічні вузли відкривають Сигіли. Далекий край лежить у тумані, доки ви не візьмете вузол поблизу.', 'on the outer ring change how you fight. Diamond nodes unlock Sigils. The far edge lies in fog until you own a node near it.'),
  ('has its own points: 1 at level 10, then 1 every 3 levels.', 'має власні очки: 1 на 10 рівні, а далі 1 кожні 3 рівні.', 'has its own points: 1 at level 10, then 1 every 3 levels.'),
  ('Give back one node at your class trainer ({0}), or reset everything there.', 'Один вузол можна повернути у тренера класу ({0}), там же можна скинути все.', 'Give back one node at your class trainer ({0}), or reset everything there.'),
  ('Open', 'Відкрити', 'Open'),
  ('grown {0}%', 'виріс на {0}%', 'grown {0}%'),
  ('Full grown.', 'Виріс повністю.', 'Full grown.'),
  ('Gives {0}% of this now and grows in {1} steps.', 'Зараз дає {0}% від цього, а росте за {1} кроків.', 'Gives {0}% of this now and grows in {1} steps.'),
  ('Gives nothing yet and grows in {0} steps.', 'Поки що не дає нічого, а росте за {0} кроків.', 'Gives nothing yet and grows in {0} steps.'),
  ('{0} What you did before you learn it counts too.', '{0} Те, що ви зробили до вивчення, теж рахується.', '{0} What you did before you learn it counts too.'),
  ('The other half', 'Друга половина', 'The other half'),
  ('Opens a way to the far side of the tree:', 'Відкриває шлях на протилежний бік дерева:', 'Opens a way to the far side of the tree:'),
  ('. Both gates count as one node, and each side is a place to grow from.', '. Обидві брами рахуються як один вузол, і рости можна з кожного боку.', '. Both gates count as one node, and each side is a place to grow from.'),
  ('This crest stays closed until the update that brings the class. Its land is open to everyone already.', 'Цей герб зачинений до оновлення, яке принесе цей клас. Його землі вже відкриті для всіх.', 'This crest stays closed until the update that brings the class. Its land is open to everyone already.'),
  ('The start of another class. You can reach its land, but not walk through its crest.', 'Початок іншого класу. До його земель можна дійти, але крізь його герб не пройти.', 'The start of another class. You can reach its land, but not walk through its crest.'),
  ('On the way:', 'На цьому шляху:', 'On the way:'),
  ('Close the gates', 'Закрити брами', 'Close the gates'),
  ('Refund', 'Повернути', 'Refund'),
  ('{0} ({1}, at your trainer)', '{0} ({1}, у вашого тренера)', '{0} ({1}, at your trainer)'),
  ('Kind of node', 'Вид вузла', 'Kind of node'),
  ('closed for you', 'закрито для вас', 'closed for you'),
  ('And {0} more, lit on the tree.', 'І ще {0}, підсвічені на дереві.', 'And {0} more, lit on the tree.'),
  ('{0} in the fog.', '{0} в тумані.', '{0} in the fog.'),
  ('match lies|matches lie', 'збіг ховається|збіги ховаються|збігів ховається', 'match lies|matches lie'),
  ('Rules you live by', 'Правила, за якими ви живете', 'Rules you live by'),
  ('At the right moment', 'У слушну мить', 'At the right moment'),
  ('You chose the other half: {0}', 'Ви обрали другу половину: {0}', 'You chose the other half: {0}'),
  ('You already keep a pair of gates open', 'Ви вже тримаєте пару брам відкритою', 'You already keep a pair of gates open'),
  ('Needs {0} passive points', 'Потрібно пасивних очок: {0}', 'Needs {0} passive points'),
  ('Sigils', 'Сигіли', 'Sigils'),
  ('Win {0} fights at night', 'Виграйте вночі боїв: {0}', 'Win {0} fights at night'),
  ('Defeat {0} bosses', 'Здолайте босів: {0}', 'Defeat {0} bosses'),
  ('Win {0} fights beside a party', 'Виграйте із загоном боїв: {0}', 'Win {0} fights beside a party'),
  ('Take {0} blows', 'Прийміть ударів: {0}', 'Take {0} blows'),
  ('Land {0} combos', 'Виконайте комбо: {0}', 'Land {0} combos'),
  ('Win {0} fights', 'Виграйте боїв: {0}', 'Win {0} fights'),
  ('Class still to come', 'Клас іще попереду', 'Class still to come'),
  ('Path node', 'Вузол шляху', 'Path node'),
  ('Small node', 'Малий вузол', 'Small node'),
  ('Named node', 'Іменний вузол', 'Named node'),
  ('Keystone, a big gain with a cost', 'Ключовий камінь: великий здобуток за певну ціну', 'Keystone, a big gain with a cost'),
  ('Gate to the other side of the tree', 'Брама на інший бік дерева', 'Gate to the other side of the tree'),
  ('Fork, you can own one of the two', 'Розвилка: можна взяти одне з двох', 'Fork, you can own one of the two'),
  ('Growing node', 'Вузол, що росте', 'Growing node'),
  ('Cursed node, big power with a price', 'Проклятий вузол: велика сила за ціну', 'Cursed node, big power with a price'),
  ('Combo and answer node', 'Вузол комбо та відповідей', 'Combo and answer node'),
  ('Open the gates ({0} points)', 'Відкрити брами (очок: {0})', 'Open the gates ({0} points)'),
  ('The circle is full', 'Коло повне', 'The circle is full'),
  ('Full circle: {0} of {1}', 'Повне коло: {0} із {1}', 'Full circle: {0} of {1}'),
  ('Skill tree: drag to move, wheel or pinch to zoom, + and − keys', 'Дерево навичок: тягніть, щоб рухати; коліщатко, щипок або клавіші + та − змінюють масштаб', 'Skill tree: drag to move, wheel or pinch to zoom, + and − keys'),
  ('Whole tree', 'Усе дерево', 'Whole tree'),
  ('My start', 'Мій початок', 'My start'),
  ('Selected', 'Обраний', 'Selected'),
  ('The wide web', 'Широка мережа', 'The wide web'),
  ('The Thornweb, the skill tree shared by all classes, is new: 1,191 nodes instead of 838, with a new painted look. Vines of bronze, gems that light up when you own them, painted crests and a road of gold that shows your hero''s way.', 'Тернова Мережа, спільне дерево навичок усіх класів, тепер нова: 1191 вузол замість 838 і новий мальований вигляд. Бронзові лози, самоцвіти, що спалахують, коли стають вашими, мальовані герби й золота дорога, яка показує шлях вашого героя.', 'The Thornweb, the skill tree shared by all classes, is new: 1,191 nodes instead of 838, with a new painted look. Vines of bronze, gems that light up when you own them, painted crests and a road of gold that shows your hero''s way.'),
  ('Seven new lands stand between the old ones: Mimic, Artificer, Oathsworn, Twinsoul, Marshal, Hourkeeper and Augur. These classes come one by one in the next updates and their crests stay closed until then, but everyone can use the powers of their lands today.', 'Між старими землями постали сім нових: Мімік, Механік, Клятвеник, Двоєдушець, Маршал, Хранитель часу й Авгур. Ці класи приходитимуть один за одним у наступних оновленнях, доти їхні герби зачинені, але сили їхніх земель доступні всім уже сьогодні.', 'Seven new lands stand between the old ones: Mimic, Artificer, Oathsworn, Twinsoul, Marshal, Hourkeeper and Augur. These classes come one by one in the next updates and their crests stay closed until then, but everyone can use the powers of their lands today.'),
  ('Gates: four pairs stand on opposite sides of the tree. Opening a pair costs 3 points and puts you on the other side, and you can grow from both gates. A hero can keep one pair open. The road from the Warden to the Priest used to cost about 28 points.', 'Брами: чотири пари стоять на протилежних боках дерева. Відкрити пару коштує 3 очки, і ви опиняєтеся на іншому боці, а рости можна від обох брам. Герой може тримати відкритою одну пару. Раніше дорога від Вартового до Жерця коштувала близько 28 очок.', 'Gates: four pairs stand on opposite sides of the tree. Opening a pair costs 3 points and puts you on the other side, and you can grow from both gates. A hero can keep one pair open. The road from the Warden to the Priest used to cost about 28 points.'),
  ('Circles: own a whole circle of nodes and it wakes one more power, from a shield at the start of every fight to mana for every combo.', 'Кола: візьміть ціле коло вузлів, і воно пробудить ще одну силу, від щита на початку кожного бою до мани за кожне комбо.', 'Circles: own a whole circle of nodes and it wakes one more power, from a shield at the start of every fight to mana for every combo.'),
  ('Forks give you one of two powers, never both: stronger against fresh foes or against dying ones, stronger at night or safer by day, a quicker answer or a stronger one.', 'Розвилки дають одну з двох сил, ніколи обидві: дужчі удари по свіжих ворогах чи по тих, хто вже гине, сила вночі чи захист удень, швидша відповідь чи дужча.', 'Forks give you one of two powers, never both: stronger against fresh foes or against dying ones, stronger at night or safer by day, a quicker answer or a stronger one.'),
  ('Growing nodes get stronger with what your hero does: blows taken, fights won at night, combos landed, bosses defeated. What you do counts even before you learn the node.', 'Вузли, що ростуть, міцнішають від діянь вашого героя: отримані удари, перемоги вночі, виконані комбо, здолані боси. Діяння рахуються ще до того, як ви вивчите вузол.', 'Growing nodes get stronger with what your hero does: blows taken, fights won at night, combos landed, bosses defeated. What you do counts even before you learn the node.'),
  ('Cursed nodes give a lot and take something for it. Combo and answer nodes change how combos and answers work: a second answer before it has to rest, a combo that leaves its state on the foe, health and mana for a foe whose Poise you break.', 'Прокляті вузли багато дають і щось за це забирають. Вузли комбо та відповідей змінюють те, як працюють комбо й відповіді: друга відповідь до відпочинку, комбо, що лишає свій стан на ворогові, здоров''я й мана за зламану стійку ворога.', 'Cursed nodes give a lot and take something for it. Combo and answer nodes change how combos and answers work: a second answer before it has to rest, a combo that leaves its state on the foe, health and mana for a foe whose Poise you break.'),
  ('Fourteen new keystones with new ways to fight, seven on the outer ring and seven at the far edge.', 'Чотирнадцять нових ключових каменів із новими способами битися: сім на зовнішньому кільці й сім на далекому краю.', 'Fourteen new keystones with new ways to fight, seven on the outer ring and seven at the far edge.'),
  ('The far edge of the tree lies in fog. It opens where your hero owns a node near it.', 'Далекий край дерева лежить у тумані. Він розходиться там, де ваш герой має вузол поблизу.', 'The far edge of the tree lies in fog. It opens where your hero owns a node near it.'),
  ('Every hero moved to the new tree: it was grown again from your crest towards everything you owned, and points that did not fit are free to spend. Resets and refunds of single nodes are free for 7 days, so try things out.', 'Кожен герой перейшов на нове дерево: воно виросло наново від вашого герба до всього, що ви мали, а очки, яким не знайшлося місця, знову вільні. Скидання й повернення окремих вузлів безкоштовні 7 днів, тож експериментуйте.', 'Every hero moved to the new tree: it was grown again from your crest towards everything you owned, and points that did not fit are free to spend. Resets and refunds of single nodes are free for 7 days, so try things out.'),
  ('Find and filter lists what it finds with the price of the road, and can light up one kind of node. The road to a node tells you which forks and curses stand on it.', 'Пошук і фільтр показує знайдене списком разом із ціною дороги та вміє підсвітити один вид вузлів. Дорога до вузла каже, які розвилки й прокляття на ній стоять.', 'Find and filter lists what it finds with the price of the road, and can light up one kind of node. The road to a node tells you which forks and curses stand on it.'),
  ('The tree moves smoothly on phones, and small nodes and names step back when you look from far away.', 'Дерево плавно рухається на телефонах, а малі вузли й назви відступають, коли дивитеся здалеку.', 'The tree moves smoothly on phones, and small nodes and names step back when you look from far away.'),
  ('Mimic', 'Мімік', 'Mimic'),
  ('Twinsoul', 'Двоєдушець', 'Twinsoul'),
  ('Artificer', 'Механік', 'Artificer'),
  ('Augur', 'Авгур', 'Augur'),
  ('Hourkeeper', 'Хранитель часу', 'Hourkeeper'),
  ('Oathsworn', 'Клятвеник', 'Oathsworn'),
  ('Marshal', 'Маршал', 'Marshal'),
  ('to foes above 70% health', 'по ворогах, у яких понад 70% здоров''я', 'to foes above 70% health'),
  ('to foes under 30% health', 'по ворогах, у яких менш ніж 30% здоров''я', 'to foes under 30% health'),
  ('at night', 'уночі', 'at night'),
  ('by day', 'удень', 'by day'),
  ('while you fight alone', 'поки ви б''єтеся наодинці', 'while you fight alone'),
  ('for each ally beside you, up to 4', 'за кожного союзника поруч, щонайбільше за 4', 'for each ally beside you, up to 4'),
  ('while you are under 35% health', 'поки у вас менш ніж 35% здоров''я', 'while you are under 35% health'),
  ('while you are above 95% health', 'поки у вас понад 95% здоров''я', 'while you are above 95% health'),
  ('to foes whose Poise is broken', 'по ворогах зі зламаною стійкою', 'to foes whose Poise is broken'),
  ('to foes that carry a combo state', 'по ворогах, на яких є стан для комбо', 'to foes that carry a combo state'),
  ('in the first 2 turns of a fight', 'у перші 2 ходи бою', 'in the first 2 turns of a fight'),
  ('from turn 8 of a fight on', 'починаючи з 8 ходу бою', 'from turn 8 of a fight on'),
  ('from 3 steps away or more', 'з відстані від 3 кроків', 'from 3 steps away or more'),
  ('to foes right in front of you', 'по ворогах просто перед вами', 'to foes right in front of you'),
  ('to weakened foes', 'по ослаблених ворогах', 'to weakened foes'),
  ('while a shield covers you', 'поки вас укриває щит', 'while a shield covers you'),
  ('to foes that bleed, burn or are poisoned', 'по ворогах, які кровоточать, горять або отруєні', 'to foes that bleed, burn or are poisoned'),
  ('with everything that is not a combo', 'від усього, що не є комбо', 'with everything that is not a combo'),
  ('from foes above 70% health', 'від ворогів, у яких понад 70% здоров''я', 'from foes above 70% health'),
  ('from foes under 30% health', 'від ворогів, у яких менш ніж 30% здоров''я', 'from foes under 30% health'),
  ('from foes whose Poise is broken', 'від ворогів зі зламаною стійкою', 'from foes whose Poise is broken'),
  ('from foes that carry a combo state', 'від ворогів, на яких є стан для комбо', 'from foes that carry a combo state'),
  ('from foes right in front of you', 'від ворогів просто перед вами', 'from foes right in front of you'),
  ('from weakened foes', 'від ослаблених ворогів', 'from weakened foes'),
  ('from foes that bleed, burn or are poisoned', 'від ворогів, які кровоточать, горять або отруєні', 'from foes that bleed, burn or are poisoned'),
  ('−{0} combo damage', '−{0} шкоди комбо', '−{0} combo damage'),
  ('+{0} combo damage', '+{0} шкоди комбо', '+{0} combo damage'),
  ('−{0} damage of every kind', '−{0} будь-якої шкоди', '−{0} damage of every kind'),
  ('+{0} damage of every kind', '+{0} будь-якої шкоди', '+{0} damage of every kind'),
  ('−{0} damage {1}', '−{0} шкоди {1}', '−{0} damage {1}'),
  ('+{0} damage {1}', '+{0} шкоди {1}', '+{0} damage {1}'),
  ('you take {0} less damage', 'ви отримуєте на {0} менше шкоди', 'you take {0} less damage'),
  ('you take {0} more damage', 'ви отримуєте на {0} більше шкоди', 'you take {0} more damage'),
  ('you take {0} less damage {1}', 'ви отримуєте на {0} менше шкоди {1}', 'you take {0} less damage {1}'),
  ('you take {0} more damage {1}', 'ви отримуєте на {0} більше шкоди {1}', 'you take {0} more damage {1}'),
  ('you start every fight behind a shield of {0} of your max HP', 'ви починаєте кожен бій за щитом на {0} вашого макс. здоров''я', 'you start every fight behind a shield of {0} of your max HP'),
  ('you start every fight with {0} more of your mana', 'ви починаєте кожен бій, маючи на {0} більше мани', 'you start every fight with {0} more of your mana'),
  ('your foe starts every fight Off balance, ready for a combo', 'ворог починає кожен бій зі станом «Втрата рівноваги», готовий до комбо', 'your foe starts every fight Off balance, ready for a combo'),
  ('every combo heals you for {0} of your max HP', 'кожне комбо лікує вас на {0} макс. здоров''я', 'every combo heals you for {0} of your max HP'),
  ('every combo gives back {0} of your mana', 'кожне комбо повертає {0} вашої мани', 'every combo gives back {0} of your mana'),
  ('every combo shields you for {0} of your max HP', 'кожне комбо дає вам щит на {0} макс. здоров''я', 'every combo shields you for {0} of your max HP'),
  ('every combo takes {0} more Poise from the foe', 'кожне комбо знімає з ворога на {0} більше стійки', 'every combo takes {0} more Poise from the foe'),
  ('the first combo of a fight leaves its state on the foe, so you can cash it in again', 'перше комбо в бою лишає свій стан на ворогові, тож його можна розрядити ще раз', 'the first combo of a fight leaves its state on the foe, so you can cash it in again'),
  ('states you open last {0} turn longer', 'стани, які ви відкриваєте, тривають довше (ходів: {0})', 'states you open last {0} turn longer'),
  ('foes with broken Poise stay broken {0} turn longer', 'вороги зі зламаною стійкою довше не можуть оговтатися (ходів: {0})', 'foes with broken Poise stay broken {0} turn longer'),
  ('when you break a foe''s Poise, you heal {0} of your max HP', 'коли ви ламаєте стійку ворога, то відновлюєте {0} макс. здоров''я', 'when you break a foe''s Poise, you heal {0} of your max HP'),
  ('when you break a foe''s Poise, you get back {0} of your mana', 'коли ви ламаєте стійку ворога, то повертаєте {0} мани', 'when you break a foe''s Poise, you get back {0} of your mana'),
  ('your answer is {0} stronger', 'ваша відповідь на {0} сильніша', 'your answer is {0} stronger'),
  ('your answer is ready again {0} turn sooner', 'ваша відповідь готова знову раніше (ходів: {0})', 'your answer is ready again {0} turn sooner'),
  ('your answer can fire twice before it has to rest', 'ваша відповідь може спрацювати двічі, перш ніж їй треба відпочити', 'your answer can fire twice before it has to rest'),
  ('every skill also costs {0} of your max HP', 'кожне вміння ще й забирає {0} вашого макс. здоров''я', 'every skill also costs {0} of your max HP'),
  ('every foe you kill heals you for {0} of your max HP', 'кожен убитий ворог лікує вас на {0} макс. здоров''я', 'every foe you kill heals you for {0} of your max HP'),
  ('every foe you kill gives back {0} of your mana', 'кожен убитий ворог повертає {0} вашої мани', 'every foe you kill gives back {0} of your mana'),
  ('The skill tree has grown into a new shape. Your nodes were moved to the same places on it, points that were left are yours to spend, and resets are free for 7 days.', 'Дерево навичок набуло нової форми. Ваші вузли перенесено на ті самі місця, очки, що лишилися, можна витратити, а скидання безкоштовні 7 днів.', 'The skill tree has grown into a new shape. Your nodes were moved to the same places on it, points that were left are yours to spend, and resets are free for 7 days.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.34.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (9)
with t(k, uk, src) as (values
  ('e_fork_taken', 'Ви стоїте на розвилці й уже обрали інший бік. Спершу поверніть його', 'You stand at a fork and chose the other side. Give that one back first'),
  ('e_gate_costs', 'Відкрити пару брам коштує 3 пасивні очки', 'Opening a pair of gates costs 3 passive points'),
  ('e_gate_one_pair', 'Ви вже тримаєте одну пару брам відкритою. Спершу поверніть її', 'You already hold one pair of gates open. Give it back first'),
  ('l_web_gift_both', 'Сила повертається до вас: +{0} здоров''я, +{1} мани.', 'Strength comes back to you: +{0} HP, +{1} mana.'),
  ('l_web_gift_hp', 'Сила повертається до вас: +{0} здоров''я.', 'Strength comes back to you: +{0} HP.'),
  ('l_web_gift_mana', 'Сила повертається до вас: +{0} мани.', 'Strength comes back to you: +{0} mana.'),
  ('l_web_kept', 'Друга іскра: стан «{0}» не згасає.', 'Second Spark: {0} does not go out.'),
  ('l_web_start_mark', 'Ви обрали слушну мить: {0} починає зі станом «Втрата рівноваги».', 'You chose your moment: {0} starts Off balance.'),
  ('l_web_start_shield', 'Ви входите в бій за щитом на {0}.', 'You walk in behind a shield of {0}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.34.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (230)
with t(k, uk, src) as (values
  ('Gates', 'Брами', 'Gates'),
  ('Growing', 'Ростуть', 'Growing'),
  ('Combo and answer', 'Комбо й відповіді', 'Combo and answer'),
  ('Wild Hollow', 'Дика улоговина', 'Wild Hollow'),
  ('Mimic', 'Мімік', 'Mimic'),
  ('Twinsoul', 'Двоєдушець', 'Twinsoul'),
  ('Artificer', 'Механік', 'Artificer'),
  ('Augur', 'Авгур', 'Augur'),
  ('Hourkeeper', 'Хранитель часу', 'Hourkeeper'),
  ('Oathsworn', 'Клятвеник', 'Oathsworn'),
  ('Marshal', 'Маршал', 'Marshal'),
  ('Opener or Closer', 'Початок чи кінець', 'Opener or Closer'),
  ('Night or Day', 'Ніч чи день', 'Night or Day'),
  ('Long or Loud', 'Довго чи гучно', 'Long or Loud'),
  ('Shield or Spur', 'Щит чи острога', 'Shield or Spur'),
  ('Lone or Pack', 'Сам чи зі зграєю', 'Lone or Pack'),
  ('Coin or Luck', 'Монета чи удача', 'Coin or Luck'),
  ('Stone or Reed', 'Камінь чи очерет', 'Stone or Reed'),
  ('Break or Bury', 'Зламати чи поховати', 'Break or Bury'),
  ('Ash Gate', 'Попільна брама', 'Ash Gate'),
  ('Moss Gate', 'Мохова брама', 'Moss Gate'),
  ('Moon Gate', 'Місячна брама', 'Moon Gate'),
  ('Rune Gate', 'Рунна брама', 'Rune Gate'),
  ('Two stones that remember each other.', 'Два камені, що пам''ятають одне одного.', 'Two stones that remember each other.'),
  ('Opener', 'Зачинатель', 'Opener'),
  ('Hit them while they are still smiling.', 'Бий, поки вони ще всміхаються.', 'Hit them while they are still smiling.'),
  ('Closer', 'Завершувач', 'Closer'),
  ('You never leave a job half done.', 'Ви ніколи не кидаєте справу на півдорозі.', 'You never leave a job half done.'),
  ('Child of Night', 'Дитя ночі', 'Child of Night'),
  ('The dark was always kinder to you.', 'Темрява завжди була до вас добрішою.', 'The dark was always kinder to you.'),
  ('Child of Day', 'Дитя дня', 'Child of Day'),
  ('Nothing bad happens at noon.', 'Опівдні не стається нічого лихого.', 'Nothing bad happens at noon.'),
  ('Long Shadow Play', 'Довга гра тіней', 'Long Shadow Play'),
  ('Let it burn a little longer.', 'Хай погорить іще трохи.', 'Let it burn a little longer.'),
  ('Loud Finish', 'Гучний фінал', 'Loud Finish'),
  ('If you end it, end it loudly.', 'Якщо вже завершувати, то гучно.', 'If you end it, end it loudly.'),
  ('Ready Shield', 'Щит напоготові', 'Ready Shield'),
  ('Up again before the echo dies.', 'Знову піднятий, перш ніж згасне луна.', 'Up again before the echo dies.'),
  ('Sharp Spur', 'Гостра острога', 'Sharp Spur'),
  ('They will think twice. They will not get a third.', 'Двічі вони подумають. Третього разу не буде.', 'They will think twice. They will not get a third.'),
  ('Lone Hunter', 'Самотній мисливець', 'Lone Hunter'),
  ('Nobody to wait for, nobody to bury.', 'Нема на кого чекати, нема кого ховати.', 'Nobody to wait for, nobody to bury.'),
  ('Pack Hunter', 'Мисливець зграї', 'Pack Hunter'),
  ('You have stopped counting who saved whom.', 'Ви вже не лічите, хто кого врятував.', 'You have stopped counting who saved whom.'),
  ('Heavy Purse', 'Важкий гаманець', 'Heavy Purse'),
  ('It hits the table with a good sound.', 'Він падає на стіл із гарним звуком.', 'It hits the table with a good sound.'),
  ('Lucky Find', 'Щаслива знахідка', 'Lucky Find'),
  ('You only looked under the leaves.', 'Ви лише зазирнули під листя.', 'You only looked under the leaves.'),
  ('Stone', 'Камінь', 'Stone'),
  ('The storm breaks on it.', 'Буря розбивається об нього.', 'The storm breaks on it.'),
  ('Reed', 'Очерет', 'Reed'),
  ('The storm passes over it.', 'Буря проходить над ним.', 'The storm passes over it.'),
  ('Breaker', 'Руйнівник', 'Breaker'),
  ('Every stance has a loose stone in it.', 'У кожній стійці є розхитаний камінь.', 'Every stance has a loose stone in it.'),
  ('Gravedigger', 'Гробар', 'Gravedigger'),
  ('They are down. See that they stay down.', 'Вони лежать. Подбайте, щоб і не підвелися.', 'They are down. See that they stay down.'),
  ('Old Scars', 'Старі шрами', 'Old Scars'),
  ('Every one of them has a story, and you are in all of them.', 'У кожного своя історія, і в усіх них є ви.', 'Every one of them has a story, and you are in all of them.'),
  ('Night Walker', 'Нічний мандрівник', 'Night Walker'),
  ('The road knows your step in the dark.', 'Дорога впізнає ваш крок у темряві.', 'The road knows your step in the dark.'),
  ('Hundred Echoes', 'Сто відлунь', 'Hundred Echoes'),
  ('The hundredth sounds nothing like the first.', 'Соте звучить зовсім не так, як перше.', 'The hundredth sounds nothing like the first.'),
  ('Giant Slayer', 'Убивця велетнів', 'Giant Slayer'),
  ('The bigger they are, the longer the song about it.', 'Що вони більші, то довша про це пісня.', 'The bigger they are, the longer the song about it.'),
  ('Long Road', 'Довга дорога', 'Long Road'),
  ('A thousand miles, and the boots still fit.', 'Тисяча миль, а чоботи й досі впору.', 'A thousand miles, and the boots still fit.'),
  ('Shield Brother', 'Побратим по щиту', 'Shield Brother'),
  ('Everyone at this table came back.', 'Усі за цим столом повернулися.', 'Everyone at this table came back.'),
  ('Glass Oath', 'Скляна клятва', 'Glass Oath'),
  ('You promised to shine. You did not promise to last.', 'Ви обіцяли сяяти. Встояти ви не обіцяли.', 'You promised to shine. You did not promise to last.'),
  ('Moon Debt', 'Борг місяця', 'Moon Debt'),
  ('She lends by night and collects by day.', 'Уночі він позичає, а вдень стягує.', 'She lends by night and collects by day.'),
  ('Blood Pact', 'Кривавий пакт', 'Blood Pact'),
  ('The ink is warm. It is always warm.', 'Чорнило тепле. Воно завжди тепле.', 'The ink is warm. It is always warm.'),
  ('Restless Grave', 'Неспокійна могила', 'Restless Grave'),
  ('You buried it. It did not stay buried, and neither do you.', 'Ви поховали її. Вона не лишилася в землі, і ви теж.', 'You buried it. It did not stay buried, and neither do you.'),
  ('Hollow Crown', 'Порожня корона', 'Hollow Crown'),
  ('It makes you bigger. There is just less of you inside.', 'Вона робить вас більшими. Тільки всередині вас стає менше.', 'It makes you bigger. There is just less of you inside.'),
  ('Quick Wits', 'Бистрий розум', 'Quick Wits'),
  ('The next idea is already on its way.', 'Наступна думка вже в дорозі.', 'The next idea is already on its way.'),
  ('Second Guard', 'Друга сторожа', 'Second Guard'),
  ('One hand answers. The other was waiting too.', 'Одна рука відповідає. Друга теж чекала.', 'One hand answers. The other was waiting too.'),
  ('Second Spark', 'Друга іскра', 'Second Spark'),
  ('The first fire of the day never goes out at once.', 'Перший вогонь дня ніколи не гасне відразу.', 'The first fire of the day never goes out at once.'),
  ('Marked Prey', 'Мічена здобич', 'Marked Prey'),
  ('You chose it before it saw you.', 'Ви обрали її, перш ніж вона вас побачила.', 'You chose it before it saw you.'),
  ('Spoils of the Broken', 'Здобич зі зламаних', 'Spoils of the Broken'),
  ('When a stance falls, everything in its pockets falls too.', 'Коли падає стійка, падає і все, що було в кишенях.', 'When a stance falls, everything in its pockets falls too.'),
  ('Stone Vow', 'Кам''яна обітниця', 'Stone Vow'),
  ('You will not move first, and you will not move at all.', 'Ви не рушите першими, і не рушите взагалі.', 'You will not move first, and you will not move at all.'),
  ('Twin Fates', 'Дві долі', 'Twin Fates'),
  ('One of you wins, whatever the hour.', 'Котрийсь із вас переможе, хоч яка година.', 'One of you wins, whatever the hour.'),
  ('Overpressure', 'Надтиск', 'Overpressure'),
  ('The needle is in the red. Good.', 'Стрілка в червоному. Добре.', 'The needle is in the red. Good.'),
  ('Loaded Dice', 'Обважені кості', 'Loaded Dice'),
  ('They always land well. They never land big.', 'Вони завжди падають добре. Вони ніколи не падають щедро.', 'They always land well. They never land big.'),
  ('Last Hour', 'Остання година', 'Last Hour'),
  ('There is only this hour, and it is running out for them.', 'Є тільки ця година, і для них вона спливає.', 'There is only this hour, and it is running out for them.'),
  ('Lost Road', 'Загублена дорога', 'Lost Road'),
  ('The best things were never on the map.', 'Найкращого ніколи не було на мапі.', 'The best things were never on the map.'),
  ('Held Breath', 'Затамований подих', 'Held Breath'),
  ('One breath in. Everything goes out with it.', 'Один вдих. З видихом виходить усе.', 'One breath in. Everything goes out with it.'),
  ('Nobody', 'Ніхто', 'Nobody'),
  ('Who hit you? Nobody. Nobody at all.', 'Хто вас ударив? Ніхто. Зовсім ніхто.', 'Who hit you? Nobody. Nobody at all.'),
  ('Eclipse', 'Затемнення', 'Eclipse'),
  ('For one long minute, both of you were awake.', 'На одну довгу хвилину прокинулися ви обоє.', 'For one long minute, both of you were awake.'),
  ('Grand Engine', 'Великий рушій', 'Grand Engine'),
  ('It cannot be stopped. It also cannot turn.', 'Його не спинити. Повернути він теж не може.', 'It cannot be stopped. It also cannot turn.'),
  ('Written Fate', 'Написана доля', 'Written Fate'),
  ('It was always going to end like this. You read ahead.', 'Усе мало скінчитися саме так. Ви прочитали наперед.', 'It was always going to end like this. You read ahead.'),
  ('No Tomorrow', 'Без завтра', 'No Tomorrow'),
  ('The hour when even wolves go home.', 'Година, коли навіть вовки йдуть додому.', 'The hour when even wolves go home.'),
  ('Final Oath', 'Остання клятва', 'Final Oath'),
  ('One of you will not walk away. You swore it.', 'Один із вас звідси не піде. Ви поклялися.', 'One of you will not walk away. You swore it.'),
  ('Crown of Banners', 'Корона стягів', 'Crown of Banners'),
  ('Forty flags behind you, and one voice in front.', 'Сорок прапорів позаду, і один голос попереду.', 'Forty flags behind you, and one voice in front.'),
  ('Stolen Hide', 'Украдена шкура', 'Stolen Hide'),
  ('It fits better than it should.', 'Сидить краще, ніж мала б.', 'It fits better than it should.'),
  ('False Face', 'Фальшиве обличчя', 'False Face'),
  ('They were looking at the wrong one.', 'Вони дивилися не на того.', 'They were looking at the wrong one.'),
  ('Echo Chamber', 'Кімната відлунь', 'Echo Chamber'),
  ('Everything you do comes back once more.', 'Усе, що ви робите, повертається ще раз.', 'Everything you do comes back once more.'),
  ('Quick Study', 'Швидке навчання', 'Quick Study'),
  ('Seen once, learned for good.', 'Раз побачене вивчено назавжди.', 'Seen once, learned for good.'),
  ('Perfect Copy', 'Досконала копія', 'Perfect Copy'),
  ('Even the scar is in the right place.', 'Навіть шрам на своєму місці.', 'Even the scar is in the right place.'),
  ('Stolen Thunder', 'Украдений грім', 'Stolen Thunder'),
  ('You liked their finishing blow. Now it is your finishing blow.', 'Вам сподобався їхній останній удар. Тепер він ваш.', 'You liked their finishing blow. Now it is your finishing blow.'),
  ('Thousand Faces', 'Тисяча облич', 'Thousand Faces'),
  ('None of them is yours, and all of them are.', 'Жодне з них не ваше, і всі вони ваші.', 'None of them is yours, and all of them are.'),
  ('Two Hearts', 'Два серця', 'Two Hearts'),
  ('When one of them stops, the other counts the beats.', 'Коли одне спиняється, друге лічить удари.', 'When one of them stops, the other counts the beats.'),
  ('Noon Blade', 'Полуденний клинок', 'Noon Blade'),
  ('Forged under a sun with no shadows.', 'Викуваний під сонцем без тіней.', 'Forged under a sun with no shadows.'),
  ('Dusk and Dawn', 'Сутінки й світанок', 'Dusk and Dawn'),
  ('Twice a day the two of them agree.', 'Двічі на день вони обоє згодні.', 'Twice a day the two of them agree.'),
  ('Long Shadow', 'Довга тінь', 'Long Shadow'),
  ('It arrives a step before you do.', 'Вона приходить на крок раніше за вас.', 'It arrives a step before you do.'),
  ('High Noon', 'Рівно опівдні', 'High Noon'),
  ('The light leaves them nowhere to stand.', 'Світло не лишає їм де стати.', 'The light leaves them nowhere to stand.'),
  ('Deep Midnight', 'Глупа північ', 'Deep Midnight'),
  ('Between Lights', 'Між світлом і світлом', 'Between Lights'),
  ('Neither day nor night has a claim on you.', 'Ні день, ні ніч не мають на вас права.', 'Neither day nor night has a claim on you.'),
  ('Spare Parts', 'Запасні частини', 'Spare Parts'),
  ('Half of the coat is pockets, half of the pockets are armour.', 'Половина плаща — кишені, половина кишень — броня.', 'Half of the coat is pockets, half of the pockets are armour.'),
  ('Black Powder', 'Чорний порох', 'Black Powder'),
  ('Keep it dry. Keep it far from the forge. Keep it close.', 'Тримайте сухим. Тримайте далеко від горна. Тримайте при собі.', 'Keep it dry. Keep it far from the forge. Keep it close.'),
  ('Brass Works', 'Латунна майстерня', 'Brass Works'),
  ('It ticks when it walks.', 'Воно цокає, коли йде.', 'It ticks when it walks.'),
  ('Pressure Valve', 'Клапан тиску', 'Pressure Valve'),
  ('It has to go somewhere.', 'Воно мусить кудись подітися.', 'It has to go somewhere.'),
  ('Steam Lord', 'Володар пари', 'Steam Lord'),
  ('A furnace on two legs.', 'Піч на двох ногах.', 'A furnace on two legs.'),
  ('Siege Bolts', 'Облогові болти', 'Siege Bolts'),
  ('Made for gates. They work on everything else too.', 'Зроблені для брам. На все інше теж діють.', 'Made for gates. They work on everything else too.'),
  ('Full Steam', 'Повна пара', 'Full Steam'),
  ('Every bolt weighed, every string tuned.', 'Кожен болт зважено, кожну тятиву настроєно.', 'Every bolt weighed, every string tuned.'),
  ('Third Eye', 'Третє око', 'Third Eye'),
  ('The other two only show you what is there.', 'Два інші показують лише те, що є.', 'The other two only show you what is there.'),
  ('Fair Omen', 'Добра прикмета', 'Fair Omen'),
  ('Three white birds, flying left to right.', 'Три білі птахи летять зліва направо.', 'Three white birds, flying left to right.'),
  ('Marked Deck', 'Мічена колода', 'Marked Deck'),
  ('Fate shuffles. You cut.', 'Доля тасує. Ви знімаєте.', 'Fate shuffles. You cut.'),
  ('Ill Omen', 'Лиха прикмета', 'Ill Omen'),
  ('You did not bring the bad news. You are the bad news.', 'Ви не принесли лиху звістку. Ви і є лиха звістка.', 'You did not bring the bad news. You are the bad news.'),
  ('Fate''s Hand', 'Рука долі', 'Fate''s Hand'),
  ('Five cards, and all of them say the same thing.', 'П''ять карт, і всі кажуть одне.', 'Five cards, and all of them say the same thing.'),
  ('Second Sight', 'Друге бачення', 'Second Sight'),
  ('Stacked Deck', 'Підтасована колода', 'Stacked Deck'),
  ('Luck is a card you put there yourself.', 'Удача — це карта, яку ви поклали туди самі.', 'Luck is a card you put there yourself.'),
  ('Judge''s Hand', 'Рука судді', 'Judge''s Hand'),
  ('The sentence was read out years ago.', 'Вирок зачитали багато років тому.', 'The sentence was read out years ago.'),
  ('Slow Hour', 'Повільна година', 'Slow Hour'),
  ('The blow is still on its way. You have had lunch.', 'Удар іще в дорозі. Ви вже пообідали.', 'The blow is still on its way. You have had lunch.'),
  ('Borrowed Time', 'Позичений час', 'Borrowed Time'),
  ('You will give it back. Later.', 'Ви його повернете. Згодом.', 'You will give it back. Later.'),
  ('Turning Glass', 'Перевернуте скло', 'Turning Glass'),
  ('Turn it over and begin again.', 'Переверніть і почніть спочатку.', 'Turn it over and begin again.'),
  ('Sandstorm', 'Піщана буря', 'Sandstorm'),
  ('Each grain used to be a king.', 'Кожна піщинка колись була королем.', 'Each grain used to be a king.'),
  ('Stopped Clock', 'Спинений годинник', 'Stopped Clock'),
  ('Right twice a day, and unbeaten the rest of it.', 'Двічі на день правий, а решту дня неподоланий.', 'Right twice a day, and unbeaten the rest of it.'),
  ('Sands of Ages', 'Піски віків', 'Sands of Ages'),
  ('A thousand years of sand, all in one place.', 'Тисяча років піску, і весь в одному місці.', 'A thousand years of sand, all in one place.'),
  ('Lost Minute', 'Загублена хвилина', 'Lost Minute'),
  ('Nobody remembers it. You used it well.', 'Ніхто її не пам''ятає. Ви скористалися нею добре.', 'Nobody remembers it. You used it well.'),
  ('First Vow', 'Перша обітниця', 'First Vow'),
  ('Spoken at seven, to a dog. Kept ever since.', 'Дане в сім років, собаці. Дотримане й досі.', 'Spoken at seven, to a dog. Kept ever since.'),
  ('You said you would stand here. So you stand here.', 'Ви сказали, що стоятимете тут. То й стоїте.', 'You said you would stand here. So you stand here.'),
  ('Iron Word', 'Залізне слово', 'Iron Word'),
  ('Promises weigh something. So do you.', 'Обіцянки щось та важать. Ви теж.', 'Promises weigh something. So do you.'),
  ('Kept Promise', 'Дотримана обіцянка', 'Kept Promise'),
  ('You told them you would be back.', 'Ви казали їм, що повернетеся.', 'You told them you would be back.'),
  ('Heavy Heart', 'Важке серце', 'Heavy Heart'),
  ('You swore nobody would pass.', 'Ви присяглися, що ніхто не пройде.', 'You swore nobody would pass.'),
  ('Sworn Enemy', 'Заклятий ворог', 'Sworn Enemy'),
  ('There is a name on the blade. It is not yours.', 'На клинку є ім''я. Воно не ваше.', 'There is a name on the blade. It is not yours.'),
  ('Field Orders', 'Польові накази', 'Field Orders'),
  ('Three words, and the line moves.', 'Три слова, і стрій рушає.', 'Three words, and the line moves.'),
  ('Drilled Ranks', 'Вишколені лави', 'Drilled Ranks'),
  ('Step, shield, step, shield.', 'Крок, щит, крок, щит.', 'Step, shield, step, shield.'),
  ('Battle Standard', 'Бойовий штандарт', 'Battle Standard'),
  ('While it stands, so do they.', 'Поки він стоїть, стоять і вони.', 'While it stands, so do they.'),
  ('Vanguard', 'Авангард', 'Vanguard'),
  ('First through the gate, every time.', 'Першими крізь браму, щоразу.', 'First through the gate, every time.'),
  ('War Council', 'Воєнна рада', 'War Council'),
  ('Let them tire. Then let them learn.', 'Хай стомляться. А тоді хай навчаться.', 'Let them tire. Then let them learn.'),
  ('Iron Column', 'Залізна колона', 'Iron Column'),
  ('It only goes forward.', 'Вона йде лише вперед.', 'It only goes forward.'),
  ('The horn sounds once more.', 'Ріг сурмить іще раз.', 'The horn sounds once more.'),
  ('Out of the light, out of the arrow.', 'Геть зі світла, геть від стріли.', 'Out of the light, out of the arrow.'),
  ('Hold it. Hold it. Now.', 'Тримай. Тримай. Тепер.', 'Hold it. Hold it. Now.'),
  ('You flinch a heartbeat before the blow is thrown.', 'Ви здригаєтеся за мить до удару.', 'You flinch a heartbeat before the blow is thrown.'),
  ('Bearhide', 'Ведмежа шкура', 'Bearhide'),
  ('Wear the bear, and the bear wears you.', 'Одягніть ведмедя, і ведмідь одягне вас.', 'Wear the bear, and the bear wears you.'),
  ('Beast Masks', 'Звірячі маски', 'Beast Masks'),
  ('Everything is easier with teeth on both sides.', 'Усе легше, коли зуби з обох боків.', 'Everything is easier with teeth on both sides.'),
  ('Green Shade', 'Зелена тінь', 'Green Shade'),
  ('Bone Clockwork', 'Кістяний механізм', 'Bone Clockwork'),
  ('Written Stars', 'Записані зорі', 'Written Stars'),
  ('Read them slowly. They are long dead.', 'Читайте їх поволі. Вони давно мертві.', 'Read them slowly. They are long dead.'),
  ('Evening Bell', 'Вечірній дзвін', 'Evening Bell'),
  ('It rings for whoever is still outside.', 'Він дзвонить для тих, хто ще надворі.', 'It rings for whoever is still outside.'),
  ('Old Rope', 'Стара мотузка', 'Old Rope'),
  ('Every trick begins with an old rope.', 'Кожен фокус починається зі старої мотузки.', 'Every trick begins with an old rope.'),
  ('Hunter''s Word', 'Слово мисливця', 'Hunter''s Word'),
  ('You never leave a wounded animal in the woods.', 'Ви ніколи не лишаєте пораненого звіра в лісі.', 'You never leave a wounded animal in the woods.'),
  ('Drill Yard', 'Плац', 'Drill Yard'),
  ('Again. Again. Again.', 'Ще раз. Ще раз. Ще раз.', 'Again. Again. Again.'),
  ('Nobody ever put a crest here. Nobody ever said why.', 'Ніхто ніколи не ставив тут герба. Ніхто ніколи не казав чому.', 'Nobody ever put a crest here. Nobody ever said why.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.34.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
