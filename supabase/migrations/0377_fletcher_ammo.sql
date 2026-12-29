-- v0.44.2: the Fletcher sells the whole of ranged fighting, and ammunition has one storage.
--
-- * The Fletcher sells bolts and shot beside the arrows, each at the price of the arrow of its level.
-- * The Fletcher sells quivers, bolt pouches and shot bags up to level 70, marked up as the Fletcher's weapons of that
--   level are. The three highest tiers stay made by hand, like all gear.
-- * A hero wears one storage at a time, in the one place 'holder' (before: holder_arrow, holder_bolt, holder_shot).
--   Who wears more than one keeps that of the weapon in hand, else the roomiest; the rest go to the bag.
--   No storage and no ammunition is lost.
--
-- It runs in one transaction and may be run again.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. One place for a storage (first, because it locks the table)
-- ------------------------------------------------------------------------------------------------
do $$
declare n int := 0;
begin
  loop
    begin
      lock table public.inventory in access exclusive mode nowait;
      exit;
    exception when lock_not_available then
      n := n + 1;
      if n > 300 then raise exception 'The game was busy all the time. Nothing was changed: try again in a quieter moment'; end if;
      perform pg_sleep(0.1);
    end;
  end loop;
end $$;
alter table public.inventory drop constraint if exists inventory_equip_slot_check;

with worn as (
  select i.id, row_number() over (partition by i.character_id order by (t.ammo_kind is not distinct from w.kind) desc, t.holds desc, t.ammo_kind) as r
    from public.inventory i
    join public.item_templates t on t.id = i.item_id
    left join lateral (select wt.ammo_kind as kind from public.inventory h join public.item_templates ht on ht.id = h.item_id
                        join public.weapon_types wt on wt.id = ht.wtype
                        where h.character_id = i.character_id and h.equip_slot in ('hand1', 'hand2') and wt.ammo_kind is not null
                        order by h.equip_slot limit 1) w on true
   where i.equip_slot like 'holder\_%'
)
update public.inventory i set equip_slot = null from worn w where w.id = i.id and w.r > 1;
update public.inventory set equip_slot = 'holder' where equip_slot like 'holder\_%';

alter table public.inventory add constraint inventory_equip_slot_check check (equip_slot in ('head', 'shoulders', 'chest', 'hands', 'legs',
  'feet', 'ring1', 'ring2', 'necklace', 'artifact', 'hand1', 'hand2', 'backpack', 'belt', 'mount', 'tool_pick', 'tool_axe', 'tool_sickle',
  'tool_skinknife', 'tool_hammer', 'tool_saw', 'tool_knife', 'tool_needle', 'tool_mortar', 'tool_chisel', 'tool_rod', 'tool_fishrod',
  'tool_cookpot', 'camp_bedroll', 'camp_tent', 'camp_spit', 'camp_cauldron', 'camp_oven', 'camp_wards', 'camp_hearth', 'holder'));

create or replace function public.ammo_holds(cid uuid, p_kind text) returns int language sql stable security definer set search_path = public as $$
  select coalesce((select t.holds from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equip_slot = 'holder' and t.ammo_kind = p_kind and t.holds is not null limit 1), 500)
$$;
-- The bonus of the worn storage, if it is of the kind that is shot.
create or replace function public.holder_perk(cid uuid, p_loaded text, p_kind text) returns numeric language sql stable security definer set search_path = public as $$
  select case when p_loaded = p_kind then coalesce((select t.perk from public.inventory i join public.item_templates t on t.id = i.item_id
                    where i.character_id = cid and i.equip_slot = 'holder' and t.ammo_kind = p_kind limit 1), 0) else 0 end
$$;
revoke all on function public.ammo_holds(uuid, text), public.holder_perk(uuid, text, text) from public, anon, authenticated;

-- Worn like any piece with one place: what was there goes back to the bag.
select pg_temp.patch('public.equip_item_v0110(bigint, text)',
  'places := case when t.slot = ''holder'' then array[''holder_'' || t.ammo_kind] else public.equip_slots_for(t.slot) end;   /* v0441 */',
  'places := public.equip_slots_for(t.slot);');
select pg_temp.patch('public.inventory_equip_sync()',
  'select case when t.slot = ''holder'' then array[''holder_'' || t.ammo_kind] else public.equip_slots_for(t.slot) end into places',
  'select public.equip_slots_for(t.slot) into places');

-- A new Artificer without a bolt pouch gets one, worn if the place is free.
select pg_temp.patch('public.initiate_class(uuid, text)',
  'if cls = ''artificer'' and not exists (select 1 from public.inventory where character_id = cid and equip_slot = ''holder_bolt'') then',
  'if cls = ''artificer'' and not exists (select 1 from public.inventory i join public.item_templates h on h.id = i.item_id where i.character_id = cid and h.slot = ''holder'' and h.ammo_kind = ''bolt'') then   /* v0442 */');
select pg_temp.patch('public.initiate_class(uuid, text)',
  'values (cid, ''boltpouch_1'', true);   /* v0441 */',
  'values (cid, ''boltpouch_1'', not exists (select 1 from public.inventory where character_id = cid and equip_slot = ''holder''));   /* v0442 */');

-- ------------------------------------------------------------------------------------------------
-- 2. The Fletcher's shelves
-- ------------------------------------------------------------------------------------------------
insert into public.shop_stock (npc, item_id, price, sort)
select s.npc, replace(s.item_id, 'arrows_', k.pre), s.price, s.sort + k.o
  from public.shop_stock s cross join (values ('bolts_', 1), ('shot_', 2)) k(pre, o)
 where s.item_id like 'arrows\_%' and exists (select 1 from public.item_templates t where t.id = replace(s.item_id, 'arrows_', k.pre) and t.slot = 'arrows')
on conflict (npc, item_id) do nothing;

-- The shop's crossbow of the same level says the markup; there is none above level 70.
insert into public.shop_stock (npc, item_id, price, sort)
select s.npc, h.id, round(h.value::numeric * s.price / w.value)::int, s.sort + k.o
  from public.item_templates h
  join (values ('arrow', 7), ('bolt', 8), ('shot', 9)) k(kind, o) on k.kind = h.ammo_kind
  join public.item_templates w on w.id like 'shop\_crossbow\_%' and w.min_level = h.min_level and w.base_id is null and w.shape is null
  join public.shop_stock s on s.item_id = w.id
 where h.slot = 'holder'
on conflict (npc, item_id) do nothing;

update public.city_spots set blurb = replace(blurb, 'Tamsin Reed''s bows and quivers. Arrows by the bundle, never by the piece.',
    'Tamsin Reed''s bows, guns and quivers. Arrows, bolts and shot by the bundle, never by the piece.')
 where npc = 'fletcher' and blurb like '%Arrows by the bundle, never by the piece.%';
-- ---- Ukrainian (written by npm run l10n -- 0377) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

-- Interface, patch notes and journal lines (23)
with t(k, uk, src) as (values
  ('Arrows, bolts and shot have a slot of their own and take no bag space. Bows shoot arrows, crossbows shoot bolts, and pistols, muskets and blunderbusses shoot shot: one for each hit, used up when the fight ends. The Fletcher sells them, and the Ranged Workshop makes them for less. With none left, the weapon hits for 60%.', 'Стріли, болти й кулі мають власну комірку й не займають місця в сумці. Луки стріляють стрілами, арбалети болтами, а пістолі, мушкети й мушкетони кулями: по одній штуці на влучання, витрачаються, коли бій закінчується. Їх продає Стрілороб, а в Стрілецькій майстерні зробити їх дешевше. Коли запас скінчився, зброя б’є на 60%.', 'Arrows, bolts and shot have a slot of their own and take no bag space. Bows shoot arrows, crossbows shoot bolts, and pistols, muskets and blunderbusses shoot shot: one for each hit, used up when the fight ends. The Fletcher sells them, and the Ranged Workshop makes them for less. With none left, the weapon hits for 60%.'),
  ('You carry up to 500 of each kind. You can wear one storage at a time: a quiver, a bolt pouch or a shot bag. It raises the limit of its kind and helps while you shoot it. The Fletcher sells them, the Ranged Workshop makes them with Leatherworking, and players can sell them to each other.', 'Кожного виду можна нести до 500 штук. Носити можна лише одне сховище за раз: сагайдак, підсумок для болтів або сумку для куль. Воно збільшує межу свого виду й допомагає, поки ти ним стріляєш. Їх продає Стрілороб, їх роблять у Стрілецькій майстерні (Шкіряна справа), а гравці можуть продавати їх одне одному.', 'You carry up to 500 of each kind. You can wear one storage at a time: a quiver, a bolt pouch or a shot bag. It raises the limit of its kind and helps while you shoot it. The Fletcher sells them, the Ranged Workshop makes them with Leatherworking, and players can sell them to each other.'),
  ('No storage worn', 'Сховище не вдягнене', 'No storage worn'),
  ('You carry up to {0} of each kind.', 'Кожного виду можна нести до {0}.', 'You carry up to {0} of each kind.'),
  ('Nothing in your bag fits here. The Fletcher sells them, the Ranged Workshop makes them with Leatherworking, and other players sell them too.', 'У сумці немає нічого, що сюди пасує. Їх продає Стрілороб, їх роблять у Стрілецькій майстерні (Шкіряна справа), а ще їх продають інші гравці.', 'Nothing in your bag fits here. The Fletcher sells them, the Ranged Workshop makes them with Leatherworking, and other players sell them too.'),
  ('You have no ammunition for it (60% damage, reach 1), or the monster stands next to you (point blank: a bow loses 10%, a musket 15%). The Fletcher sells arrows, bolts and shot, and the Ranged Workshop makes them; fall back (R) to open the distance.', 'Для неї немає боєприпасів (60% шкоди, досяжність 1) або монстр стоїть упритул (постріл упритул: лук втрачає 10%, мушкет 15%). Стріли, болти й кулі продає Стрілороб, а ще їх роблять у Стрілецькій майстерні; відступи (R), щоб збільшити відстань.', 'You have no ammunition for it (60% damage, reach 1), or the monster stands next to you (point blank: a bow loses 10%, a musket 15%). The Fletcher sells arrows, bolts and shot, and the Ranged Workshop makes them; fall back (R) to open the distance.'),
  ('Consumables live in the pouch, arrows, bolts and shot in the ammunition slot; none of it takes bag slots. The belt limits how many consumables you use per fight and carry.', 'Витратні речі лежать у торбинці, а стріли, болти й кулі в комірці боєприпасів; ніщо з цього не займає місця в сумці. Пояс обмежує, скільки витратних речей ти носиш і використовуєш за бій.', 'Consumables live in the pouch, arrows, bolts and shot in the ammunition slot; none of it takes bag slots. The belt limits how many consumables you use per fight and carry.'),
  ('<strong>Ammunition</strong> has a slot of its own on the Hero tab, so it never takes bag space. Bows shoot <strong>arrows</strong>, crossbows <strong>bolts</strong>, pistols, muskets and blunderbusses <strong>shot</strong>. The Fletcher sells all three, and the Ranged Workshop makes them for less: arrows and bolts with Woodworking, shot with Smithing. Ammunition can''t be traded between players. Pick which to shoot, or let the game use your strongest. Each hit uses one; the fight screen shows how many are left. The attack of the ammunition adds to the weapon, and a better made weapon gets more out of it. With none left the weapon hits for 60%.', '<strong>Боєприпаси</strong> мають власну комірку на вкладці «Герой», тож ніколи не займають місця в сумці. Луки стріляють <strong>стрілами</strong>, арбалети <strong>болтами</strong>, пістолі, мушкети й мушкетони <strong>кулями</strong>. Стрілороб продає всі три види, а в Стрілецькій майстерні зробити їх дешевше: стріли й болти Обробкою деревини, кулі Ковальством. Боєприпасами гравці обмінюватися не можуть. Обери, чим стріляти, або хай гра бере найсильніші. Кожне влучання витрачає одну штуку; на екрані бою видно, скільки лишилося. Атака боєприпасів додається до зброї, і що краще зроблена зброя, то більше вона з них бере. Коли запас скінчився, зброя б’є на 60%.', '<strong>Ammunition</strong> has a slot of its own on the Hero tab, so it never takes bag space. Bows shoot <strong>arrows</strong>, crossbows <strong>bolts</strong>, pistols, muskets and blunderbusses <strong>shot</strong>. The Fletcher sells all three, and the Ranged Workshop makes them for less: arrows and bolts with Woodworking, shot with Smithing. Ammunition can''t be traded between players. Pick which to shoot, or let the game use your strongest. Each hit uses one; the fight screen shows how many are left. The attack of the ammunition adds to the weapon, and a better made weapon gets more out of it. With none left the weapon hits for 60%.'),
  ('<strong>Quivers, bolt pouches and shot bags</strong>: with none of them you carry up to 500 arrows, 500 bolts and 500 shot, counted apart. A quiver (arrows), a bolt pouch (bolts) and a shot bag (shot) raise that to between 1,000 and 10,000, by tier. Each also helps while you shoot its kind: a quiver adds critical chance, a bolt pouch ignores more armor, a shot bag stuns more often. You wear one of them at a time. The Fletcher sells those up to level 70; all 18 tiers are made at the Ranged Workshop with Leatherworking, and other players sell them. You can buy or make more while you carry less than the limit, so the last bundle may go a little over. Ammunition you own is never taken away.', '<strong>Сагайдаки, підсумки для болтів і сумки для куль</strong>: без них ти несеш до 500 стріл, 500 болтів і 500 куль, кожен вид окремо. Сагайдак (стріли), підсумок (болти) й сумка (кулі) збільшують це до 1000–10 000, залежно від рангу. Кожен ще й допомагає, поки ти стріляєш тим, що в ньому: сагайдак додає шансу крита, підсумок дає ігнорувати більше броні, сумка частіше приголомшує. Носити можна лише одне з них за раз. До 70-го рівня їх продає Стрілороб; усі 18 рангів роблять у Стрілецькій майстерні (Шкіряна справа), а ще їх продають інші гравці. Купувати чи робити боєприпаси можна, поки їх у тебе менше за межу, тож останній пучок може трохи її перевищити. Те, що вже твоє, ніколи не забирають.', '<strong>Quivers, bolt pouches and shot bags</strong>: with none of them you carry up to 500 arrows, 500 bolts and 500 shot, counted apart. A quiver (arrows), a bolt pouch (bolts) and a shot bag (shot) raise that to between 1,000 and 10,000, by tier. Each also helps while you shoot its kind: a quiver adds critical chance, a bolt pouch ignores more armor, a shot bag stuns more often. You wear one of them at a time. The Fletcher sells those up to level 70; all 18 tiers are made at the Ranged Workshop with Leatherworking, and other players sell them. You can buy or make more while you carry less than the limit, so the last bundle may go a little over. Ammunition you own is never taken away.'),
  ('The <strong>Shops</strong> district of every city has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents too), Armorer (with the class headgear), Fletcher (bows, crossbows, guns, ammunition and its storages) and the Curio shop (wands, staves, grimoires, totems, lutes, quills and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.', 'Квартал <strong>крамниць</strong> кожного міста має чотири ятки зі спорядженням: Зброяр (також коси, ланцюгові леза, мечі клятви, двоклинки, списи зі стягом, годинникові стрілки, заступи й тризуби), Бронник (із класовими головними уборами), Лучник (луки, арбалети, вогнепальна зброя, боєприпаси та сховища для них) та Крамниця дивовиж (жезли, посохи, гримуари, тотеми, лютні, пера й колоди карт), а ще Інструментар з інструментами. Їхнє спорядження просте; найкращі речі випадають із монстрів.', 'The <strong>Shops</strong> district of every city has four gear stalls: Weaponsmith (scythes, chain blades, vowblades, twinblades, banner spears, clock hands, grave spades and tridents too), Armorer (with the class headgear), Fletcher (bows, crossbows, guns, ammunition and its storages) and the Curio shop (wands, staves, grimoires, totems, lutes, quills and decks of cards), plus the Toolmaker for tools. Their gear is plain; the best pieces come from monsters.'),
  ('Quivers', 'Сагайдаки', 'Quivers'),
  ('Bolt pouches', 'Підсумки для болтів', 'Bolt pouches'),
  ('Shot bags', 'Сумки для куль', 'Shot bags'),
  ('{0} bolts to your ammunition slot', 'Болтів у комірку боєприпасів: {0}', '{0} bolts to your ammunition slot'),
  ('{0} shot to your ammunition slot', 'Куль у комірку боєприпасів: {0}', '{0} shot to your ammunition slot'),
  ('Bows, crossbows and guns, with arrows, bolts and shot by the bundle and something to carry them in. A bow without arrows is a stick with opinions.', 'Луки, арбалети й вогнепальна зброя, стріли, болти й кулі пучками, і є в чому їх носити. Лук без стріл це палиця з власною думкою.', 'Bows, crossbows and guns, with arrows, bolts and shot by the bundle and something to carry them in. A bow without arrows is a stick with opinions.'),
  ('The Fletcher of any city sells bolts by the bundle, and the Ranged Workshop makes them (Woodworking).', 'Стрілороб у будь-якому місті продає болти пучками, а ще їх роблять у Стрілецькій майстерні (Обробка деревини).', 'The Fletcher of any city sells bolts by the bundle, and the Ranged Workshop makes them (Woodworking).'),
  ('The Fletcher of any city sells shot by the bundle, and the Ranged Workshop makes it (Smithing).', 'Стрілороб у будь-якому місті продає кулі пучками, а ще їх роблять у Стрілецькій майстерні (Ковальство).', 'The Fletcher of any city sells shot by the bundle, and the Ranged Workshop makes it (Smithing).'),
  ('The Fletcher Stocks Up', 'У Стрілороба поповнення', 'The Fletcher Stocks Up'),
  ('The Fletcher of every city now sells bolts and shot, at the same prices as arrows. Making them at the Ranged Workshop still costs less.', 'Стрілороб у кожному місті тепер продає болти й кулі за тими самими цінами, що й стріли. Робити їх у Стрілецькій майстерні все одно дешевше.', 'The Fletcher of every city now sells bolts and shot, at the same prices as arrows. Making them at the Ranged Workshop still costs less.'),
  ('The Fletcher also sells quivers, bolt pouches and shot bags up to level 70. The three highest tiers are still only made by hand.', 'Стрілороб також продає сагайдаки, підсумки для болтів і сумки для куль до 70-го рівня. Три найвищі ранги, як і раніше, можна лише виготовити.', 'The Fletcher also sells quivers, bolt pouches and shot bags up to level 70. The three highest tiers are still only made by hand.'),
  ('You now wear one ammunition storage at a time: a quiver, a bolt pouch or a shot bag. It raises the limit of its own kind; without it a kind holds 500.', 'Тепер за раз носиш одне сховище боєприпасів: сагайдак, підсумок для болтів або сумку для куль. Воно збільшує межу свого виду; без нього кожного виду вміщається 500.', 'You now wear one ammunition storage at a time: a quiver, a bolt pouch or a shot bag. It raises the limit of its own kind; without it a kind holds 500.'),
  ('If you wore more than one, you keep the one that fits your weapon and the others are in your bag. No ammunition is lost.', 'Якщо на тобі було кілька, лишилося те, що пасує до твоєї зброї, а решта лежить у сумці. Боєприпаси не зникають.', 'If you wore more than one, you keep the one that fits your weapon and the others are in your bag. No ammunition is lost.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0377 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (1)
with t(k, uk, src) as (values
  ('Tamsin Reed''s bows, guns and quivers. Arrows, bolts and shot by the bundle, never by the piece.', 'Луки, вогнепальна зброя й сагайдаки Тамсін Рід. Стріли, болти й кулі пучками, ніколи поштучно.', 'Tamsin Reed''s bows, guns and quivers. Arrows, bolts and shot by the bundle, never by the piece.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, '0377 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
