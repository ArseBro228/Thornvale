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

-- ---- Ukrainian (written by scripts/l10n0169/gen.mjs) ----
-- Goes to any language that looks Ukrainian (code uk/ua or the name). Rows an admin already wrote are kept.
-- Interface, townsfolk and patch notes (231)
with t(k, uk) as (values
  ('A dish you have never made before is a discovery. Those are the best days.', 'Страва, якої ти ще ніколи не готував, — це відкриття. Такі дні найкращі.'),
  ('A full belly fights longer. A good dish gives you something for a good while: more strength, more health, a steadier hand. Potions are for emergencies. Supper is for every day.', 'Ситий живіт б''ється довше. Добра страва дає щось надовго: більше сили, більше здоров''я, твердішу руку. Зілля — на крайній випадок. Вечеря — на кожен день.'),
  ('A huge, soft-spoken man in an apron, flour to the elbows, with a ladle tucked behind his ear like a clerk keeps a quill.', 'Величезний тихоголосий чоловік у фартуху, у борошні до ліктів, з ополоником за вухом, як у писаря перо.'),
  ('A lean woman in a tarred coat, a sack over one shoulder and a hooked pole in her fist. She walks the tideline as if she owned it.', 'Худорлява жінка в просмоленому плащі, з мішком на плечі й багром у кулаці. Вона ходить лінією прибою так, ніби та належить їй.'),
  ('A letter, wrapped tight in oilcloth and sealed in green wax with a thorn pressed into it. It was tied to a sailor''s wrist. Not his letter, I think. He didn''t look the reading sort.', 'Лист, туго загорнутий у промаслене полотно й запечатаний зеленим воском з відтиском тернини. Був прив''язаний до зап''ястя моряка. Гадаю, не його лист. Він не скидався на того, хто читає.'),
  ('A quest to hand in', 'Завдання, яке можна здати'),
  ('A refugee ship. Out of the mouth of the Lisle, they say, packed to the rails with folk running from the fighting over the water. She should have made the harbour by dawn.', 'Корабель з утікачами. Кажуть, вийшов із гирла Лісла, набитий по самі борти людьми, що тікали від боїв за протокою. До світанку мав бути в гавані.'),
  ('A rod helps. Patience helps more. Your hand gets better every time you cast, catch or no catch.', 'Вудка допомагає. Терпіння — ще більше. Рука вправнішає з кожним закидом, з уловом чи без.'),
  ('A square, sunburnt woman with a hoe over her shoulder and a cudgel through her belt. Her boots are scratched to ribbons.', 'Кремезна засмагла жінка з сапою на плечі й кийком за поясом. Її чоботи подряпані на клапті.'),
  ('A tall woman with forearms like a blacksmith''s and a voice that reaches the back of the room without her raising it.', 'Висока жінка з руками, як у коваля, і голосом, що долинає до дальнього кута зали, хоч вона й не підвищує його.'),
  ('A weathered old man on an upturned boat, his line in the water and a pipe he never lights clamped in his teeth.', 'Обвітрений дідуган на перекинутому човні: волосінь у воді, а в зубах люлька, яку він ніколи не запалює.'),
  ('A wiry man with a captain’s squint and the book of sailings under one arm. He smells of tar and pipe smoke.', 'Жилавий чоловік із капітанським прищуром і книгою відплиттів під пахвою. Від нього пахне смолою й люльковим димом.'),
  ('Abandon {0}? Your progress is lost, but you can take it again.', 'Покинути «{0}»? Поступ пропаде, але завдання можна взяти знову.'),
  ('About {0}…', 'Щодо «{0}»…'),
  ('Ada Hollin', 'Ада Голлін'),
  ('Ada Hollin keeps the Hollin Fields, in Hollin Farm.', 'Ада Голлін доглядає Голлінські поля на Голлінському Хуторі.'),
  ('After two wins at the wreck, walk up to Hearthmoor on the map and find the Watch house in the Central Square. Hand in "The wreck of the Gull" and take his next quest: every story quest teaches one thing and pays gold and experience. Open the People tab of any place to see who has work for you (❗) or a quest to take back (?).', 'Після двох перемог біля уламків іди мапою до Гартмура й знайди Вартівню на Центральній площі. Здай «Уламки «Чайки»» і візьми наступне завдання капітана: кожне сюжетне завдання вчить чогось одного й платить золотом і досвідом. Відкрий вкладку «Люди» будь-якого місця, щоб побачити, хто має для тебе роботу (❗) або чекає на здане завдання (?).'),
  ('All the new people, quests and windows are in Ukrainian too.', 'Усі нові люди, завдання й вікна є й українською.'),
  ('An old man with stone dust ground into every line of his face, sitting by a shaft mouth with a lantern and a pick he no longer swings.', 'Старий з кам''яним пилом у кожній зморшці обличчя. Сидить біля входу в шахту з ліхтарем і кайлом, яким уже не махає.'),
  ('And mind your bandages. There is no Watch underground.', 'І пильнуй бинти. Під землею Варти немає.'),
  ('Another time, then.', 'Тоді іншим разом.'),
  ('Any shop in the Shops district.', 'Будь-яка крамниця в кварталі крамниць.'),
  ('Auction master', 'Розпорядниця аукціону'),
  ('Beachcomber', 'Збирачка з берега'),
  ('Because nobody else does. The beds by the town walls are picked to the stalk. Out here the herbs grow wild and thick, and you find more than you would by the walls.', 'Бо більше ніхто цього не робить. Грядки біля міських мурів обібрані до стебла. А тут трави ростуть дико й густо, і знаходиш більше, ніж під мурами.'),
  ('Before the Waking I fished the Lisle, up the valley. Trout as fat as your arm. When the river ran backwards it carried every fish in it out to sea, dead and belly up, for three days.', 'До Пробудження я рибалив на Ліслі, вгору долиною. Форель завтовшки з твою руку. Коли ріка потекла назад, вона три дні виносила в море всю свою рибу, мертву, черевом догори.'),
  ('Beginner errand', 'Доручення для новачків'),
  ('Beginner quest', 'Завдання для новачків'),
  ('Beginner quests look the part: a 🌱 ribbon says whether it is a story quest or an errand, its chapter and what it teaches. The quest log has the beginner''s path, five chapters with everything you have tried so far.', 'Завдання для новачків тепер видно одразу: стрічка 🌱 каже, сюжетне це завдання чи доручення, який у нього розділ і чого воно вчить. У журналі завдань є шлях новачка — п''ять розділів з усім, що ти вже спробував.'),
  ('Beginner story', 'Сюжет для новачків'),
  ('Bounties', 'Нагороди'),
  ('Chapter {0} · {1}', 'Розділ {0} · {1}'),
  ('Choose for yourself, not for the colour of the sails.', 'Обирай для себе, а не за кольором вітрил.'),
  ('Cook Ambrose Tallow runs the Kitchen in Hearthmoor.', 'Кухар Амброз Лій порядкує на Кухні в Гартмурі.'),
  ('Cook a dish in a kitchen', 'Приготуй страву на кухні'),
  ('Cook of the Watch', 'Кухар Варти'),
  ('Corwin Salt', 'Корвін Солт'),
  ('Corwin Salt sits on the Hearthmoor Isle Shore.', 'Корвін Солт сидить на Березі острова Гартмур.'),
  ('Cut wood {0} times', 'Нарубай деревини: {0} раз'),
  ('Did you know the Gull?', 'Ти знав «Чайку»?'),
  ('Dismantle an item', 'Розбери предмет'),
  ('Do ships ever come back?', 'Кораблі коли-небудь повертаються?'),
  ('Duels, mail, upgrades', 'Дуелі, пошта, покращення'),
  ('Dungeon floors', 'Яруси підземелля'),
  ('Dungeons', 'Підземелля'),
  ('Dunmar', 'Дунмар'),
  ('Dunmar works at the Enhancement Center.', 'Дунмар працює в Центрі покращень.'),
  ('Eat it. Ambrose at the Kitchen will show you how to cook it right. A good supper before a fight is worth two potions after it.', 'Їсти. Амброз на Кухні покаже, як її правильно приготувати. Добра вечеря перед боєм варта двох зілль після нього.'),
  ('Ebb Cotter', 'Ебб Коттер'),
  ('Ebb Cotter sits at the Quarry Cut, by the mouth of the Deep.', 'Ебб Коттер сидить біля Кар''єрного Зрізу, коло входу в Глибину.'),
  ('Every place has a People tab next to Here now, Ground and Journal. It lists everyone who stands there, marks who has work for you and who has something new to say, and Talk walks you over to them in town.', 'Кожне місце має вкладку «Люди» поруч із «Тут зараз», «Земля» і «Журнал». Вона показує всіх, хто там стоїть, позначає, хто має для тебе роботу і хто може розповісти щось нове, а «Поговорити» в місті веде тебе до них.'),
  ('Every win and every quest gives experience.', 'Кожна перемога й кожне завдання дають досвід.'),
  ('Farmer of Hollin Farm', 'Фермерка з Голлінського Хутора'),
  ('Fight at the Wreck of the Gull, then hand it in at the Watch house in Hearthmoor.', 'Бийся біля Уламків «Чайки», а тоді здай завдання у Вартівні в Гартмурі.'),
  ('Fight beside another hero', 'Бийся пліч-о-пліч з іншим героєм'),
  ('Find out who they meet below the quarry. Then we''ll talk about the Moot.', 'Дізнайся, з ким вони зустрічаються під кар''єром. Тоді поговоримо про Віче.'),
  ('Fish {0} times', 'Порибаль: {0} раз'),
  ('Fishes from the Hearthmoor Isle Shore.', 'Рибалить на Березі острова Гартмур.'),
  ('Forty in the Watch, the chapel, and anyone at the back door with an empty bowl. The Captain eats last. He always has.', 'Для сорока у Варті, для каплиці й для кожного, хто стоїть біля чорного ходу з порожньою мискою. Капітан їсть останнім. Завжди так було.'),
  ('Gather herbs {0} times', 'Збери трави: {0} раз'),
  ('Gather {0} times at a wild resource site', 'Збирай на дикому ресурсному місці: {0} раз'),
  ('Gnawed, see. Not dug. Something down there eats rock. Three floors we know of. Maybe more.', 'Згризена, розумієш. Не викопана. Щось там унизу їсть камінь. Три яруси ми знаємо. Може, й більше.'),
  ('Go to {0} first', 'Спершу піди до: {0}'),
  ('Go to {0} to {1}.', 'Піди сюди: {0}, щоб {1}.'),
  ('Good. Come back to me when it is done.', 'Добре. Повертайся до мене, коли впораєшся.'),
  ('Hand in a bounty from the board', 'Здай нагороду з дошки'),
  ('Has work for you', 'Має для тебе роботу'),
  ('Have you always fished here?', 'Ти завжди тут рибалив?'),
  ('Have you heard of the Gnawed Deep?', 'Ти чула про Згризену Глибину?'),
  ('Heard of it? I sold Ebb Cotter''s wife a poultice for her chest every spring for twenty years. Stone dust, she said. It wasn''t stone dust. It was spores.', 'Чи чула? Двадцять років щовесни я продавала дружині Ебба Коттера припарку для грудей. Кам''яний пил, казала вона. То був не пил. То були спори.'),
  ('Hearthmoor Isle, the long way round', 'Острів Гартмур, довгою дорогою'),
  ('Here, mostly. Ask around, invite someone into your party, or answer a call for help when you see one. The companions on my books will fight beside you too, for a fee.', 'Здебільшого тут. Розпитай людей, поклич когось до свого загону або відгукнися на заклик про допомогу, коли побачиш. Супутники з мого списку теж битимуться поруч, за плату.'),
  ('Hero tab: put on anything from your bag.', 'Вкладка «Герой»: вдягни будь-що зі своєї сумки.'),
  ('Herring in the spring, cod when it is cold, eels all year. Since the Thorn, other things too. Fish with thorns for fins. Cook them well and they taste of nothing much.', 'Навесні оселедець, у холоди тріска, вугрі цілий рік. Відколи прийшов Терен — і дещо інше. Риба з колючками замість плавців. Добре приготуєш — і на смак майже ніяка.'),
  ('Hilde at the Grocer sells the plain things. Fish from the Shore, meat from what you hunt, herbs from the beds. The farther you go, the stranger the larder.', 'Гільда в бакалії продає звичайні речі. Рибу — з Берега, м''ясо — з того, на кого полюєш, трави — з грядок. Що далі заходиш, то дивніша комора.'),
  ('How did the shades read the letter?', 'Як тіні прочитали лист?'),
  ('How did the tavern get its name?', 'Звідки в таверни така назва?'),
  ('How does cooking work?', 'Як готувати?'),
  ('How does one go down?', 'Як туди спускаються?'),
  ('Hunting', 'Полювання'),
  ('Hunting lands', 'Мисливські землі'),
  ('I followed them. Been here since.', 'Я пішов за нею. Відтоді й сиджу тут.'),
  ('I knew her master. Tam Rowe, careful as a nun. He''d never have run into a thorn storm. That storm ran into him.', 'Я знав її шкіпера. Там Роу, обережний, як черниця. Він ніколи б не поліз у тернову бурю. То буря полізла на нього.'),
  ('I stay. Somebody should be here when they do.', 'Я лишаюся. Хтось має бути тут, коли вони піднімуться.'),
  ('I took it up to Sister Wren. Some things you don''t open on a beach.', 'Я віднесла його сестрі Рен. Деякі речі на березі не відкривають.'),
  ('I''ve seen lanterns on the quarry road at night, going in. Never coming out. Tell your Captain that.', 'Я бачив уночі ліхтарі на кар''єрній дорозі: вони заходили всередину. І ніколи не виходили. Перекажи це своєму капітанові.'),
  ('Into the Deep', 'У Глибину'),
  ('Is it now? Let me see.', 'Справді? Ану покажи.'),
  ('Is there work for me? ({0})', 'Є для мене робота? ({0})'),
  ('It is done: {0}.', 'Зроблено: {0}.'),
  ('It was the north shaft of the quarry. We dug for good grey stone and hit a seam of something soft. Next morning the tunnel was longer than we had left it.', 'Колись це була північна шахта кар''єру. Ми копали добрий сірий камінь і натрапили на жилу чогось м''якого. Наступного ранку тунель був довшим, ніж ми його лишили.'),
  ('It''s still down there. We water it with the slops. It has never grown an inch.', 'Він досі там. Ми поливаємо його помиями. Він не виріс ані на палець.'),
  ('Keep the seal. It is good to know the mark of the people who tried to drown you.', 'Залиш собі печатку. Добре знати знак тих, хто хотів тебе втопити.'),
  ('Keep your blade close. Something always comes to see who is digging.', 'Тримай клинок напоготові. Щось завжди приходить подивитися, хто тут копає.'),
  ('Keeps the Thorn & Tankard.', 'Тримає «Терен і Кухоль».'),
  ('Keeps the auction house.', 'Веде аукціонний дім.'),
  ('Keeps the bounty board.', 'Веде дошку нагород.'),
  ('Keeps the gate of Hearthmoor.', 'Стереже браму Гартмура.'),
  ('Keeps the last three fields of Hollin Farm.', 'Тримає останні три поля Голлінського Хутора.'),
  ('Landlady', 'Господиня таверни'),
  ('Landlady of the Thorn & Tankard', 'Господиня «Терену й Кухля»'),
  ('Lark Fennimore. Plays badly on purpose, so people buy drinks to drown it out. It works. I pay her in soup.', 'Ларк Феннімор. Грає погано навмисно, щоб люди купували випивку й заглушували її. Працює. Я плачу їй юшкою.'),
  ('Learn a node on the skill tree', 'Вивчи вузол на дереві вмінь'),
  ('Letters in green wax', 'Листи в зеленому воску'),
  ('Levels', 'Рівні'),
  ('List something on the auction house', 'Вистав щось на аукціон'),
  ('Little grey things that live in the ditches and steal anything shiny. Harmless, mostly. It is the big ones you mind.', 'Маленькі сірі створіння, що живуть у канавах і крадуть усе блискуче. Здебільшого нешкідливі. Стерегтися треба великих.'),
  ('Marda Fenn keeps the Thorn & Tankard in the Central Square.', 'Марда Фенн тримає «Терен і Кухоль» на Центральній площі.'),
  ('Marshal Hedda Strand trains Wardens in the Class Masters district.', 'Маршалка Гедда Странд навчає Вартових у кварталі майстрів класів.'),
  ('Millbrook is a land of its own on the isle: walk there on the map.', 'Млиновий Струмок — окрема земля на острові: дійди туди мапою.'),
  ('Mind the edge. The Deep goes down further than it ought to, and it''s still digging.', 'Обережно з краєм. Глибина йде нижче, ніж мала б, і досі копає.'),
  ('Mine {0} times', 'Видобудь руду: {0} раз'),
  ('Mostly I find people. I bring them up to Sister Wren. She does the rest.', 'Здебільшого я знаходжу людей. Відношу їх до сестри Рен. Решту робить вона.'),
  ('My grandmother found a thornbush growing through the cellar floor the year after the Waking. She hung a tankard on it and called it a sign.', 'Через рік після Пробудження моя бабця знайшла терновий кущ, що проріс крізь підлогу льоху. Вона повісила на нього кухоль і назвала це вивіскою.'),
  ('My husband''s people farmed this ground for two hundred years. I''m not handing it to a bush.', 'Рід мого чоловіка обробляв цю землю двісті років. Я не віддам її якомусь кущеві.'),
  ('Nell Gannet', 'Нелл Ганнет'),
  ('Nell Gannet walks the tideline at the Wreck of the Gull.', 'Нелл Ганнет ходить лінією прибою біля Уламків «Чайки».'),
  ('Nobody here to talk to.', 'Тут немає з ким поговорити.'),
  ('Not asked yet', 'Ще не питав'),
  ('Not now', 'Не зараз'),
  ('Not now.', 'Не зараз.'),
  ('Not the beast. Beasts don''t carve. Somebody has been going down there to feed it, and giving it things to guard.', 'Не звір. Звірі не різьблять. Хтось ходить туди його годувати й дає йому що стерегти.'),
  ('Nothing happened to it. It''s still here, and so am I. The fields went to briar one by one, and I keep the last three with a hoe and a bad temper.', 'Нічого з ним не сталося. Він досі тут, і я теж. Поля одне за одним заростали тереном, а останні три я тримаю сапою й поганим норовом.'),
  ('Old Hob lives in the barn now. It was a scarecrow once, I swear it. Now it''s a scarecrow that hates me.', 'Тепер у клуні живе Старий Гоб. Колись він був опудалом, присягаюся. Тепер це опудало, яке мене ненавидить.'),
  ('Old angler', 'Старий рибалка'),
  ('On <strong>Hearthmoor Isle</strong> it unlocks after only {0} wins, so new heroes can try it early (not in the Gnawed Deep).', 'На <strong>острові Гартмур</strong> він відкривається вже після {0} перемог, тож новачки можуть спробувати його рано (не в Згризеній Глибині).'),
  ('On Hearthmoor Isle, Auto-Battle against a monster unlocks after 5 wins instead of 20 (not in the Gnawed Deep). Two new keepsakes: the Thorn-Wax Seal and the Brood Token.', 'На острові Гартмур автобій проти монстра відкривається після 5 перемог замість 20 (не в Згризеній Глибині). Дві нові пам''ятки: Печатка з тернового воску й Жетон Виводку.'),
  ('One floor at a time. Each has a thing that guards the stair. Beat it and the way down stays open to you for good. There are chests on every floor, if you can stomach what sits on them.', 'По одному ярусу. На кожному є щось, що стереже сходи. Здолаєш його — і шлях униз лишиться відкритим для тебе назавжди. Скрині є на кожному ярусі, якщо витримаєш те, що на них сидить.'),
  ('Open the People tab of any place in Hearthmoor and talk to whoever stands there.', 'Відкрий вкладку «Люди» будь-якого місця в Гартмурі й поговори з тим, хто там стоїть.'),
  ('Orders older than me. The isle takes in whoever the sea brings, and sends them on when they are ready. A harbour that lets people come and go is a harbour the crowns fight over.', 'Накази старші за мене. Острів приймає кожного, кого принесе море, і відправляє далі, коли той готовий. Гавань, через яку люди ходять туди й назад, — це гавань, за яку б''ються корони.'),
  ('Orsolya', 'Орсоля'),
  ('Orsolya keeps the auction house in Hearthmoor.', 'Орсоля веде аукціонний дім у Гартмурі.'),
  ('Osric Harrow at the Harbour of Hearthmoor.', 'Осрік Гарроу в Гавані Гартмура.'),
  ('Parties', 'Загони'),
  ('Pell Rooke keeps the Bounty board in the Central Square.', 'Пелл Рук веде дошку нагород на Центральній площі.'),
  ('Pell Rooke, at the Bounty board.', 'Пелл Рук, біля дошки нагород.'),
  ('People', 'Люди'),
  ('People you can talk to here', 'Люди, з якими тут можна поговорити'),
  ('Quest done: {0}. {1}', 'Завдання виконано: {0}. {1}'),
  ('Quest taken: {0}', 'Завдання взято: {0}'),
  ('Runs the Kitchen.', 'Порядкує на Кухні.'),
  ('Selling', 'Продаж'),
  ('Ships come in. Envoys, traders, the odd fool. None of them takes anyone back to the isle once they''ve gone. Osric at the harbour has his orders.', 'Кораблі заходять. Посланці, купці, якийсь дурень. Але жоден не везе назад на острів того, хто вже поплив. Осрік у гавані має свої накази.'),
  ('Ships leave on the tide. None come back for passengers. If you''re here to sail, be sure.', 'Кораблі відходять з припливом. Жоден не повертається по пасажирів. Якщо прийшов відпливати — будь певен.'),
  ('Sit anywhere that isn''t broken. The first mug is on the house for anyone the sea gave back.', 'Сідай, де не зламано. Перший кухоль — за рахунок закладу для кожного, кого повернуло море.'),
  ('Sit if you like. Talk if you must. Quietly. The fish are listening.', 'Сідай, якщо хочеш. Говори, якщо мусиш. Тихо. Риба слухає.'),
  ('Sits by the mouth of the Gnawed Deep.', 'Сидить біля входу до Згризеної Глибини.'),
  ('So it is one way. You sail when you are ready, and you don''t look back.', 'Тож дорога в один бік. Відпливаєш, коли готовий, і не озираєшся.'),
  ('Some nights I see a sail out past the point that doesn''t belong to anyone. Never comes in. Never goes away.', 'Деколи вночі я бачу за мисом вітрило, яке нікому не належить. Ніколи не заходить. Ніколи не зникає.'),
  ('Some went over the Sound to the big quarry at Stonereach while there was still work. Some went down the north shaft. The ones that went down did not come up.', 'Дехто поплив за протоку, до великого кар''єру в Стоунрічі, поки там ще була робота. Дехто спустився в північну шахту. Ті, хто спустився, не піднялися.'),
  ('Somebody wanted that ship on the rocks. When you find out who, tell me first.', 'Хтось хотів, щоб той корабель розбився об скелі. Коли дізнаєшся хто — скажи мені першому.'),
  ('Someone here has a quest for you', 'Хтось тут має для тебе завдання'),
  ('Someone here has work for you', 'Хтось тут має для тебе роботу'),
  ('Something grows down there that should not. Thorns grow where something was left unfinished, and that shaft was never finished.', 'Там унизу росте те, що не повинно рости. Терен росте там, де щось лишили незавершеним, а ту шахту так і не завершили.'),
  ('Spend an attribute point on the Hero tab', 'Витрать очко характеристик на вкладці «Герой»'),
  ('Start Auto-Battle once', 'Запусти автобій один раз'),
  ('Story quests (gold) carry the tale of the isle; errands (green) are a first try of one thing each. Do as many as you like before you sail: whatever you try here, you will know how to do over the water.', 'Сюжетні завдання (золоті) ведуть історію острова; доручення (зелені) — це перша спроба чогось одного. Виконай скільки хочеш, перш ніж відплисти: усе, що спробуєш тут, ти вмітимеш і за протокою.'),
  ('Talk to {0} people of Hearthmoor', 'Поговори з мешканцями Гартмура: {0}'),
  ('Talking to people is a conversation now. Each person has a portrait, what they said stays on screen, and your answers are buttons: their quests come first (❗ new, ? to hand in, … in progress), then what you can ask them. You can take and hand in quests right in the conversation.', 'Розмова з людьми тепер справжня розмова. У кожного є портрет, сказане лишається на екрані, а твої відповіді — це кнопки: спершу їхні завдання (❗ нові, ? здати, … тривають), потім те, про що можна спитати. Брати й здавати завдання можна просто в розмові.'),
  ('That someone on my isle knew the Gull was coming and didn''t want her here. Briarsworn don''t sink ships for sport.', 'Що хтось на моєму острові знав, що «Чайка» йде, і не хотів її тут бачити. Терноприсяжні не топлять кораблі заради розваги.'),
  ('The Class Masters district: every trainer takes recruits from level 1.', 'Квартал майстрів класів: кожен наставник бере новобранців з 1 рівня.'),
  ('The Gnawed Deep opens off the Old Quarry Road.', 'Вхід до Згризеної Глибини — біля Шляху Старого Кар''єру.'),
  ('The Hearth Moot', 'Вогнищеве Віче'),
  ('The Junk Dealer is in the Shops district of Hearthmoor.', 'Лахмітник — у кварталі крамниць Гартмура.'),
  ('The Kaldmark ones already have. Took three of my benches outside and drank a cask dry. The Sunreach envoy sent a servant to ask whether we had glass cups.', 'Кальдмаркські вже пили. Винесли три мої лави надвір і висушили бочку. А посланець Санрічу прислав слугу спитати, чи є в нас скляні келихи.'),
  ('The Watch house in Hearthmoor.', 'Вартівня в Гартмурі.'),
  ('The Watch takes you in', 'Варта бере тебе до себе'),
  ('The Whisperwood lies on the isle, a short walk from Hearthmoor.', 'Шепітний ліс — на острові, недалеко від Гартмура.'),
  ('The Workshops district, or the bench at the Herb Garden.', 'Квартал майстерень або верстат у Трав''яному саду.'),
  ('The assassin hides in Mossy Hollow.', 'Убивця ховається в Моховій Улоговині.'),
  ('The dead keep the tongue they died speaking. One of those shades was a Briarsworn courier once. He gave me the words, and then he was quiet, and I think he was glad of it.', 'Мертві зберігають мову, якою говорили, коли померли. Одна з тих тіней колись була гінцем Терноприсяжних. Він дав мені слова, а тоді замовк, і, здається, був тому радий.'),
  ('The herb glade, timberwood, diggings and Shore of the Vale are safe to work.', 'Трав''яна галявина, ліс, копальні й Берег долини безпечні для роботи.'),
  ('The last quarryman', 'Останній каменяр'),
  ('The offer stands.', 'Пропозиція в силі.'),
  ('The storm came out of a clear sky. Green lightning. Thorn storms don''t do that on their own.', 'Буря прийшла з чистого неба. Зелені блискавки. Тернові бурі самі такого не роблять.'),
  ('The story', 'Сюжет'),
  ('The story of Hearthmoor Isle is longer: three new story quests (Faces of Hearthmoor, The thorn-wax seal and The Gnawed Deep) follow the Briarsworn letter that washed up with you, from the chapel to the Whisperwood and down into the isle''s dungeon, before the envoys arrive.', 'Історія острова Гартмур стала довшою: три нові сюжетні завдання («Обличчя Гартмура», «Печатка з тернового воску» і «Згризена Глибина») ведуть слідом за листом Терноприсяжних, який море винесло разом із тобою, — від каплиці до Шепітного лісу й униз, у підземелля острова, ще до прибуття посланців.'),
  ('They eat what the sea brings. This year the sea brings a lot.', 'Вони їдять те, що приносить море. Цього року море приносить багато.'),
  ('Tide''s going out. Best time for finding things. You were a find, you know. Don''t let it go to your head.', 'Вода відступає. Найкращий час, щоб щось знайти. Ти й сам був знахідкою, знаєш. Тільки не задирай носа.'),
  ('Timber, rope, boots. A boot is worth a meal if the other one turns up. Once a whole wheel of cheese, still sealed. Once a harp.', 'Дошки, мотузки, чоботи. Чобіт вартий обіду, якщо знайдеться другий. Якось — цілу голову сиру, ще запечатану. Якось — арфу.'),
  ('To any of the six crowns, or to Ashcross, the free city. Every envoy’s ship has a berth for a hero who swears to its banner. The guide in your pack compares them.', 'До будь-якої з шести корон або до Попелохрестя, вільного міста. На кораблі кожного посланця є місце для героя, що присягне його стягові. Посібник у твоїй торбі їх порівнює.'),
  ('Tobin Ashgrove sits by the City gate.', 'Тобін Ешгроув сидить біля міської брами.'),
  ('Townsfolk', 'Містяни'),
  ('Trains Wardens in the class hall.', 'Навчає Вартових у залі класів.'),
  ('Twelve beginner errands from people all over the isle, each a first try of one thing: fishing, cooking, dismantling, wild resource sites, Auto-Battle, attributes, the skill tree, bounties, fighting beside another hero, the auction house and the second floor of the Gnawed Deep. Seven new people to meet: a beachcomber, an angler, a farmer, a quarryman, the Watch''s cook, the landlady of the tavern and the harbourmaster.', 'Дванадцять доручень для новачків від людей з усього острова, кожне — перша спроба чогось одного: рибальство, кулінарія, розбирання, дикі ресурсні місця, автобій, характеристики, дерево вмінь, нагороди, бій пліч-о-пліч з іншим героєм, аукціон і другий ярус Згризеної Глибини. Сім нових людей: збирачка з берега, рибалка, фермерка, каменяр, кухар Варти, господиня таверни й начальник гавані.'),
  ('Two to six things in a pot and a way to cook them: stew, roast, bake, brew and the rest. The same pot always makes the same dish, so remember what works.', 'Від двох до шести інгредієнтів у казан і спосіб приготування: тушкувати, смажити, пекти, варити й так далі. Той самий казан завжди дає ту саму страву, тож запам''ятовуй, що вдається.'),
  ('Walking over…', 'Ідеш туди…'),
  ('Walks the tideline at the Wreck of the Gull.', 'Ходить лінією прибою біля Уламків «Чайки».'),
  ('Well done. That is worth more than the coin, though the coin is yours.', 'Добра робота. Це варте більшого, ніж монети, але монети твої.'),
  ('What are the bogles?', 'Що таке боглі?'),
  ('What bites in the Sound?', 'Що клює в протоці?'),
  ('What do I do with all this fish?', 'Що мені робити з усією цією рибою?'),
  ('What do you find on this beach?', 'Що ти знаходиш на цьому березі?'),
  ('What do you make of the Briarsworn letter?', 'Що ти думаєш про лист Терноприсяжних?'),
  ('What happened to the farm?', 'Що сталося з хутором?'),
  ('What happened to the other quarrymen?', 'Що сталося з іншими каменярами?'),
  ('What is the Gnawed Deep?', 'Що таке Згризена Глибина?'),
  ('What this quest teaches', 'Чого вчить це завдання'),
  ('What was in that oilskin packet?', 'Що було в тому промасленому пакунку?'),
  ('What was the Gull?', 'Що то була за «Чайка»?'),
  ('Whatever they sign at the Moot, I hope they sign it quickly. Envoys are bad for furniture.', 'Хай що вони підпишуть на Вічі, аби тільки швидко. Посланці погано впливають на меблі.'),
  ('Where can I sail?', 'Куди я можу відплисти?'),
  ('Where do I find others to fight with?', 'Де знайти, з ким битися пліч-о-пліч?'),
  ('Where do I get ingredients?', 'Де взяти інгредієнти?'),
  ('Who carved the token the guardian carried?', 'Хто вирізьбив жетон, який мав при собі сторож?'),
  ('Who do you cook for?', 'Для кого ти готуєш?'),
  ('Who is the bard who plays here?', 'Хто той бард, що тут грає?'),
  ('Why are the crabs so bold?', 'Чому краби такі зухвалі?'),
  ('Why eat before a fight?', 'Навіщо їсти перед боєм?'),
  ('Why gather where the monsters are?', 'Навіщо збирати там, де монстри?'),
  ('Why won''t ships bring anyone back?', 'Чому кораблі нікого не везуть назад?'),
  ('Will the envoys drink here?', 'Посланці питимуть тут?'),
  ('Wipe your feet. If you''re hungry, there''s a pot. If you''re cooking, there''s a better pot.', 'Витри ноги. Якщо голодний — ось казан. Якщо куховаритимеш — ось казан кращий.'),
  ('Works the forge of the Enhancement Center.', 'Працює біля горна в Центрі покращень.'),
  ('You stand elsewhere in town. Walk over to {0} to {1}.', 'Ти стоїш деінде в місті. Підійди до: {0}, щоб {1}.'),
  ('You''re on my land. As long as you''re here to fight what''s on it, you''re welcome.', 'Ти на моїй землі. Якщо прийшов битися з тим, що на ній завелося, — ласкаво прошу.'),
  ('Your quest log is full', 'Твій журнал завдань повний'),
  ('Your quest log is full. Hand in or abandon a quest first.', 'Твій журнал завдань повний. Спершу здай або покинь якесь завдання.'),
  ('hand it in', 'здати його'),
  ('take it', 'взяти його'),
  ('{0} has more to tell, once you have seen more.', '{0} розкаже більше, коли ти більше побачиш.'),
  ('{0}. You are at {1} of {2}. Come back when it is done.', '{0}. У тебе {1} з {2}. Повертайся, коли впораєшся.'),
  ('{0}/{1} done', 'виконано {0}/{1}'),
  ('· level {0}', '· рівень {0}'),
  ('✓ done · ! ready to take · … in progress · ? hand it in · faded: later', '✓ виконано · ! можна взяти · … триває · ? здай його · бляклі: пізніше'),
  ('✔ {0} to hand in', '✔ здати: {0}'),
  ('🌱 Hearthmoor Isle · the beginner''s path', '🌱 Острів Гартмур · шлях новачка'),
  ('💬 Talk', '💬 Поговорити'),
  ('💬 Talk to {0}', '💬 Поговорити: {0}'),
  ('💬 {0} new to ask', '💬 нових питань: {0}'),
  ('🚶 Walk over', '🚶 Підійти')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.k, 'v0.22.15 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Quests and keepsakes (34)
with t(k, uk) as (values
  ('A disc of black heartwood carved with a thorn, taken from the guardian of the Mouth. Someone below the quarry is making these.', 'Диск із чорної серцевини з вирізьбленим терном, забраний у сторожа Пащі. Хтось під кар''єром їх виготовляє.'),
  ('A lean woman with a sack and a hooked pole picks through the wreckage. "Nell Gannet. I find what the sea leaves. You, mostly, this time." The crabs are cutting open the cargo bales before she can reach them. "Clear three of those shingle crabs off the bales and you can keep the bandages I find."', 'Худорлява жінка з мішком і багром порпається в уламках. «Нелл Ганнет. Я знаходжу те, що лишає море. Цього разу здебільшого тебе». Краби розтинають тюки з вантажем раніше, ніж вона до них дістається. «Прожени з тюків трьох тих галькових крабів, і бинти, які я знайду, твої».'),
  ('A line in the Sound', 'Волосінь у протоці'),
  ('Ada Hollin leans on her hoe at the edge of a field gone half to briar. "The good herbs grow where nobody dares to pick them." The glades, woods and diggings of the farms are wild resource sites: untouched ground pays more, but things live there. Gather three times at a wild site (☠ on the map) and be ready to fight. Her old sickle is yours when you are done.', 'Ада Голлін спирається на сапу на краю поля, що наполовину заросло терниною. «Добрі трави ростуть там, де ніхто не наважується їх рвати». Галявини, гаї й розкопи хуторів — це дикі місця ресурсів: незаймана земля дає більше, але там хтось живе. Збери тричі на дикому місці (☠ на мапі) і будь готовий битися. Коли впораєшся, її старий серп твій.'),
  ('An old man sits on an upturned boat with a line in the water, though the tide is out. "Corwin Salt. Fished the Sound since before the Thorn. Fish don''t care who rules." Fishing is gathering at the water. Cast here on the Shore three times, with a rod if you have one and without if you must. The rod he gives you after is yours to keep.', 'Старий сидить на перевернутому човні з волосінню у воді, хоч зараз відплив. «Корвін Солт. Рибалю в протоці ще відтоді, як не було Терну. Рибі байдуже, хто править». Риболовля — це збирання біля води. Закинь тут, на Березі, тричі: з вудкою, якщо маєш, а як ні, то й без неї. Вудка, яку він дасть потім, лишиться тобі.'),
  ('Brannoc walks you through the gate himself. "A town is its people. Learn their names before you learn its roads." Open the People tab of any place in town, talk to three of the folk who live here and hear them out.', 'Браннок сам проводить тебе крізь браму. «Місто — це його люди. Вивчи їхні імена раніше, ніж його дороги». Відкрий вкладку «Люди» будь-якого місця в місті, поговори з трьома місцевими й вислухай їх.'),
  ('Brood Token', 'Знак виводку'),
  ('Coin from strangers', 'Монета від чужинців'),
  ('Cook Ambrose Tallow wipes his hands on an apron that was white once. "Forty mouths at the Watch and one cook. You caught fish? Good. Now make something of them." Cook any dish in the Kitchen: put two or more ingredients in a pot and pick a method. Buy what you lack from Hilde at the Grocer. A meal eaten before a fight lasts longer than any potion.', 'Кухар Амброз Лій витирає руки об фартух, що колись був білим. «Сорок ротів у Варті й один кухар. Ти наловив риби? Добре. Тепер зроби з неї щось». Приготуй будь-яку страву на Кухні: поклади в казанок два чи більше інгредієнти й обери спосіб. Чого бракує, купи в Гільди в бакалії. Страва, з''їдена перед боєм, діє довше за будь-яке зілля.'),
  ('Deeper than the Mouth', 'Глибше за Пащу'),
  ('Dunmar the smith turns a bent blade in the light. "One man''s rubbish is another man''s ore." Gear you will never wear can be broken down into materials for crafting. Dismantle one item, from your bag on the Hero tab.', 'Коваль Дунмар крутить погнутий клинок проти світла. «Що одному мотлох, то іншому руда». Спорядження, яке ти ніколи не вдягнеш, можна розібрати на матеріали для ремесла. Розбери один предмет зі своєї сумки на вкладці «Герой».'),
  ('Ebb Cotter, the last quarryman on the Old Quarry Road, guards the shaft with a lantern and a pick he no longer swings. "Beat the thing at the Mouth, did you? The galleries below are worse, all spores and soft walls." Go down to the second floor of the Gnawed Deep and beat its guardian.', 'Ебб Коттер, останній каменяр на Шляху Старого Кар''єру, стереже шахту з ліхтарем і кайлом, яким уже не махає. «Здолав ту тварюку в Пащі, так? Галереї нижче гірші, самі спори та м''які стіни». Спустися на другий ярус Згризеної Глибини й здолай його сторожа.'),
  ('Faces of Hearthmoor', 'Обличчя Гартмура'),
  ('Ink and nails', 'Чорнило й цвяхи'),
  ('Learn a form', 'Вивчи прийом'),
  ('Let the blade swing', 'Хай клинок махає сам'),
  ('Marda Fenn slides a mug across the bar before you ask. "Heroes who fight alone die alone. Heroes who fight together come back and drink." Fight beside another hero once: start a party fight, run Group Auto-Battle with your party, or answer someone''s Call for help with Join fight.', 'Марда Фенн підсуває тобі кухоль через шинквас, ще поки ти не попросив. «Герої, що б''ються самі, самі й помирають. Герої, що б''ються разом, повертаються й п''ють». Побийся пліч-о-пліч з іншим героєм хоча б раз: почни бій загоном, запусти груповий автобій зі своїм загоном або відгукнися на чиєсь «Поклич на допомогу» кнопкою «Приєднатися до бою».'),
  ('Marshal Hedda Strand does not look up from the practice post. "Every hero who walks into my yard wants a sword. Nobody wants the footwork." Your passive tree, the Thornweb, grows with every level. Open the Skills tab, then Skill tree, and learn one node.', 'Маршалка Гедда Странд не відводить очей від тренувального стовпа. «Кожен герой, що заходить на мій двір, хоче меча. Ніхто не хоче вчитися працювати ногами». Твоє пасивне дерево, Тернова Мережа, росте з кожним рівнем. Відкрий вкладку «Уміння», потім «Дерево вмінь», і вивчи один вузол.'),
  ('Nell Gannet the beachcomber brought an oilskin packet up from the wreck: a letter sealed in green wax and pressed with a thorn. Sister Wren turns it over and over. "Briarsworn. Their cipher, too. I cannot read it, but the dead of the Whisperwood remember every tongue." Win 4 fights in the Whisperwood and listen to what the shades whisper as they fall.', 'Нелл Ганнет, збирачка з узбережжя, принесла з уламків пакунок у промасленій тканині: лист, запечатаний зеленим воском із відбитком терну. Сестра Рен крутить його в руках знову й знову. «Терноприсяжні. І їхній шифр. Я не прочитаю його, але мертві Шепітного лісу пам''ятають кожну мову». Виграй 4 бої в Шепітному лісі й послухай, що шепочуть тіні, коли падають.'),
  ('Nobody drinks alone', 'Ніхто не п''є сам'),
  ('Nothing goes to waste', 'Ніщо не пропадає'),
  ('Old bones, young legs', 'Старі кості, молоді ноги'),
  ('Orsolya keeps the auction house as if it were a temple and gold its god. "The Junk Dealer pays you what he likes. Strangers pay what a thing is worth to them." From level 5 you may sell to other heroes. List any item or material on the auction house and name your price.', 'Орсоля веде аукціонний дім так, ніби це храм, а золото — його бог. «Лахмітник платить тобі скільки захоче. Чужинці платять, скільки річ варта для них». З 5-го рівня можна продавати іншим героям. Вистав на аукціон будь-який предмет або матеріал і назви свою ціну.'),
  ('Pell Rooke nods at the board by the gate. "Fresh bounties every twenty hours. Coin for anyone who can read and swing." Take a bounty from the board, finish it and hand it in. The board always comes back, so this is work you can return to for the rest of your days.', 'Пелл Рук киває на дошку біля брами. «Свіжі нагороди кожні двадцять годин. Монета для кожного, хто вміє читати й махати мечем». Візьми завдання з дошки нагород, виконай і здай його. Дошка завжди оновлюється, тож до цієї роботи можна повертатися до кінця твоїх днів.'),
  ('Pell Rooke taps his ledger with his one hand. "Half the Watch fights the same rat a hundred times. The clever half lets the arm do it while they sleep." On Hearthmoor Isle, 5 wins against one kind of monster unlock Auto-Battle against it (20 everywhere else). Start Auto-Battle once: press ⟳ beside a monster you have beaten five times.', 'Пелл Рук стукає своєю єдиною рукою по книзі записів. «Пів Варти б''ється з тим самим щуром сотню разів. Розумніша половина дає руці робити це, поки сама спить». На острові Гартмур 5 перемог над одним видом монстрів відкривають автобій проти нього (деінде — 20). Запусти автобій один раз: натисни ⟳ біля монстра, якого ти переміг п''ять разів.'),
  ('Supper for the Watch', 'Вечеря для Варти'),
  ('The Gnawed Deep', 'Згризена Глибина'),
  ('The green seal from the Briarsworn letter, cut away by Sister Wren and given back to you. Knowing your enemy''s mark is half of facing it.', 'Зелена печатка з листа Терноприсяжних, яку сестра Рен зрізала й віддала тобі. Знати знак ворога — це вже пів справи.'),
  ('The shades gave Wren the words of the letter: "The Gull must not reach Hearthmoor. Meet below the quarry when the envoys come." Brannoc''s jaw sets. Under the Old Quarry Road lies the Gnawed Deep, a dungeon of three floors, and something has been nesting in its Mouth. "Go down, beat whatever guards the first floor and bring me proof." Every floor has a guardian; beat it and the stair to the next one opens. Chests wait on every floor.', 'Тіні передали Рен слова листа: «"Чайка" не повинна дістатися Гартмура. Зустріч під кар''єром, коли прибудуть посли». Браннок стискає щелепи. Під Шляхом Старого Кар''єру лежить Згризена Глибина, підземелля на три яруси, і в її Пащі щось звило гніздо. «Спустися, здолай того, хто стереже перший ярус, і принеси мені доказ». На кожному ярусі є сторож; здолай його, і відкриються сходи на наступний. На кожному ярусі чекають скрині.'),
  ('The thorn-wax seal', 'Печатка з терновим воском'),
  ('Thorn-Wax Seal', 'Печатка з тернового воску'),
  ('Tobin looks you up and down from his bucket. "You have the look of somebody who just got stronger and doesn''t know where to put it." Every level gives you attribute points. Open the Hero tab, then Stats, and spend at least one: Strength hits harder, Vitality keeps you standing.', 'Тобін оглядає тебе з ніг до голови, сидячи на своєму відрі. «Маєш вигляд того, хто щойно подужчав і не знає, куди це подіти». Кожен рівень дає очки атрибутів. Відкрий вкладку «Герой», потім «Характеристики», і витрать хоча б одне: Сила б''є сильніше, Витривалість тримає на ногах.'),
  ('Untouched ground', 'Незаймана земля'),
  ('What the sea gave back', 'Що повернуло море')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.k, 'v0.22.15 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
