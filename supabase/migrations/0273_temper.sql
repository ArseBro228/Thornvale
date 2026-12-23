-- v0.36.4 "Temper": the second of five steps of the new crafting (Arsen, 2026-12-23: "Build all five steps").
-- A piece has a body and a temper. The body is how strong it is: the tier. The temper is what it is like: every metal, wood and leather gives gear its own nature, whatever its
-- tier, so old materials stay useful. A temper is given while the piece is made, or later, to gear the hero already has. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. What monsters are made of
-- ---------------------------------------------------------------------------------------------------------------
-- beast, folk (people and giants), undead, spirit (ghosts, fae, demons), stone (golems, elementals, crystal), plant, horror. Told by the name, like the portraits
-- (src/lib/areas.ts). The dungeon's word in front ("Barnacled", "Bone-Pale") says where it lives, not what it is.
create or replace function public.monster_kin(p_name text) returns text language sql immutable set search_path to 'public' as $$
  select case
    when p_name in ('Cellar Bravo', 'Cellar Hexer', 'Nan Threepence', 'One-Eyed Morrow', 'The Crag Tyrant', 'The Mine Lord') then 'folk'
    when p_name in ('Under-Gardener', 'The Head Gardener', 'The Moss Mother', 'The Plague Mother', 'The Rotfather', 'The Withered Matron') then 'plant'
    when p_name in ('Returned Miner', 'The Bellringer', 'The Grey Mayor', 'The Hanging Judge', 'The Hangman', 'The Sun-Eaten Prince') then 'undead'
    when p_name in ('The Last Lamplighter', 'Old Hob Hollin', 'The Pale Bride') then 'spirit'
    when p_name in ('Ashen Vulture', 'Fenrik the White', 'Iceworm', 'The Great Iceworm', 'Old Blackjaw', 'Skyrender', 'The Brood Queen', 'The Brood Tyrant', 'The Grotto Mother', 'The Tide Mother') then 'beast'
    when p_name in ('The False Sun', 'The Mirage Queen', 'The Salt King', 'The Steppe Burner') then 'stone'
    when p_name in ('The Rot Sovereign', 'The Unlit') then 'horror'
    when b ~* 'garrison$|^settlement guards$|rider\y|centaur' then 'folk'
    when b ~* 'golem|construct|sentinel|gargoyle|automaton|elemental|djinn' then 'stone'
    when b ~* '\ylich\y|skeleton|mummy|zombie|ghoul' then 'undead'
    when b ~* 'mastiff|wolf|hound|hyena|jackal|\yhog\y' then 'beast'
    when b ~* 'horror' then 'horror'
    when b ~* 'treant|dryad|shambler' then 'plant'
    when b ~* 'scarecrow' then 'spirit'
    when b ~* 'wolf|hound|jackal|howler|spider|weaver|\yweb|widow|threads' then 'beast'
    when b ~* 'ghost|shade|wisp|wraith|spirit|ghast|phantom|mourner|banshee' then 'spirit'
    when b ~* 'skeleton|bone|dead|ghoul|ghul|zombie|drowned|corpse|knight|wight|mummy|revenant|husk|barrow|draugr' then 'undead'
    when b ~* 'bandit|brigand|captain|highway|smuggler|cutthroat|raider|bruiser|wrecker|footpad|reaver|thief|robber|guard|sentry|huskarl|warden|keeper|miner|delver|master|\yboss\y|soldier|marauder|templar|nomad|champion' then 'folk'
    when b ~* 'boar|beetle|crawler|creeper|\ytick|scarab|grub|\ybear|owlbear|yeti|stag\y|\yelk\y|deer|lynx|\ycat\y|panther|sphinx|mammoth|walrus|\yseal\y|\ybull\y|\ymole\y|burrower|\ybeast|\yape\y|brute|\yram\y|serpent|wyrm|wurm|snake|\yeel\y|drake|dragon|viper|wyvern|leviathan|\yasp\y|toad|turtle|tortoise|snapper|crocodile|skink|salamander|lizard|\yfrog' then 'beast'
    when b ~* 'troll|ogre|giant|colossus|titan' then 'folk'
    when b ~* 'golem|construct|sentinel|gargoyle|guardian|automaton|walking stone|elemental|djinn|devil|whirlwind|spawn' then 'stone'
    when b ~* '\ybat\y|rat\y|rats|crab|shell|barnacle' then 'beast'
    when b ~* '\yimp\y|demon|fiend|sprite|pixie|\yfae|bogle|siren|selkie' then 'spirit'
    when b ~* '\yhag\y|witch|acolyte|cultist|priest|monk|mage|shaman|caller|granny|abbot|cantor|choir' then 'folk'
    when b ~* '\ycrow\y|raven|harpy|gull|bird|hawk|gryphon|\yroc\y|\yowl\y|petrel|magpie|harrier' then 'beast'
    when b ~* 'mushroom|fung|spore|mycel|myconid|\ycap\y|puffball|puffcap|shambler' then 'plant'
    when b ~* 'leech|swarm|\yfly\y|wasp|hive|drone|gnat|\ymoth\y' then 'beast'
    when b ~* 'ooze|slime|slug|bloat|spitter' then 'plant'
    when b ~* 'horror|lurker|stalker|hunter|\ymaw\y' then 'horror'
    when b ~* 'thorn|briar|bramble|vine|\yroot|reed|treant|dryad|bloom|bark' then 'plant'
    when b ~* 'ember|flame|fire|\yash\y|cinder|magma|lava|scorched|charred|molten|burnt|\yice\y|frost|frozen|snow|rime|white silence|crystal|glass|shard|prism|quartz|\ygem|geode|mirror|reflection|refractor|storm|thunder|lightning|spark|gale' then 'stone'
    when b ~* 'scorpion|venomtail|\yfish|shark|\ypike\y|kelp|reef' then 'beast'
    when b ~* 'garrison|legion|squire|crossbow|archer|shield|berserker|harpoon|rider|mercenary|sellsword|tribune|legate|proctor|oathless|unbowed|standard|bloodaxe|stonebelly|last charge|winter jarl|sea-king|quaestor|oath unbroken|corsair|poacher|deserter|scavenger|outcast|assassin|hookhand|blackflag|blackmane|greenhood|admiral|huntsman|coiner|redcap|pretender|hoarder|gallows pick' then 'folk'
    when b ~* 'lion|clawmother|hyena|mastiff|alpha|pack(mother|lord)|litter|\yhart\y|griffon|vulture|crowmother|cloudclaw|old wing|behemoth|\yhulk\y|mauler|greyhide|ore-eater|gnaw|kobold|burrow' then 'beast'
    when b ~* 'jotun|goldscale|stone-stacker|mountain|earthshaker|ravager|stonejaw' then 'folk'
    when b ~* 'saint\y|thrall|vault|brass|watcher|colonnade|crucible|hoist|unquenched|slagfather|bellows|heartstone|facets|resonance|seam|lode|red vein|heart shard' then 'stone'
    when b ~* 'seedling|seedbearer|oakfather|thistle|nettle|undying|glade|rot-mother|plague' then 'plant'
    when b ~* 'brood|venom-mother|hatch|crawling|moults|marsh-king|mire-mother' then 'beast'
    when b ~* 'deep one|the deep\y|lure|lanternjaw|thing in|pearl eater|sleeper|pool dweller|lowtide|lightless|unseen|larder|tide' then 'horror'
    when b ~* 'scuttler|saltmaw' then 'beast'
    when b ~* 'trickster|mist-(walker|queen)|fog-?(mother|walker)|\yveil\y' then 'spirit'
    when b ~* 'warlock|whisperer|archivist|heresiarch|embalmer|satrap|clerk|starborn|flagellant|pilgrim|sun-eyed|magistrate|sheikh' then 'folk'
    when b ~* 'khan of ashes|ever-burning|candle|tallow' then 'stone'
    when b ~* 'skyrender|sand-king|\ysinks\y' then 'beast'
    when b ~* 'weeping|lost soul|\ysoul\y|shadow|vigil|lamplighter|sunken bell|^pale ' then 'spirit'
    when b ~* 'unburied|buried|grave|court|mound|sexton|pallbearer|\yking\y|\ylord\y|\yqueen\y|last (mayor|shift)|bell ringer|long sleep|tomb' then 'undead'
    when b ~* 'dwarf|foreman|knocker|goldtail|goldblind|exile|unchained|mother|marta|idwal|octavian|shift' then 'folk'
    else 'folk'
  end from (select regexp_replace(p_name, '^(Brass-Bound|Sealed|Sump|Lode-Mad|Gravebound|Tunnel|Heart-Brood|Burrow|Bone-Pale|Imperial|Larder|Vault|Deep-Bred|Crypt-Fed|Oathsworn|Deathless|Ore-Scaled|Tallow-Eyed|Pale|Tide|Spore-Ridden|Fathom|Brood|Lampless|Shrouded|Dust-Blind|Barnacled|Mouldering|Cistern|Kelp-Hung|Root-Fed|Soot-Blind|Cinder|Furnace-Born|Dust-Wrapped|Blackwater|Crucible|Rime|Wreck|Magma|Icicle|Crevasse|Cast-Iron|Brine-Soaked|Winterheart|Lake-Frozen|Stormbound|Forgebound) ', '') b) q
$$;
revoke all on function public.monster_kin(text) from public, anon, authenticated;
alter table public.monsters add column if not exists kin text;
update public.monsters set kin = public.monster_kin(name) where kin is distinct from public.monster_kin(name);
create or replace function public.monster_kin_set() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  new.kin := public.monster_kin(new.name);
  return new;
end $$;
revoke all on function public.monster_kin_set() from public, anon, authenticated;
drop trigger if exists monster_kin_set on public.monsters;
create trigger monster_kin_set before insert or update of name on public.monsters for each row execute function public.monster_kin_set();

-- ---------------------------------------------------------------------------------------------------------------
-- 2. The natures
-- ---------------------------------------------------------------------------------------------------------------
-- w_*: on a weapon, a_*: on armor, s_*: on a shield (only where it differs). lo is the value on a piece of the first tier, hi on one of the tenth. The same numbers stand in
-- src/lib/temper.ts; tests/db/temper.test.mjs compares them.
create table if not exists public.tempers (
  id text primary key references public.resources(id), family text not null check (family in ('ingot', 'plank', 'leather')), tier int not null, word text not null,
  w_key text, w_lo numeric, w_hi numeric, a_key text, a_lo numeric, a_hi numeric, s_key text, s_lo numeric, s_hi numeric);
alter table public.tempers enable row level security;
drop policy if exists "content is public" on public.tempers;
create policy "content is public" on public.tempers for select using (true);
insert into public.tempers (id, family, tier, word, w_key, w_lo, w_hi, a_key, a_lo, a_hi, s_key, s_lo, s_hi) values
  ('ingot_1',    'ingot',   1,  'Lively',    'speed',        0.04,  0.10,  'mregen',        0.0024, 0.006, null, null, null),
  ('ingot_2',    'ingot',   2,  'Honest',    'acc',          0.03,  0.08,  'def_pct',       0.02,   0.048, null, null, null),
  ('ingot_3',    'ingot',   3,  'Pure',      'undead:dmg',   0.08,  0.20,  'tenacity',      0.03,   0.075, null, null, null),
  ('ingot_4',    'ingot',   4,  'Heavy',     'combo:crack',  0.15,  0.40,  'res_physical',  0.009,  0.022, 'block', 0.015, 0.04),
  ('ingot_5',    'ingot',   5,  'True',      'crit',         0.02,  0.06,  'dodge',         0.009,  0.022, null, null, null),
  ('ingot_6',    'ingot',   6,  'Angry',     'first_strike', 0.08,  0.20,  'hurt:dmg',      0.03,   0.075, null, null, null),
  ('ingot_7',    'ingot',   7,  'Barbed',    'pen',          0.03,  0.08,  'thorns',        0.012,  0.03,  null, null, null),
  ('ingot_8',    'ingot',   8,  'Hungry',    'lifesteal',    0.02,  0.05,  'regen',         0.001,  0.0025, null, null, null),
  ('ingot_9',    'ingot',   9,  'Swift',     'double',       0.03,  0.08,  'speed',         0.012,  0.03,  null, null, null),
  ('ingot_10',   'ingot',   10, 'Living',    'living',       0.006, 0.014, 'hp_pct',        0.016,  0.04,  null, null, null),
  ('plank_1',    'plank',   1,  'Light',     'speed',        0.04,  0.10,  null, null, null, null, null, null),
  ('plank_2',    'plank',   2,  'Stout',     'acc',          0.03,  0.08,  null, null, null, null, null, null),
  ('plank_3',    'plank',   3,  'Springy',   'first_strike', 0.08,  0.20,  null, null, null, null, null, null),
  ('plank_4',    'plank',   4,  'Patient',   'crit_dmg',     0.06,  0.18,  null, null, null, null, null, null),
  ('plank_5',    'plank',   5,  'Stubborn',  'pen',          0.03,  0.08,  null, null, null, null, null, null),
  ('plank_6',    'plank',   6,  'Warm',      'regen',        0.003, 0.008, null, null, null, null, null, null),
  ('plank_7',    'plank',   7,  'Wild',      'ally_dmg',     0.05,  0.14,  null, null, null, null, null, null),
  ('plank_8',    'plank',   8,  'Pale',      'spen',         0.03,  0.08,  null, null, null, null, null, null),
  ('plank_9',    'plank',   9,  'Deep',      'mana_pct',     0.05,  0.12,  null, null, null, null, null, null),
  ('plank_10',   'plank',   10, 'Kind',      'heal_pow',     0.04,  0.12,  null, null, null, null, null, null),
  ('leather_1',  'leather', 1,  'Patched',   'gold_pct',     0.03,  0.08,  'gold_pct',      0.016,  0.04,  null, null, null),
  ('leather_2',  'leather', 2,  'Nimble',    'speed',        0.04,  0.10,  'dodge',         0.009,  0.022, null, null, null),
  ('leather_3',  'leather', 3,  'Weathered', 'mregen',       0.004, 0.012, 'tenacity',      0.03,   0.075, null, null, null),
  ('leather_4',  'leather', 4,  'Padded',    'hp_pct',       0.02,  0.05,  'hp_pct',        0.016,  0.04,  null, null, null),
  ('leather_5',  'leather', 5,  'Scaly',     'crit',         0.02,  0.06,  'first:taken',  -0.03,  -0.075, null, null, null),
  ('leather_6',  'leather', 6,  'Hot',       'hurt:dmg',     0.06,  0.16,  'hurt:dmg',      0.03,   0.075, null, null, null),
  ('leather_7',  'leather', 7,  'Bristly',   'spen',         0.03,  0.08,  'thorns',        0.012,  0.03,  null, null, null),
  ('leather_8',  'leather', 8,  'Sated',     'kill:heal',    0.02,  0.06,  'kill:heal',     0.009,  0.022, null, null, null),
  ('leather_9',  'leather', 9,  'Towering',  'mana_pct',     0.05,  0.12,  'start:shield',  0.012,  0.03,  null, null, null),
  ('leather_10', 'leather', 10, 'Faithful',  'heal_pow',     0.04,  0.12,  'ally_dmg',      0.018,  0.045, null, null, null)
on conflict (id) do update set family = excluded.family, tier = excluded.tier, word = excluded.word, w_key = excluded.w_key, w_lo = excluded.w_lo, w_hi = excluded.w_hi,
  a_key = excluded.a_key, a_lo = excluded.a_lo, a_hi = excluded.a_hi, s_key = excluded.s_key, s_lo = excluded.s_lo, s_hi = excluded.s_hi;

alter table public.inventory add column if not exists temper text;
alter table public.inventory add column if not exists temper_bonus jsonb;

/** What a piece takes its temper from: ingots, planks or leather. Robes wait for cloth; jewelry, tools and the rest take none. */
create or replace function public.temper_family(t public.item_templates) returns text language sql immutable set search_path to 'public' as $$
  select case
    when t.slot = 'weapon' then case when t.wtype in ('bow', 'crossbow', 'deck', 'lute', 'qstaff', 'quill', 'staff', 'totem', 'wand') then 'plank'
                                     when t.wtype = 'grimoire' then 'leather' when t.wtype is not null then 'ingot' end
    when t.slot = 'shield' then 'ingot'
    when t.slot in ('head', 'shoulders', 'chest', 'hands', 'legs', 'feet') then case when t.armor_type = 'heavy' then 'ingot' when t.armor_type in ('light', 'medium') then 'leather' end
  end
$$;
/** The big pieces take twice the material and give twice the nature of the small ones. */
create or replace function public.temper_units(t public.item_templates) returns integer language sql immutable set search_path to 'public' as $$
  select public.level_tier(greatest(1, t.min_level)) * case when t.slot in ('weapon', 'shield', 'chest', 'legs') then 2 else 1 end
$$;
/** Gold for tempering a finished piece: a tenth of what as many ingots of its own tier are worth (prices of 0274). A temper given while the piece is made costs no gold. */
create or replace function public.temper_fee(t public.item_templates) returns integer language sql immutable set search_path to 'public' as $$
  select ceil((array[4, 21, 52, 84, 117, 150, 186, 243, 310, 382])[public.level_tier(greatest(1, t.min_level))] * case when t.slot in ('weapon', 'shield', 'chest', 'legs') then 1 else 0.5 end)::int
$$;
/** What a temper gives a piece: one line, {"crit": 0.04}. It grows with the tier of the piece, not of the temper. */
create or replace function public.temper_line(p_temper text, t public.item_templates) returns jsonb language plpgsql stable set search_path to 'public' as $$
declare m public.tempers; k text; lo numeric; hi numeric; x numeric; tier int := public.level_tier(greatest(1, t.min_level));
begin
  select * into m from public.tempers where id = p_temper;
  if m.id is null or m.family is distinct from public.temper_family(t) then return '{}'::jsonb; end if;
  if t.slot = 'weapon' then
    k := m.w_key; lo := m.w_lo; hi := m.w_hi; x := case when (select w.hands from public.weapon_types w where w.id = t.wtype) = 2 then 1 else 0.6 end;
  elsif t.slot = 'shield' and m.s_key is not null then k := m.s_key; lo := m.s_lo; hi := m.s_hi; x := 1;
  else
    k := m.a_key; lo := m.a_lo; hi := m.a_hi; x := case when t.slot in ('chest', 'legs', 'shield') then 1 else 0.5 end;
  end if;
  if k is null then return '{}'::jsonb; end if;
  return jsonb_build_object(k, round((lo + (hi - lo) * (tier - 1) / 9.0) * x, 4));
end $$;
revoke all on function public.temper_family(public.item_templates), public.temper_units(public.item_templates), public.temper_fee(public.item_templates),
  public.temper_line(text, public.item_templates) from public, anon, authenticated;

/** Writes the temper of a piece into its bonuses (and takes the old one out), the way rune_sync() does with runes. */
create or replace function public.temper_sync(p_inv bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare i public.inventory; t public.item_templates; b jsonb; nb jsonb; k text; v numeric;
begin
  select * into i from public.inventory where id = p_inv for update;
  if i.id is null then return; end if;
  select * into t from public.item_templates where id = i.item_id;
  b := case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end;
  for k, v in select key, value::numeric from jsonb_each_text(coalesce(i.temper_bonus, '{}'::jsonb)) loop
    if b ? k then
      if abs((b ->> k)::numeric - v) < 0.00005 then b := b - k;
      else b := b || jsonb_build_object(k, round((b ->> k)::numeric - v, 4)); end if;
    end if;
  end loop;
  nb := public.temper_line(i.temper, t);
  for k, v in select key, value::numeric from jsonb_each_text(nb) loop
    b := b || jsonb_build_object(k, round(coalesce((b ->> k)::numeric, 0) + v, 4));
  end loop;
  update public.inventory set bonus = b, temper_bonus = nullif(nb, '{}'::jsonb) where id = p_inv;
end $$;
/** Gives a piece its temper and takes the material for it. The caller has checked that there is enough. */
create or replace function public.temper_put(cid uuid, p_inv bigint, p_temper text) returns void language plpgsql security definer set search_path to 'public' as $$
declare t public.item_templates; m public.tempers;
begin
  select tp.* into t from public.inventory i join public.item_templates tp on tp.id = i.item_id where i.id = p_inv and i.character_id = cid;
  select * into m from public.tempers where id = p_temper;
  perform public.res_take(cid, p_temper, public.temper_units(t));
  update public.inventory set temper = p_temper where id = p_inv;
  perform public.temper_sync(p_inv);
  perform public.prof_gain(cid, public.temper_trade(m.family), 2 * public.level_tier(greatest(1, t.min_level)));
end $$;
/** The trade that works a family. A temper asks for the skill its own material asks for: silver is easier to work than heartstone, whatever it goes into. */
create or replace function public.temper_trade(p_family text) returns text language sql immutable set search_path to 'public' as $$
  select case p_family when 'ingot' then 'smithing' when 'plank' then 'woodworking' when 'leather' then 'leatherworking' end
$$;
/** Raises the reason why this temper cannot go into this kind of piece. */
create or replace function public.temper_check(cid uuid, p_temper text, t public.item_templates) returns public.tempers language plpgsql security definer set search_path to 'public' as $$
declare m public.tempers; f text := public.temper_family(t); lv int; need int; rn text; pn text;
begin
  select * into m from public.tempers where id = p_temper;
  if m.id is null or f is null then raise exception '% takes no temper', t.name using detail = public.err_ev('e_temper_none', jsonb_build_array(t.name)); end if;
  select name into rn from public.resources where id = m.id;
  if m.family <> f then raise exception '% cannot be tempered with %', t.name, rn using detail = public.err_ev('e_temper_other', jsonb_build_array(t.name, rn)); end if;
  need := public.prof_need(m.tier); lv := public.prof_level(cid, public.temper_trade(m.family));
  if lv < need then
    select name into pn from public.proficiencies where id = public.temper_trade(m.family);
    raise exception 'To temper with % you need % % (you have %)', rn, pn, need, lv using detail = public.err_ev('e_temper_skill', jsonb_build_array(rn, pn, need, lv));
  end if;
  return m;
end $$;
revoke all on function public.temper_sync(bigint), public.temper_put(uuid, bigint, text), public.temper_trade(text), public.temper_check(uuid, text, public.item_templates)
  from public, anon, authenticated;

/** Tempers a finished piece at one of the three gear workshops: the bench does not matter, the skill does. A piece has one temper; a new one takes the place of the old. */
create or replace function public.temper_item(p_inv bigint, p_temper text, p_station text) returns text language plpgsql security definer set search_path to 'public' as $$
declare c public.characters; i public.inventory; t public.item_templates; m public.tempers; n int; have bigint; fee int; rn text;
begin
  if p_station is null or p_station not in ('melee', 'ranged', 'arcane') then
    raise exception 'No workshop has a pattern for that' using detail = public.err_ev('e_no_workshop_has_pattern', '[]'::jsonb);
  end if;
  c := public.craft_require(p_station);
  perform public.city_gate_check(c.id);
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  select * into i from public.inventory where id = p_inv and character_id = c.id for update;
  if i.id is null then raise exception 'That item is not in your bag' using detail = public.err_ev('e_that_item_not_in', '[]'::jsonb); end if;
  select * into t from public.item_templates where id = i.item_id;
  m := public.temper_check(c.id, p_temper, t);
  if i.temper = p_temper then raise exception '% has that temper already', t.name using detail = public.err_ev('e_temper_same', jsonb_build_array(t.name)); end if;
  n := public.temper_units(t); fee := public.temper_fee(t);
  select name into rn from public.resources where id = m.id;
  select coalesce(sum(qty), 0) into have from public.character_resources where character_id = c.id and resource_id = m.id;
  if have < n then raise exception 'You need % × % (you have %)', n, rn, have using detail = public.err_ev('e_need_have', jsonb_build_array(n, rn, have)); end if;
  if c.gold < fee then raise exception 'The workshop asks % gold for the work. You have %', fee, c.gold using detail = public.err_ev('e_workshop_asks_gold_for', jsonb_build_array(fee, c.gold)); end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.characters set gold = gold - fee where id = c.id;
  perform public.temper_put(c.id, i.id, m.id);
  perform public.city_tax(c.id, fee, 'craft_tax');
  perform public.write_log(c.id, 'loot', format('You temper %s with %s: %s.', t.name, rn, m.word || ' temper'));
  return m.word;
end $$;
revoke all on function public.temper_item(bigint, text, text) from public, anon;
grant execute on function public.temper_item(bigint, text, text) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Where the natures work
-- ---------------------------------------------------------------------------------------------------------------
-- A temper is written into the bonuses of the piece, so fights, sheets, the auction house and trades see it without knowing about it. Four natures need a word of their own.
-- Honest armor and Deep wood: shares of armor and mana. Living metal: attack for every ten levels its owner has.
select pg_temp.patch('public.perk_bonus_v0195(uuid, text)', $a$'loot_pct', 'boss_pct')
              then public.gear_fx(cid, eff) else 0 end$a$, $b$'loot_pct', 'boss_pct', 'def_pct', 'mana_pct' /* v0364 temper */)
              then public.gear_fx(cid, eff) else 0 end
       + case when eff = 'atk_pct' then public.gear_fx(cid, 'living') * floor((select x.level from public.characters x where x.id = cid) / 10) else 0 end$b$);
-- Pure metal: undead and spirits. In the ring that is a Deathless.
select pg_temp.patch('public.when_battle(public.battles)', $a$  if b.group_id is null then
    c := c || 'solo'::text;$a$, $b$  if web -> 'w' ? 'undead:dmg' and exists (select 1 from public.monsters m where m.id = b.monster_id and m.kin in ('undead', 'spirit')) then c := c || 'undead'::text; end if;   /* v0364 temper */
  if b.group_id is null then
    c := c || 'solo'::text;$b$);
select pg_temp.patch('public.when_ring(public.pvp_fights, integer, integer)', $a$  if public.pvp_is_duel(p) then
    c := c || 'solo'::text;$a$, $b$  if t ->> 'class' = 'deathless' then c := c || 'undead'::text; end if;   /* v0364 temper */
  if public.pvp_is_duel(p) then
    c := c || 'solo'::text;$b$);
-- Heavy metal: a part of a crack is the chance of a whole one.
select pg_temp.patch('public.when_combo(jsonb, jsonb)', $a$if v >= 1 then pl := pl || jsonb_build_object('crack', (pl ->> 'crack')::int + v::int); end if;$a$,
  $b$if v > 0 then pl := pl || jsonb_build_object('crack', (pl ->> 'crack')::int + floor(v)::int + (v > floor(v) and public.rnd() < v - floor(v))::int); end if;   /* v0364 temper */$b$);
alter function public.when_combo(jsonb, jsonb) volatile;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. A temper while the piece is made
-- ---------------------------------------------------------------------------------------------------------------
-- Every piece that comes out gets it and uses its material; a piece that fails uses none.
select pg_temp.patch('public.craft_untaxed(text, integer)', $a$  cm numeric := 1; gold1 bigint;$a$, $b$  tmp text := nullif(current_setting('tv.temper', true), ''); tu int := 0; tpl public.item_templates;   /* v0364 temper */
  cm numeric := 1; gold1 bigint;$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)', $a$  gold1 := ceil(r.gold * cm * (1 - fee))::bigint;$a$, $b$  if tmp is not null then   /* v0364 temper */
    select * into tpl from public.item_templates where id = r.out_id and r.out_kind = 'item';
    if tpl.id is null then raise exception '% takes no temper', r.name using detail = public.err_ev('e_temper_none', jsonb_build_array(r.name)); end if;
    perform public.temper_check(c.id, tmp, tpl);
    tu := public.temper_units(tpl);
    v := tu + ceil(coalesce((r.inputs ->> tmp)::int, 0) * cm)::int;
    select coalesce(sum(qty), 0) into have from public.character_resources where character_id = c.id and resource_id = tmp;
    if have < v * n then
      raise exception 'You need % × % (you have %)', v * n, (select name from public.resources where id = tmp), have using detail = public.err_ev('e_need_have', jsonb_build_array(v * n, (select name from public.resources where id = tmp), have));
    end if;
  end if;
  gold1 := ceil(r.gold * cm * (1 - fee))::bigint;$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)', $a$then up := up + 1; end if;
      end if;
      units := units + 1;$a$, $b$then up := up + 1; end if;
      end if;
      if tmp is not null then perform public.temper_put(c.id, inv_id, tmp); end if;   /* v0364 temper */
      units := units + 1;$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)', $a$'prof', r.prof, 'aim', aim, 'up', up)$a$, $b$'prof', r.prof, 'aim', aim, 'up', up, 'temper', tmp /* v0364 */)$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)', $a$      || case when exc > 0 then format(' Exceptional: %s.', exc) else '' end$a$,
  $b$      || case when tmp is not null and ok > 0 then format(' %s.', (select x.word from public.tempers x where x.id = tmp) || ' temper') else '' end   /* v0364 */
      || case when exc > 0 then format(' Exceptional: %s.', exc) else '' end$b$);
select pg_temp.patch('public.craft_finish(uuid, boolean)', $a$      perform set_config('tv.craft_aim', coalesce(j ->> 'aim', ''), true);   -- v0162$a$,
  $b$      perform set_config('tv.craft_aim', coalesce(j ->> 'aim', ''), true);   -- v0162
      perform set_config('tv.temper', coalesce(j ->> 'temper', ''), true);   -- v0364$b$);
select pg_temp.patch('public.craft_finish(uuid, boolean)', $a$      perform set_config('tv.craft_aim', '', true);
$a$, $b$      perform set_config('tv.craft_aim', '', true); perform set_config('tv.temper', '', true);
$b$);

-- craft_start gets a fourth word. The three-word calls of older pages find it too.
drop function if exists public.craft_start(text, integer, text);
create or replace function public.craft_start(p_recipe text, p_times integer default 1, p_aim text default null, p_temper text default null) returns integer
 language plpgsql security definer set search_path to 'public' as $$
declare cid uuid := (select id from public.my_character()); res integer; tmp text := nullif(p_temper, '');
begin
  perform set_config('tv.temper', coalesce(tmp, ''), true);
  res := public.craft_start_v0206(p_recipe, p_times, p_aim);
  perform set_config('tv.temper', '', true);
  if tmp is not null then
    update public.characters set craft_job = craft_job || jsonb_build_object('temper', tmp) where id = cid and action = 'craft';
  end if;
  -- v0342: craft_finish counts the work, when it is done
  perform public.quest_state_check(cid);
  return res;
end $$;
revoke all on function public.craft_start(text, integer, text, text) from public, anon;
grant execute on function public.craft_start(text, integer, text, text) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. What a tempered piece is called, shows and leaves
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.temper_word(p_temper text) returns text language sql immutable set search_path to 'public' as $$
  select (array['Lively', 'Honest', 'Pure', 'Heavy', 'True', 'Angry', 'Barbed', 'Hungry', 'Swift', 'Living'])[substr(p_temper, 7)::int] where p_temper like 'ingot\_%'
  union all select (array['Light', 'Stout', 'Springy', 'Patient', 'Stubborn', 'Warm', 'Wild', 'Pale', 'Deep', 'Kind'])[substr(p_temper, 7)::int] where p_temper like 'plank\_%'
  union all select (array['Patched', 'Nimble', 'Weathered', 'Padded', 'Scaly', 'Hot', 'Bristly', 'Sated', 'Towering', 'Faithful'])[substr(p_temper, 9)::int] where p_temper like 'leather\_%'
$$;
revoke all on function public.temper_word(text) from public, anon, authenticated;
create or replace function public.inv_name(i public.inventory, t public.item_templates) returns text language sql immutable as $$
  select concat_ws(' ', case when i.enchanted then 'Thornblessed' end,
                   case when i.quality <> 'normal' then initcap(i.quality) end, case when i.temper is not null then public.temper_word(i.temper) end /* v0364 */, t.name,
                   case when i.upgrade > 0 then '+' || i.upgrade end)
$$;
select pg_temp.patch(f, $a$'bonus', i.bonus,$a$, $b$'temper', i.temper, 'temper_bonus', i.temper_bonus, 'bonus', i.bonus,$b$)
  from unnest(array['public.get_my_state_core()', 'public.admin_hero(uuid)', 'public.auction_entry(public.auction_listings)', 'public.trade_item_json(public.inventory)']::regprocedure[]) f;
-- The Junk Dealer pays for the piece, not for its temper, and an enchantment next to a temper keeps the fourth decimal of both.
select pg_temp.patch('public.inv_value(public.inventory, public.item_templates)', $a$from jsonb_object_keys(i.bonus)))$a$,
  $b$from jsonb_object_keys(i.bonus) k where i.temper_bonus is null or i.temper_bonus -> k is distinct from i.bonus -> k))   /* v0364 temper */$b$);
select pg_temp.patch('public.ench_apply(bigint, jsonb)', $a$round((b ->> k)::numeric - v, 3)$a$, $b$round((b ->> k)::numeric - v, 4 /* v0364 */)$b$);
select pg_temp.patch('public.ench_apply(bigint, jsonb)', $a$round(coalesce((b ->> k)::numeric, 0) + v, 3)$a$, $b$round(coalesce((b ->> k)::numeric, 0) + v, 4 /* v0364 */)$b$);
-- Taking a tempered piece apart gives half of the temper's material back, and Auto-Dismantle leaves it alone.
select pg_temp.patch('public.dismantle_yield(public.inventory, public.item_templates)', $a$  if rr >= 4 then out := public.res_add(out, 'cutgem_' || tier, rr - 3); end if;$a$,
  $b$  if rr >= 4 then out := public.res_add(out, 'cutgem_' || tier, rr - 3); end if;
  if i.temper is not null and public.temper_units(t) >= 2 then out := public.res_add(out, i.temper, public.temper_units(t) / 2); end if;   /* v0364 temper */$b$);
select pg_temp.patch('public.auto_salvage_check(uuid, public.inventory, jsonb)', $a$  if k ->> 'min_rarity' is not null$a$,
  $b$  if i.temper is not null then return jsonb_build_object('keep', 'tempered'); end if;   /* v0364 */
  if k ->> 'min_rarity' is not null$b$);
insert into public.play_rules (fn, kind) values ('temper_item', 'act') on conflict (fn) do nothing;

notify pgrst, 'reload schema';
