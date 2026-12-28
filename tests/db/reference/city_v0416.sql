-- The city's answer, the priorities of a hero's instinct and three small helpers as they were before migration 0325 (v0.42.0), for lighter_answers.test.mjs.
-- Only the names of these functions differ: they live in pg_temp and call each other there.

CREATE OR REPLACE FUNCTION pg_temp.ref_quest_afar(q quests)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select q.npc = 'steward' and q.kind in ('land', 'zone', 'kill') and coalesce((
    select g.land <> h.region
      from (select case q.kind when 'land' then q.target
                               when 'zone' then (select z.region from public.zones z where z.id = q.target)
                               else (select z.region from public.monsters m join public.zones z on z.id = m.zone_id where m.id = q.target) end as land) g,
           public.sides s join public.city_spots cs on cs.id = lower(s.capital) || '_steward' join public.zones h on h.id = cs.city
     where s.id = split_part(q.id, '_', 2)), false)
$function$;

CREATE OR REPLACE FUNCTION pg_temp.ref_upgrade_cost(i inventory, t item_templates)
 RETURNS integer
 LANGUAGE sql
 STABLE
AS $function$
  select least(2147483647, ceil(public.upgrade_cost_v0110(i, t)::numeric * 2.0
                                * greatest(0.5, 1 + public.side_fx(i.character_id, 'smith_pct'))))::int
$function$;

CREATE OR REPLACE FUNCTION pg_temp.ref_get_city_state_core()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.characters; bs record; posts text[]; /* v0344 */
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into bs from public.belt_stats(c.id);
  posts := public.board_posts(c.level, c.side, (select z.region from public.zones z where z.id = c.location));   -- v0344
  return json_build_object(
    'belt', (select consumable_id from public.character_belt where character_id = c.id),
    'belt_per_fight', bs.uses,
    'pouch_max', case when exists (select 1 from public.admins a where a.user_id = c.user_id)
                      then public.pouch_max() else bs.carry end,
    'belt_item', (select public.inv_name(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id
                   where i.character_id = c.id and i.equipped and t.slot = 'belt' order by i.id limit 1),
    'pouch', coalesce((select json_object_agg(consumable_id, qty) from public.character_consumables
                        where character_id = c.id and qty > 0), '{}'::json),
    'shop', coalesce((select json_agg(k order by k.sort, k.id) from public.consumables k where k.base_id is null or exists (select 1 from public.character_consumables x where x.character_id = c.id and x.consumable_id = k.id and x.qty > 0)
      or exists (select 1 from public.character_belt x where x.character_id = c.id and k.id in (x.consumable_id, x.mana_id))), '[]'::json),
    'upgrade_max', public.upgrade_max(),
    'upgrade_step', public.upgrade_step(),
    'upgrades', coalesce((select json_object_agg(i.id, json_build_object('upgrade', i.upgrade, 'cost', pg_temp.ref_upgrade_cost(i, t)))
                            from public.inventory i join public.item_templates t on t.id = i.item_id
                           where i.character_id = c.id), '{}'::json),
    'quests', coalesce((select json_agg(json_build_object(
        'id', q.id, 'npc', q.npc, 'title', q.title, 'intro', q.intro, 'min_level', q.min_level,
        'kind', q.kind, 'target', q.target, 'need', q.need, 'repeatable', q.repeatable, 'afar', pg_temp.ref_quest_afar(q) /* v0409 */,
        'reward_gold', q.reward_gold, 'reward_xp', q.reward_xp,
        'reward_item', (select name from public.item_templates where id = q.reward_item),
        'reward_consumable', (select name from public.consumables where id = q.reward_consumable),
        'reward_qty', q.reward_qty, 'reward_relic', (select name from public.story_relics where id = q.reward_relic),
        'status', cq.status, 'progress', coalesce(cq.progress, 0), 'times_done', coalesce(cq.times_done, 0),
        'available_at', case when q.repeatable and cq.status = 'claimed' then cq.claimed_at + public.bounty_cooldown() end)
        order by q.npc, q.sort)
      from public.quests q
      left join public.character_quests cq on cq.quest_id = q.id and cq.character_id = c.id
      where (cq.status in ('active','ready'))
         or (q.min_level <= c.level + case when q.npc = 'steward' then 6 else 2 end /* v0344 */ and not (q.id like 'story\_%' and c.side is not null) and (q.id not like 'first\_%' or q.id like 'first\_' || coalesce(c.side, '-') || '\_%') and (q.max_level is null or c.level <= q.max_level)
             and (q.npc <> 'board' or q.id = any(posts) /* v0344 */)
             and (q.requires is null or exists (select 1 from public.character_quests p
                   where p.character_id = c.id and p.quest_id = q.requires and p.times_done > 0))
             and (cq.status is null or q.repeatable))), '[]'::json),
    'story_done', coalesce((select json_agg(cq.quest_id order by cq.quest_id) from public.character_quests cq
                              where cq.character_id = c.id and cq.times_done > 0 and cq.quest_id like 'story\_%'), '[]'::json),   /* v0215 */
    'quest_max_active', public.quest_max_active(),
    'auction_level', public.auction_level(),
    'auction_max_listings', public.auction_max_listings(),
    'my_listings', coalesce((select json_agg(public.auction_entry(l) order by l.id desc)
        from (select * from public.auction_listings where seller_id = c.id
                 and (status = 'open' or closed_at > now() - interval '3 days')
               order by id desc limit 30) l), '[]'::json)
  );
end $function$;

CREATE OR REPLACE FUNCTION pg_temp.ref_cm_priority(cm jsonb, sk skills)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when cm is null then 0
    when sk.fx ? 'song' and (cm -> 'song') is null then 85
    when sk.fx ? 'finale' and public.cm_i(cm -> 'song', 'cres') >= 4 then 88
    when cm ? 'uw' and sk.fx ? 'great' and public.cm_i(cm, 'n') >= 4 then 72   /* v0359 */
    when cm ? 'uw' and sk.fx ? 'held' and public.cm_i(cm, 'n') >= 4 then 60
    when cm ? 'wa' and sk.fx ? 'pour' and public.cm_i(cm, 'n') >= 4 then 64   /* v0358 */
    when cm ? 'wa' and sk.fx ? 'held' and public.cm_i(cm, 'n') >= 4 then 60
    when cm ? 'wa' and sk.fx ? 'find' and public.cm_i(cm, 'bt') = 0 then 58
    when cm ? 'wk' and sk.fx ? 'toll' and public.cm_i(cm, 'n') >= 3 then 64   /* v0357 */
    when cm ? 'wk' and sk.fx ? 'out' and cm ? 'gh' then 60
    when cm ? 'wk' and sk.fx ? 'gone' and (cm ? 'bo' or (cm ? 'bh' and public.cm_i(cm, 'bh') < public.cm_i(cm, 'bm') / 2)) then 62
    when cm ? 'wk' and sk.fx ? 'wick' and public.cm_i(cm, 'wk') < public.cm_i(cm, 'wm') then 45
    when cm ->> 'k' = 'luck' and length(cm ->> 'rw') = 2 and sk.mult > 0 and public.row_pay(cm, (cm ->> 'rw') || public.card_suit(sk)) ->> 'k' = 'same' then 66   /* v0356 */
    when cm ->> 'c' = 'augur' and sk.fx ? 'pour' and public.cm_i(cm, 'n') >= 4 then 64
    when cm ->> 'k' = 'luck' and length(cm ->> 'rw') = 2 and sk.mult > 0 and public.row_pay(cm, (cm ->> 'rw') || public.card_suit(sk)) ->> 'k' = 'mix' then 60
    when cm ->> 'c' = 'augur' and sk.fx ? 'await' and jsonb_array_length(coalesce(cm -> 'aw', '[]'::jsonb)) >= 2 then 56
    when cm ->> 'c' = 'augur' and sk.fx ? 'sure' and sk.mult = 0 and public.cm_i(cm, 'n') < 3 then 40
    when cm ->> 'c' = 'hourkeeper' and sk.fx ? 'pour' and public.cm_i(cm, 'n') >= 5 then 64   /* v0355 */
    when cm ->> 'c' = 'hourkeeper' and sk.fx ? 'owe' and public.owed(cm) > 0 then 62
    when cm ->> 'c' = 'hourkeeper' and sk.fx ? 'credit' and public.owed(cm) < 2 then 58
    when cm ->> 'c' = 'hourkeeper' and sk.fx ? 'again' and coalesce((cm -> 'mem' -> -1 ->> 'd')::numeric, 0) > 0 then 52
    when sk.fx ? 'held' and cm ->> 'c' in ('marshal', 'hourkeeper') and public.cm_i(cm, 'n') >= 4 then 60   /* v0354 */
    when sk.fx ? 'chorus' and cm ? 'oh' and public.cm_i(cm, 'n') >= 4 then 62   /* v0353 */
    when sk.fx ? 'breaks' then case when cm ? 'ob' and (public.cm_i(cm, 'n') >= 6 or public.oath_late(cm)) then 74 else 0 end   /* v0352 */
    when sk.fx ? 'swears' and cm ? 'kn' and not cm ? 'ob' then 66
    when sk.fx ? 'heavy' and cm ? 'ob' and public.cm_i(cm, 'n') >= 6 then 62
    when sk.fx ? 'vent' then case when public.cm_i(cm, 'n') + 2 >= public.cm_top(cm) and public.cm_x(cm, 'press:safe') < 0.5 then 93 else 0 end   /* v0351 */
    when cm ->> 'k' = 'likeness' and sk.fx ? 'echo' and sk.mult > 0 and public.cm_i(cm, 'n') >= public.cm_top(cm) then 75   /* v0350 */
    when cm ->> 'k' = 'hunger' and sk.fx ? 'echo' and sk.mult > 0 and public.cm_i(cm, 'n') >= 4 then 70
    when cm ->> 'k' = 'grit' and sk.mult > 0 and public.cm_i(cm, 'n') >= 5 then 70
    when cm ->> 'k' in ('chi', 'aim') and sk.mult > 0 and public.cm_i(cm, 'n') >= (case cm ->> 'k' when 'chi' then 5 else 3 end) then 70
    when cm ->> 'k' = 'momentum' and (sk.exec_below > 0 or sk.mult * sk.hits >= 2.5) and public.cm_i(cm, 'n') >= 4 then 60
    when cm ->> 'k' = 'attune' and sk.kind = 'magic' and sk.mult > 0 and cm ? 'el' and cm ->> 'el' <> sk.dmg_type then 50
    when cm ->> 'k' = 'harmony' and cm ->> 'h' = 'atk' and sk.mult = 0 then 40
    when cm ->> 'k' = 'grace' and sk.mult = 0 and (sk.heal_pct > 0 or sk.shield_pct > 0) then 30
    else 0 end
$function$;

CREATE OR REPLACE FUNCTION pg_temp.ref_tier_pow(p_tier numeric)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_tier between 1 and 18 then (array[1, 2, 3, 4, 5, 6, 7, 7.5, 8, 8.5, 9, 9.5, 10, 10.5, 11, 11.5, 12, 13])[round(p_tier)::int] else coalesce(p_tier, 0) end
$function$;

CREATE OR REPLACE FUNCTION pg_temp.ref_log_ev(t integer, who text, k text, p jsonb, txt text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select jsonb_build_object('t', t, 'w', who, 'x', txt, 'k', k)
         || case when p is null or p = '[]'::jsonb then '{}'::jsonb else jsonb_build_object('p', p) end
$function$;

CREATE OR REPLACE FUNCTION pg_temp.ref_battle_skills(b battles)
 RETURNS SETOF skills
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
declare v_own text[] := public.sigils_owned(b.character_id); v_rules text[] := public.hero_rules(b.character_id);   /* v0361: once, not for every skill */
begin
  return query
select u.* /* v0349 */ from (select x.character_id, x.skill_id, x.sigils, x.equipped from public.character_skills x where x.character_id = b.character_id
          union all select b.character_id, k.id, '{}', true from public.skills k where k.scope = 'kit' and k.class = b.hero ->> 'class') cs   /* v0351 */
    join public.skills s on s.id = cs.skill_id
    join public.characters c on c.id = cs.character_id   /* v0361 */
    cross join lateral public.skill_sigiled(public.skill_written(b.character_id, s, coalesce((b.hero ->> 'level')::int, c.level)) /* v0359 */, cs.sigils, v_own, coalesce((b.hero ->> 'level')::int, c.level)) k
    cross join lateral public.skill_ruled(k, v_rules) x
    cross join lateral public.skill_tune(x, b.hero -> 'web' -> 'w') u
   where cs.character_id = b.character_id and cs.equipped and public.skill_open(c, s)
     and s.min_level <= coalesce((b.hero ->> 'level')::int, 1)
   order by s.scope = 'universal', s.min_level, s.sort;
end
$function$;
