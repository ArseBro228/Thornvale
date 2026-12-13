-- v0.20.8: the story start, part 2 (world overhaul, stage 8). Re-runnable.
--
-- * The Briarsworn assassin: a mini boss in Mossy Hollow that the story quest "Ashes of the truce" now asks you to slay.
-- * First days: every capital (and Ashcross) gets a Steward's hall with three quests for heroes of that side only:
--   the steward's version of the war, the war board and the mailbox, and a threat in a home land.
-- * chronicle(): the story pages a hero has heard (claimed story and first-days quests), for the guide's Chronicle tab.

-- The assassin: a level 6 boss cloned from Old Mother Bramble, with her drops.
insert into public.monsters
select (jsonb_populate_record(m, jsonb_build_object(
          'id', 'briarsworn_assassin', 'name', 'The Briarsworn Assassin', 'level', 6,
          'hp', round(m.hp * 1.12), 'atk', round(m.atk * 1.06),
          'flavor', 'A killer grown, not born: bark for skin, thorns for knives, and a hood of dead leaves. It came up through the floor of the Watch hall and fled into Mossy Hollow.')::jsonb)).*
  from public.monsters m where m.id = 'mother_bramble'
on conflict (id) do nothing;
insert into public.monster_loot
select (jsonb_populate_record(l, jsonb_build_object('monster_id', 'briarsworn_assassin'))).*
  from public.monster_loot l where l.monster_id = 'mother_bramble'
   and not exists (select 1 from public.monster_loot x where x.monster_id = 'briarsworn_assassin');

update public.quests set kind = 'kill', target = 'briarsworn_assassin', need = 1, min_level = 5,
  intro = 'The Moot opens in the Watch hall, and the thorns open with it: briars burst through the floor and a Briarsworn assassin strikes at the envoys, then flees into Mossy Hollow. Hunt it down. If it is too strong for you alone, press Call for help in the fight, or join another hero''s fight from the area. On the body lie tokens that each envoy reads as proof against a rival, and the truce dies before it is signed. "The Watch cannot keep you," Brannoc says. "Choose who you sail with."'
 where id = 'story_moot';

-- The Steward's hall in every capital and in Ashcross (where the Watch house stands in Hearthmoor).
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select z.id || '_steward', z.id, 'Steward''s hall', 'quests', 'steward', w.area, w.x, w.y,
       'The crown''s steward keeps the war rolls and hands out the first tasks to new arrivals.', w.sort, null
  from public.sides s join public.zones z on z.name = s.capital and z.city
  cross join (select * from public.city_spots where id = 'hm_watch') w
on conflict (id) do nothing;

-- First days: three quests per side, only for heroes of that side (ids first_<side>_n).
with lore(side, war) as (values
  ('kaldmark', 'Duskmere''s dead crews sink our longships and keep the sailors, and Valdremar claims the Iron Diadem that is ours by every right of steel. The Jarl wants shields on both fronts.'),
  ('duskmere', 'Kaldmark burns our wrecks for fear of what walks out of them, and Sunreach thinks it can buy the reefs we drowned for. Our dead remember who wronged them.'),
  ('sunreach', 'Duskmere picks our wrecks and calls it salvage, and Varnholt wants fifty years of crystal for swords we could have bought cheaper. Every war is a ledger, and we keep ours in the black.'),
  ('varnholt', 'Sunreach owes us fifty years of steel and pays in excuses, and the Thornwild grows a little closer to our forges every season. We hold the Ember Line, and we collect our debts.'),
  ('sylvarran', 'Valdremar''s knights burn living groves and call it faith, and we hang them from the trees they spared. On the Green Line we still believe the Thorn can be tamed. Someone has to.'),
  ('valdremar', 'The Covenant shelters heresy in its groves, and Kaldmark keeps the Iron Diadem that should crown the true heir of Vael. Our oaths do not bend, and neither do our lines.'),
  ('ashcross', 'Ashcross answers to no crown. Every kingdom calls us thieves and every kingdom trades with us. Here the only law outside the walls is the one you carry on your belt.')),
home as (
  select s.id side, s.name, s.capital,
         (select r.id from public.regions r where r.side = s.id and r.open and not coalesce(r.water, false)
             and not exists (select 1 from public.zones z where z.region = r.id and (z.city or z.settlement is not null))
           order by r.min_level, r.id limit 1) land
    from public.sides s)
insert into public.quests (id, npc, title, intro, min_level, max_level, requires, kind, target, need, target_level,
                           reward_gold, reward_xp, reward_item, reward_consumable, reward_qty, repeatable, sort, reward_class)
select q.id, 'steward', q.title, q.intro, q.min_level, null, q.requires, q.kind, q.target, q.need, 6,
       q.gold, q.xp, null, null, 0, false, q.sort, null
  from home h join lore l on l.side = h.side
  cross join lateral (values
    ('first_' || h.side || '_1', 'The steward''s war', 6, null::text, 'do', 'side', 1, 100, 600, -92,
     format('The steward of %s looks you over. "Another ship, another sword. Good. Here is how things stand." %s Come back when you have heard it: this one is done as soon as you take it.', h.capital, l.war)),
    ('first_' || h.side || '_2', 'Board and mailbox', 6, 'first_' || h.side || '_1', 'do', 'mail', 1, 100, 600, -91,
     format('"Two things every soldier of %s needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.', h.name)),
    ('first_' || h.side || '_3', case when h.side = 'ashcross' then 'Teeth for the road' else 'A threat at home' end, 6, 'first_' || h.side || '_2',
     case when h.side = 'ashcross' then 'do' else 'land' end,
     case when h.side = 'ashcross' then 'level' else h.land end,
     case when h.side = 'ashcross' then 8 else 5 end, 150, 900, -90,
     case when h.side = 'ashcross'
       then '"The lands around the crater eat soft heroes." Grow strong before you walk them: reach level 8. Then the world is yours, and so are its dangers.'
       else format('"Something is killing travellers in %s, close to home. Clear it, and then the realm is yours to serve." Win fights anywhere in that land.',
                   (select name from public.regions where id = h.land)) end)
  ) q(id, title, min_level, requires, kind, target, need, gold, xp, sort, intro)
on conflict (id) do update set title = excluded.title, intro = excluded.intro, requires = excluded.requires, kind = excluded.kind,
  target = excluded.target, need = excluded.need, reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, sort = excluded.sort;

-- Only heroes of that side see or take its first-days quests.
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.get_city_state_core()'::regprocedure,
  $a$and not (q.id like 'story\_%' and c.side is not null)$a$,
  $b$and not (q.id like 'story\_%' and c.side is not null) and (q.id not like 'first\_%' or q.id like 'first\_' || coalesce(c.side, '-') || '\_%')$b$);
select pg_temp.patch('public.accept_quest_core(text)'::regprocedure,
  $a$  if c.level < q.min_level then raise exception$a$,
  $b$  if q.id like 'first\_%' and q.id not like 'first\_' || coalesce(c.side, '-') || '\_%' then   /* v0208 first days */
    raise exception 'That task is for another side' using detail = public.err_ev('e_quest_other_side', '[]'::jsonb);
  end if;
  if c.level < q.min_level then raise exception$b$);

-- The Chronicle: every story page this hero has heard.
create or replace function public.chronicle() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'npc', q.npc, 'title', q.title, 'intro', q.intro, 'at', cq.claimed_at)
                            order by cq.claimed_at, q.sort), '[]'::jsonb)
    from public.character_quests cq join public.quests q on q.id = cq.quest_id
   where cq.character_id = (select id from public.my_character()) and cq.times_done > 0
     and (q.id like 'story\_%' or q.id like 'first\_%')
$$;
revoke execute on function public.chronicle() from public, anon;
grant execute on function public.chronicle() to authenticated;
