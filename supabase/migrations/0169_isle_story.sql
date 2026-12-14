-- v0.22.15: a longer beginner story on Hearthmoor Isle, and errands that let a new hero try a bit of everything.
-- Re-runnable.
--
-- * Three new story quests in the main chain: "Faces of Hearthmoor" (talk to the townsfolk), "The thorn-wax seal"
--   (the Briarsworn letter from the wreck, read by the shades of the Whisperwood) and "The Gnawed Deep" (the
--   first floor of the isle's dungeon). The chain now runs wreck, clothes, people, market, shop, mill, teller, seal,
--   gather, craft, calling, deep, envoys, moot, banner.
-- * Twelve beginner errands from townsfolk on and around Hearthmoor, each one a first try of something: fishing,
--   cooking, dismantling, wild resource sites, Auto-Battle, attributes, the skill tree, bounties, fighting beside
--   another hero, the auction house and the second floor of the Gnawed Deep. Their ids start with story_, so they
--   end with the isle like the rest of the story.
-- * New 'do' goals: talk (to townsfolk, counted by story_talk), stats, perk, auto, cook, dismantle, auction, bounty,
--   party, and gathering by kind (gather_water, gather_herbs, gather_forest, gather_mine) and on wild sites
--   (gather_wild).
-- * On Hearthmoor Isle, Auto-Battle against a monster unlocks after 5 wins instead of 20 (not in dungeons).
-- * Two new keepsakes: the Thorn-Wax Seal and the Brood Token.

-- ---------------------------------------------------------------------------------------------------------
-- Keepsakes.
insert into public.story_relics (id, name, flavor, kind, amount, icon, sort) values
 ('relic_waxseal', 'Thorn-Wax Seal',
  'The green seal from the Briarsworn letter, cut away by Sister Wren and given back to you. Knowing your enemy''s mark is half of facing it.',
  'stat', 1, '🔏', 9),
 ('relic_broodtoken', 'Brood Token',
  'A disc of black heartwood carved with a thorn, taken from the guardian of the Mouth. Someone below the quarry is making these.',
  'perk', 1, '🪵', 10)
on conflict (id) do update set name = excluded.name, flavor = excluded.flavor, kind = excluded.kind, amount = excluded.amount,
  icon = excluded.icon, sort = excluded.sort;

-- ---------------------------------------------------------------------------------------------------------
-- Quests. The story chain keeps its order by sort (-140 ... -126); errands sort after it.
insert into public.quests (id, npc, title, intro, min_level, max_level, requires, kind, target, need, target_level,
                           reward_gold, reward_xp, reward_item, reward_consumable, reward_qty, repeatable, sort, reward_class, reward_relic) values
 ('story_people', 'captain', 'Faces of Hearthmoor',
  'Brannoc walks you through the gate himself. "A town is its people. Learn their names before you learn its roads." Open the People tab of any place in town, talk to three of the folk who live here and hear them out.',
  1, null, 'story_clothes', 'do', 'talk', 3, 1, 15, 60, null, null, 0, false, -138, null, null),
 ('story_seal', 'wren', 'The thorn-wax seal',
  'Nell Gannet the beachcomber brought an oilskin packet up from the wreck: a letter sealed in green wax and pressed with a thorn. Sister Wren turns it over and over. "Briarsworn. Their cipher, too. I cannot read it, but the dead of the Whisperwood remember every tongue." Win 4 fights in the Whisperwood and listen to what the shades whisper as they fall.',
  3, null, 'story_teller', 'zone', 'whisperwood', 4, 1, 40, 160, null, null, 0, false, -133, null, 'relic_waxseal'),
 ('story_deep', 'captain', 'The Gnawed Deep',
  'The shades gave Wren the words of the letter: "The Gull must not reach Hearthmoor. Meet below the quarry when the envoys come." Brannoc''s jaw sets. Under the Old Quarry Road lies the Gnawed Deep, a dungeon of three floors, and something has been nesting in its Mouth. "Go down, beat whatever guards the first floor and bring me proof." Every floor has a guardian; beat it and the stair to the next one opens. Chests wait on every floor.',
  4, null, 'story_calling', 'kill', 'dg_gnawed_deep_1_g', 1, 1, 60, 300, null, null, 0, false, -129, null, 'relic_broodtoken'),

 ('story_flotsam', 'nell', 'What the sea gave back',
  'A lean woman with a sack and a hooked pole picks through the wreckage. "Nell Gannet. I find what the sea leaves. You, mostly, this time." The crabs are cutting open the cargo bales before she can reach them. "Clear three of those shingle crabs off the bales and you can keep the bandages I find."',
  1, null, null, 'kill', 'shingle_crab', 3, 1, 10, 40, null, 'bandage', 3, false, -120, null, null),
 ('story_fish', 'corwin', 'A line in the Sound',
  'An old man sits on an upturned boat with a line in the water, though the tide is out. "Corwin Salt. Fished the Sound since before the Thorn. Fish don''t care who rules." Fishing is gathering at the water. Cast here on the Shore three times, with a rod if you have one and without if you must. The rod he gives you after is yours to keep.',
  1, null, null, 'do', 'gather_water', 3, 1, 15, 50, 'tool_fishrod_1', null, 0, false, -119, null, null),
 ('story_auto', 'pell', 'Let the blade swing',
  'Pell Rooke taps his ledger with his one hand. "Half the Watch fights the same rat a hundred times. The clever half lets the arm do it while they sleep." On Hearthmoor Isle, 5 wins against one kind of monster unlock Auto-Battle against it (20 everywhere else). Start Auto-Battle once: press ⟳ beside a monster you have beaten five times.',
  1, null, 'story_wreck', 'do', 'auto', 1, 1, 20, 60, null, null, 0, false, -118, null, null),
 ('story_points', 'tobin', 'Old bones, young legs',
  'Tobin looks you up and down from his bucket. "You have the look of somebody who just got stronger and doesn''t know where to put it." Every level gives you attribute points. Open the Hero tab, then Stats, and spend at least one: Strength hits harder, Vitality keeps you standing.',
  2, null, null, 'do', 'stats', 1, 1, 10, 40, null, null, 0, false, -117, null, null),
 ('story_salvage', 'dunmar', 'Nothing goes to waste',
  'Dunmar the smith turns a bent blade in the light. "One man''s rubbish is another man''s ore." Gear you will never wear can be broken down into materials for crafting. Dismantle one item, from your bag on the Hero tab.',
  2, null, null, 'do', 'dismantle', 1, 1, 15, 50, null, null, 0, false, -116, null, null),
 ('story_skill', 'hedda', 'Learn a form',
  'Marshal Hedda Strand does not look up from the practice post. "Every hero who walks into my yard wants a sword. Nobody wants the footwork." Your passive tree, the Thornweb, grows with every level. Open the Skills tab, then Skill tree, and learn one node.',
  2, null, null, 'do', 'perk', 1, 1, 20, 60, null, null, 0, false, -115, null, null),
 ('story_cook', 'ambrose', 'Supper for the Watch',
  'Cook Ambrose Tallow wipes his hands on an apron that was white once. "Forty mouths at the Watch and one cook. You caught fish? Good. Now make something of them." Cook any dish in the Kitchen: put two or more ingredients in a pot and pick a method. Buy what you lack from Hilde at the Grocer. A meal eaten before a fight lasts longer than any potion.',
  2, null, 'story_fish', 'do', 'cook', 1, 1, 20, 60, null, null, 0, false, -114, null, null),
 ('story_wild', 'hollin', 'Untouched ground',
  'Ada Hollin leans on her hoe at the edge of a field gone half to briar. "The good herbs grow where nobody dares to pick them." The glades, woods and diggings of the farms are wild resource sites: untouched ground pays more, but things live there. Gather three times at a wild site (☠ on the map) and be ready to fight. Her old sickle is yours when you are done.',
  3, null, null, 'do', 'gather_wild', 3, 1, 30, 100, 'tool_sickle_1', null, 0, false, -113, null, null),
 ('story_bounty', 'pell', 'Ink and nails',
  'Pell Rooke nods at the board by the gate. "Fresh bounties every twenty hours. Coin for anyone who can read and swing." Take a bounty from the board, finish it and hand it in. The board always comes back, so this is work you can return to for the rest of your days.',
  3, null, 'story_auto', 'do', 'bounty', 1, 1, 25, 80, null, null, 0, false, -112, null, null),
 ('story_company', 'marda', 'Nobody drinks alone',
  'Marda Fenn slides a mug across the bar before you ask. "Heroes who fight alone die alone. Heroes who fight together come back and drink." Fight beside another hero once: start a party fight, run Group Auto-Battle with your party, or answer someone''s Call for help with Join fight.',
  3, null, null, 'do', 'party', 1, 1, 25, 80, null, null, 0, false, -111, null, null),
 ('story_deep2', 'ebb', 'Deeper than the Mouth',
  'Ebb Cotter, the last quarryman on the Old Quarry Road, guards the shaft with a lantern and a pick he no longer swings. "Beat the thing at the Mouth, did you? The galleries below are worse, all spores and soft walls." Go down to the second floor of the Gnawed Deep and beat its guardian.',
  5, null, 'story_deep', 'kill', 'dg_gnawed_deep_2_g', 1, 1, 60, 200, null, 'healing_draught', 3, false, -110, null, null),
 ('story_auction', 'orsolya', 'Coin from strangers',
  'Orsolya keeps the auction house as if it were a temple and gold its god. "The Junk Dealer pays you what he likes. Strangers pay what a thing is worth to them." From level 5 you may sell to other heroes. List any item or material on the auction house and name your price.',
  5, null, null, 'do', 'auction', 1, 1, 30, 80, null, null, 0, false, -109, null, null)
on conflict (id) do update set npc = excluded.npc, title = excluded.title, intro = excluded.intro, min_level = excluded.min_level,
  requires = excluded.requires, kind = excluded.kind, target = excluded.target, need = excluded.need,
  reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, reward_item = excluded.reward_item,
  reward_consumable = excluded.reward_consumable, reward_qty = excluded.reward_qty, sort = excluded.sort,
  reward_relic = excluded.reward_relic;

-- The new story quests go into the chain; the old ones keep their text.
update public.quests q set requires = v.req, sort = v.sort
  from (values ('story_wreck', null, -140), ('story_clothes', 'story_wreck', -139), ('story_market', 'story_people', -137),
               ('story_shop', 'story_market', -136), ('story_mill', 'story_shop', -135), ('story_teller', 'story_mill', -134),
               ('story_gather', 'story_seal', -132), ('story_craft', 'story_gather', -131), ('story_calling', 'story_craft', -130),
               ('story_envoys', 'story_deep', -128), ('story_moot', 'story_envoys', -127), ('story_banner', 'story_moot', -126))
       as v(id, req, sort)
 where q.id = v.id;

-- ---------------------------------------------------------------------------------------------------------
-- Where the new quest givers stand. People in town stand at a building (any kind); people outside stand in a
-- place. Quest givers with a quest spot of their own (the Watch house, the chapel, the board...) are not listed and
-- work as before.
create table if not exists public.quest_posts (
  npc text primary key,
  spot text references public.city_spots(id) on delete cascade,
  zone text references public.zones(id) on delete cascade,
  check ((spot is null) <> (zone is null))
);
alter table public.quest_posts enable row level security;
drop policy if exists quest_posts_read on public.quest_posts;
create policy quest_posts_read on public.quest_posts for select using (true);
grant select on public.quest_posts to anon, authenticated;
insert into public.quest_posts (npc, spot, zone) values
  ('nell', null, 'gull_wreck'), ('corwin', null, 'g_water_hearthmoor_vale'), ('hollin', null, 'hollin_farm_place'),
  ('ebb', null, 'quarry_road_place'), ('tobin', 'hm_gate', null), ('pell', 'hm_board', null), ('dunmar', 'hm_smithy', null),
  ('hedda', 'hm_warden', null), ('ambrose', 'hearthmoor_kitchen', null), ('marda', 'hm_tavern', null), ('orsolya', 'hm_market', null)
on conflict (npc) do update set spot = excluded.spot, zone = excluded.zone;

-- Stand where the quest giver stands, then take or hand in the quest.
create or replace function public.quest_giver_require(q public.quests) returns public.characters
language plpgsql security definer set search_path = public as $$
declare c public.characters; p public.quest_posts; s public.city_spots; want text;
begin
  select * into p from public.quest_posts where npc = q.npc;
  if p.npc is null then
    return public.city_require(case when q.reward_class is not null then 'trainer' else 'quests' end, q.npc);
  end if;
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if p.spot is not null then
    perform public.city_settle(c.id);
    select * into c from public.characters where id = c.id;
    select * into s from public.city_spots where id = p.spot;
    if c.action = 'walk' then raise exception 'You are still walking' using detail = public.err_ev('e_are_still_walking', '[]'::jsonb); end if;
    if c.location is distinct from s.city or c.city_spot is distinct from s.id then
      want := 'the ' || s.name;
      raise exception 'Walk to % first', want using detail = public.err_ev('e_walk_first', jsonb_build_array(want));
    end if;
  elsif c.location is distinct from p.zone or c.action in ('travel', 'walk') then
    want := (select name from public.zones where id = p.zone);
    raise exception 'Walk to % first', want using detail = public.err_ev('e_walk_first', jsonb_build_array(want));
  end if;
  return c;
end $$;
revoke execute on function public.quest_giver_require(public.quests) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------
-- 'do' quests: one deed can count for several goals (a catch counts as gathering and as fishing).
create or replace function public.quest_do(cid uuid, act text, n int default 1) returns void
language plpgsql security definer set search_path = public as $$
declare acts text[] := array[act]; z public.zones;
begin
  if act = 'gather' then
    select zz.* into z from public.zones zz join public.characters c on c.location = zz.id where c.id = cid;
    if z.gather is not null then acts := acts || ('gather_' || z.gather); end if;
    if z.id is not null and z.site is not null and public.site_state(z.id) = 'wild' then acts := acts || 'gather_wild'::text; end if;
  end if;
  update public.character_quests cq
     set progress = least(q.need, cq.progress + n), status = case when cq.progress + n >= q.need then 'ready' else 'active' end
    from public.quests q
   where q.id = cq.quest_id and cq.character_id = cid and cq.status = 'active' and q.kind = 'do' and q.target = any(acts);
end $$;

create table if not exists public.story_talks (
  character_id uuid not null references public.characters(id) on delete cascade,
  npc text not null,
  at timestamptz not null default now(),
  primary key (character_id, npc)
);
alter table public.story_talks enable row level security;
revoke all on public.story_talks from public, anon, authenticated;
-- Talking to one of the townsfolk (the conversations live in the client). Counts toward 'talk' goals only, and
-- each person counts once: who was heard is kept while a 'talk' quest is open.
create or replace function public.story_talk(p_npc text) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := (select id from public.my_character());
begin
  if cid is null or p_npc is null or p_npc !~ '^[a-z_]{2,24}$' then return; end if;
  if not exists (select 1 from public.character_quests cq join public.quests q on q.id = cq.quest_id
                  where cq.character_id = cid and cq.status = 'active' and q.kind = 'do' and q.target = 'talk') then
    return;
  end if;
  insert into public.story_talks (character_id, npc) values (cid, p_npc) on conflict do nothing;
  if found then perform public.quest_do(cid, 'talk'); end if;
end $$;
revoke execute on function public.story_talk(text) from public, anon;
grant execute on function public.story_talk(text) to authenticated;

-- Wrap player RPCs once more: <fn> becomes <fn>_v0215 and a new <fn> calls it, then counts the deed(s).
do $$
declare r record; full_args text; acts text;
begin
  for r in select * from (values
      ('allocate_stat', 'p_stat text, p_amount integer', 'void', 'p_stat, p_amount', array['stats']),
      ('learn_perk', 'p_perk text', 'void', 'p_perk', array['perk']),
      ('start_auto', 'p_monster text', 'timestamp with time zone', 'p_monster', array['auto']),
      ('party_auto_start', 'p_monster text, p_opts jsonb', 'json', 'p_monster, p_opts', array['auto', 'party']),
      ('party_start_fight', 'p_monster text', 'json', 'p_monster', array['party']),
      ('join_fight', 'p_fight bigint', 'json', 'p_fight', array['party']),
      ('cook', 'p_items jsonb, p_method text, p_times integer', 'json', 'p_items, p_method, p_times', array['cook']),
      ('dismantle_item', 'p_inv bigint', 'jsonb', 'p_inv', array['dismantle']),
      ('dismantle_items', 'p_ids bigint[]', 'jsonb', 'p_ids', array['dismantle']),
      ('auction_list', 'p_inventory_id bigint, p_price integer, p_scope text', 'bigint', 'p_inventory_id, p_price, p_scope', array['auction']),
      ('auction_list_resource', 'p_res text, p_qty integer, p_unit_price integer, p_scope text', 'bigint', 'p_res, p_qty, p_unit_price, p_scope', array['auction'])
    ) v(fn, args, ret, pass, acts)
  loop
    if not exists (select 1 from pg_proc where proname = r.fn || '_v0215' and pronamespace = 'public'::regnamespace) then
      execute format('alter function public.%I(%s) rename to %I', r.fn, r.args, r.fn || '_v0215');
    end if;
    select pg_get_function_arguments(p.oid) into full_args from pg_proc p
     where p.proname = r.fn || '_v0215' and p.pronamespace = 'public'::regnamespace;
    select string_agg(format('perform public.quest_do(cid, %L);', a), ' ') into acts from unnest(r.acts) a;
    execute format($f$
      create or replace function public.%1$I(%2$s) returns %3$s
      language plpgsql security definer set search_path = public as $b$
      declare cid uuid := (select id from public.my_character()); %4$s
      begin
        %5$s public.%6$I(%7$s);
        %8$s
        %9$s
      end $b$;$f$,
      r.fn, full_args, r.ret,
      case when r.ret = 'void' then '' else 'res ' || r.ret || ';' end,
      case when r.ret = 'void' then 'perform' else 'res :=' end,
      r.fn || '_v0215', r.pass, acts,
      case when r.ret = 'void' then '' else 'return res;' end);
    execute format('revoke execute on function public.%I(%s) from public, anon', r.fn, r.args);
    execute format('grant execute on function public.%I(%s) to authenticated', r.fn, r.args);
    execute format('revoke execute on function public.%I(%s) from public, anon, authenticated', r.fn || '_v0215', r.args);
  end loop;
end $$;

-- A bounty from the board, handed in.
create or replace function public.claim_quest(p_id text) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := (select id from public.my_character()); rel text := (select reward_relic from public.quests where id = p_id);
begin
  perform public.claim_quest_v0206(p_id);
  if rel is not null then perform public.relic_grant(cid, rel); end if;   /* v0211 keepsakes */
  if (select npc from public.quests where id = p_id) = 'board' then perform public.quest_do(cid, 'bounty'); end if;   /* v0215 */
  perform public.quest_state_check(cid);
end $$;

-- ---------------------------------------------------------------------------------------------------------
-- Auto-Battle on the isle: 5 wins against a monster instead of 20 (dungeon floors excepted).
create or replace function public.auto_unlock_kills(p_monster text) returns integer
language sql stable security definer set search_path = public as $$
  select case when exists (select 1 from public.monsters m join public.zones z on z.id = m.zone_id
                            where m.id = p_monster and public.on_isle(z.region) and z.dungeon is null)
              then 5 else public.auto_unlock_kills() end
$$;
grant execute on function public.auto_unlock_kills(text) to anon, authenticated;

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $a$rec.kills = public.auto_unlock_kills() then$a$, $b$rec.kills = public.auto_unlock_kills(b.monster_id) then$b$);
select pg_temp.patch('public.start_auto_v0215(text)'::regprocedure,
  $a$public.auto_unlock_kills()$a$, $b$public.auto_unlock_kills(m.id)$b$);
select pg_temp.patch('public.party_auto_start_v0215(text,jsonb)'::regprocedure,
  $a$public.auto_unlock_kills()$a$, $b$public.auto_unlock_kills(m.id)$b$);

select pg_temp.patch('public.accept_quest_v0206(text)'::regprocedure,
  $a$c := public.city_require(case when q.reward_class is not null then 'trainer' else 'quests' end, q.npc);$a$,
  $b$c := public.quest_giver_require(q);   /* v0215 */$b$);
select pg_temp.patch('public.claim_quest_v0206(text)'::regprocedure,
  $a$c := public.city_require(case when q.reward_class is not null then 'trainer' else 'quests' end, q.npc);$a$,
  $b$c := public.quest_giver_require(q);   /* v0215 */$b$);

revoke execute on function public.quest_do(uuid, text, integer) from public, anon, authenticated;

-- The city answer lists the story quests already handed in (claimed quests leave the quest list), so the client can
-- show the beginner's path and open the townsfolk's story topics.
select pg_temp.patch('public.get_city_state_core()'::regprocedure,
  $a$    'quest_max_active', public.quest_max_active(),$a$,
  $b$    'story_done', coalesce((select json_agg(cq.quest_id order by cq.quest_id) from public.character_quests cq
                              where cq.character_id = c.id and cq.times_done > 0 and cq.quest_id like 'story\_%'), '[]'::json),   /* v0215 */
    'quest_max_active', public.quest_max_active(),$b$);
