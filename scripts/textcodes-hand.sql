
-- Hand-made codes for lines built from several pieces (the client has its own renderer for these,
-- see CUSTOM in src/lib/textcodes.ts).
-- l_hit: your blow. p = [label, damage, damage type, critical, resist (-1..1), extra note, HP drained]
select pg_temp.tc_patch('public.battle_hit_v0170(public.battles,numeric,boolean,text,text)'::regprocedure, jsonb_build_array(
  jsonb_build_array($tc$public.log_entry(b.turn, 'hero', txt);
  phase0 :=$tc$::text,
    $tc$public.log_ev(b.turn, 'hero', 'l_hit', jsonb_build_array(label, dmg, dtype, crit, round(r, 3), note, greatest(coalesce(heal, 0), 0)), txt);
  phase0 :=$tc$::text)));
-- l_skill_used: "Second Wind!" p = [skill name]
select pg_temp.tc_patch('public.battle_use_skill_core(public.battles,public.skills)'::regprocedure, jsonb_build_array(
  jsonb_build_array($tc$public.log_entry(b.turn, 'hero', sk.name || '!')$tc$::text,
    $tc$public.log_ev(b.turn, 'hero', 'l_skill_used', jsonb_build_array(sk.name), sk.name || '!')$tc$::text)));
