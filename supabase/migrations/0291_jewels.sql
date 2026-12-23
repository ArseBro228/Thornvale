-- "Rings, necklaces and artifacts": jewelry is made like weapons and armor now (Arsen, 2026-12-23: "come up with a system like this for everything"): its stone says how strong it is
-- (the tier), its shape gives something and takes something (a Quartz Bear Ring, a Birch Motanka Doll), a second stone says what it is like (a temper out of cut gems), and it can hold a
-- heart. Everything goes through the functions of tempers (0273), hearts (0285) and shapes (0289). Re-runnable. How it works: docs/DEVELOPMENT.md, "Jewelry".

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The shapes. A family for every pattern: craft_might_1 to craft_might_18 are the Bands of Might.
-- ---------------------------------------------------------------------------------------------------------------
-- >>> shapes (written by scripts/shapes/gen.mjs)
insert into public.shape_words (mat, tier, word) values
  ('gem', 1, 'Quartz'), ('gem', 2, 'Amber'), ('gem', 3, 'Jade'), ('gem', 4, 'Garnet'), ('gem', 5, 'Sapphire'), ('gem', 6, 'Moonstone'), ('gem', 7, 'Briar Diamond'), ('gem', 8, 'Ice Topaz'), ('gem', 9, 'Abyssal Opal'), ('gem', 10, 'Tanzanite'), ('gem', 11, 'Stormheart Ruby'), ('gem', 12, 'Sunstone'), ('gem', 13, 'Heartstone'), ('gem', 14, 'Royal Amethyst'), ('gem', 15, 'Black Diamond'), ('gem', 16, 'Leviathan Pearl'), ('gem', 17, 'Eclipse Stone'), ('gem', 18, 'Worldshard'),
  ('carved', 1, 'Birch'), ('carved', 2, 'Oak'), ('carved', 3, 'Ash'), ('carved', 4, 'Yew'), ('carved', 5, 'Ironwood'), ('carved', 6, 'Emberpine'), ('carved', 7, 'Elderthorn'), ('carved', 8, 'Silverfir'), ('carved', 9, 'Ghostbark'), ('carved', 10, 'Moonwillow'), ('carved', 11, 'Skyroot'), ('carved', 12, 'Sunoak'), ('carved', 13, 'Heartwood'), ('carved', 14, 'Royal Cedar'), ('carved', 15, 'Worldthorn'), ('carved', 16, 'Bonewood'), ('carved', 17, 'Lanternwood'), ('carved', 18, 'Lastwood')
on conflict (mat, tier) do update set word = excluded.word;
insert into public.shapes (id, family, no, name, mat, need, k, speed, mods) values
  ('signet', 'might', 1, 'Signet', 'gem', 5, 0.8, 0, '{"tenacity":0.04}'),
  ('bearring', 'might', 2, 'Bear Ring', 'gem', 15, 0.8, 0, '{"hp_pct":0.018}'),
  ('spikedring', 'might', 3, 'Spiked Ring', 'gem', 25, 0.8, 0, '{"crit_dmg":0.035}'),
  ('twistedring', 'might', 4, 'Twisted Ring', 'gem', 40, 0.8, 0, '{"broke:dmg":0.045}'),
  ('featherring', 'swift', 1, 'Feather Ring', 'gem', 5, 0.8, 0.03, '{}'),
  ('serpentring', 'swift', 2, 'Serpent Ring', 'gem', 15, 0.8, 0, '{"dodge":0.028}'),
  ('archerring', 'swift', 3, 'Archer''s Ring', 'gem', 25, 0.8, 0, '{"acc":0.035}'),
  ('catseye', 'swift', 4, 'Cat''s-Eye Ring', 'gem', 40, 0.8, 0, '{"crit":0.026}'),
  ('runering', 'sage', 1, 'Rune Ring', 'gem', 5, 0.8, 0, '{"mregen":0.003}'),
  ('starring', 'sage', 2, 'Star Ring', 'gem', 15, 0.8, 0, '{"mana_pct":0.05}'),
  ('eyering', 'sage', 3, 'All-Seeing Ring', 'gem', 25, 0.8, 0, '{"spen":0.03}'),
  ('haloring', 'sage', 4, 'Halo Ring', 'gem', 40, 0.8, 0, '{"heal_pow":0.04}'),
  ('clawnecklace', 'fang', 1, 'Claw Necklace', 'gem', 5, 0.8, 0, '{"crit":0.015}'),
  ('torc', 'fang', 2, 'War Torc', 'gem', 15, 0.8, 0, '{"first_strike":0.05}'),
  ('skullpendant', 'fang', 3, 'Skull Pendant', 'gem', 25, 0.8, 0, '{"lo:dmg":0.04}'),
  ('tuskcollar', 'fang', 4, 'Tusk Collar', 'gem', 40, 0.8, 0, '{"hurt:dmg":0.035}'),
  ('locket', 'ward', 1, 'Locket', 'gem', 5, 0.8, 0, '{"hp_pct":0.029}'),
  ('beadnecklace', 'ward', 2, 'Bead Necklace', 'gem', 15, 0.8, 0, '{"tenacity":0.065}'),
  ('gorget', 'ward', 3, 'Gorget', 'gem', 25, 0.8, 0, '{"first:taken":-0.055}'),
  ('shieldamulet', 'ward', 4, 'Shield Amulet', 'gem', 40, 0.8, 0, '{"block":0.024}'),
  ('moonpendant', 'focus', 1, 'Moon Pendant', 'gem', 5, 0.8, 0, '{"mana_pct":0.04}'),
  ('prayerbeads', 'focus', 2, 'Prayer Beads', 'gem', 15, 0.8, 0, '{"heal_pow":0.035}'),
  ('teardrop', 'focus', 3, 'Teardrop Pendant', 'gem', 25, 0.8, 0, '{"spen":0.025}'),
  ('keypendant', 'focus', 4, 'Key Pendant', 'gem', 40, 0.8, 0, '{"crit":0.017}'),
  ('motanka', 'idol', 1, 'Motanka Doll', 'carved', 5, 0.8, 0, '{"hp_pct":0.025}'),
  ('turtleidol', 'idol', 2, 'Turtle Idol', 'carved', 15, 0.8, 0, '{"first:taken":-0.05}'),
  ('warhorn', 'idol', 3, 'War Horn', 'carved', 25, 0.8, 0, '{"ally_dmg":0.04}'),
  ('hedgehog', 'idol', 4, 'Hedgehog Idol', 'carved', 40, 0.8, 0, '{"thorns":0.017}'),
  ('housespirit', 'idol', 5, 'Hearth Spirit', 'carved', 55, 0.8, 0, '{"gold_pct":0.07}'),
  ('compass', 'lens', 1, 'Compass', 'gem', 5, 0.8, 0, '{"acc":0.03}'),
  ('hourglass', 'lens', 2, 'Hourglass', 'gem', 15, 0.8, 0.025, '{}'),
  ('musicbox', 'lens', 3, 'Music Box', 'gem', 25, 0.8, 0, '{"heal_pow":0.045}'),
  ('crystalball', 'lens', 4, 'Crystal Ball', 'gem', 40, 0.8, 0, '{"spen":0.03}'),
  ('lantern', 'lens', 5, 'Lantern', 'gem', 55, 0.8, 0, '{"mregen":0.003}')
on conflict (id) do update set family = excluded.family, no = excluded.no, name = excluded.name, mat = excluded.mat, need = excluded.need, k = excluded.k, speed = excluded.speed, mods = excluded.mods;
-- <<< shapes
select pg_temp.patch('public.shape_family(item_templates)', $a$then t.armor_type || '_' || t.slot end$a$,
  $b$then t.armor_type || '_' || t.slot
              when t.slot in ('ring', 'necklace', 'artifact') then substring(t.id from '^craft_(might|swift|sage|fang|ward|focus|idol|lens)_\d') end$b$);
-- Jewelry has no attack: what a shape gives up are attributes and armor.
select pg_temp.patch('public.shape_numbers(item_templates, shapes)', $a$  return n;$a$, $b$  if b.slot in ('ring', 'necklace', 'artifact') then
    n.str := round(b.str * s.k)::int; n.dex := round(b.dex * s.k)::int; n.agi := round(b.agi * s.k)::int; n.intellect := round(b.intellect * s.k)::int;
    n.spirit := round(b.spirit * s.k)::int; n.vit := round(b.vit * s.k)::int; n.resolve := round(b.resolve * s.k)::int;
  end if;
  return n;$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. The second stone: a temper out of cut gems, for rings, necklaces and artifacts, found ones too
-- ---------------------------------------------------------------------------------------------------------------
do $$ begin
  if not exists (select 1 from pg_constraint where conrelid = 'public.tempers'::regclass and conname = 'tempers_family_check' and pg_get_constraintdef(oid) ~ '''cutgem''') then
    alter table public.tempers drop constraint tempers_family_check;
    alter table public.tempers add constraint tempers_family_check check (family in ('ingot', 'plank', 'leather', 'cloth', 'cutgem'));
  end if;
end $$;
-- One line each, as for cloth. From a piece of the first tier to one of the last (src/lib/temper.ts).
insert into public.tempers (id, family, tier, word, a_key, a_lo, a_hi)
select 'cutgem_' || v.no, 'cutgem', public.no_tier(v.no), v.word, v.k, v.lo, v.hi
  from (values
    (1, 'Clear', 'mregen', 0.0024, 0.006), (2, 'Golden', 'regen', 0.001, 0.0025), (3, 'Lucky', 'gold_pct', 0.02, 0.05), (4, 'Crimson', 'kill:heal', 0.009, 0.022), (5, 'Calm', 'mana_pct', 0.02, 0.048),
    (6, 'Dreamy', 'night:dmg', 0.024, 0.06), (7, 'Keen', 'crit', 0.008, 0.02), (11, 'Icy', 'state:dmg', 0.02, 0.05), (8, 'Bottomless', 'spen', 0.012, 0.03), (12, 'Twilit', 'double', 0.01, 0.026),
    (9, 'Stormy', 'crit_dmg', 0.024, 0.06), (13, 'Blazing', 'hi:dmg', 0.02, 0.05), (10, 'Beating', 'hp_pct', 0.016, 0.04), (14, 'Regal', 'ally_dmg', 0.018, 0.045), (15, 'Flawless', 'tenacity', 0.03, 0.075),
    (16, 'Soothing', 'heal_pow', 0.016, 0.045), (17, 'Eclipsed', 'lo:dmg', 0.03, 0.075), (18, 'Everlasting', 'late:dmg', 0.024, 0.06)) v(no, word, k, lo, hi)
on conflict (id) do nothing;
select pg_temp.patch('public.temper_word(text)', $a$where p_temper like 'cloth\_%'$a$, $b$where p_temper like 'cloth\_%'
  union all select (array['Clear', 'Golden', 'Lucky', 'Crimson', 'Calm', 'Dreamy', 'Keen', 'Bottomless', 'Stormy', 'Beating', 'Icy', 'Twilit', 'Blazing', 'Regal', 'Flawless', 'Soothing', 'Eclipsed', 'Everlasting'])[substr(p_temper, 8)::int] where p_temper like 'cutgem\_%'$b$);
select pg_temp.patch('public.temper_family(item_templates)', $a$when t.armor_type = 'robe' then 'cloth' end$a$, $b$when t.armor_type = 'robe' then 'cloth' end
    when t.slot in ('ring', 'necklace', 'artifact') then 'cutgem'$b$);
select pg_temp.patch('public.temper_trade(text)', $a$when 'cloth' then 'tailoring'$a$, $b$when 'cloth' then 'tailoring' when 'cutgem' then 'gemcutting'$b$);
-- Stones are dear: a piece of jewelry takes one for every two tiers' worth. A hero wears four such pieces, so a ring gets less than half of what a chest would, the others a little more.
select pg_temp.patch('public.temper_units(item_templates)', $a$then 2 else 1 end)::int$a$, $b$then 2 when t.slot in ('ring', 'necklace', 'artifact') then 0.5 else 1 end)::int$b$);
select pg_temp.patch('public.temper_line(text, item_templates)', $a$when t.slot in ('chest', 'legs', 'shield') then 1 else 0.5 end$a$, $b$when t.slot in ('chest', 'legs', 'shield') then 1 when t.slot = 'ring' then 0.4 when t.slot in ('necklace', 'artifact') then 0.6 else 0.5 end$b$);
/** "Lively temper", "Clear stone": the nature as the journal says it. */
create or replace function public.temper_noun(p_temper text) returns text language sql immutable set search_path to 'public' as $$
  select public.temper_word(p_temper) || case when p_temper like 'cutgem\_%' then ' stone' else ' temper' end
$$;
revoke all on function public.temper_noun(text) from public, anon, authenticated;
select pg_temp.patch('public.craft_untaxed(text, integer)', $a$(select x.word from public.tempers x where x.id = tmp) || ' temper'$a$, $b$public.temper_noun(tmp)$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Hearts: a ring feeds your own blows of the element, a necklace guards against it, an artifact does some of both
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.heart_line(text, item_templates)', $a$  x := case when t.slot in ('chest', 'legs', 'shield') then 1 else 0.5 end;$a$, $b$  if t.slot = 'ring' then return jsonb_build_object('dmg_' || h.element, round((0.006 + 0.009 * g) * 1.4, 4)); end if;   /* v0383 */
  if t.slot = 'necklace' then return jsonb_build_object('res_' || h.element, round((0.05 + 0.09 * g) * 0.8, 4)); end if;
  if t.slot = 'artifact' then return jsonb_build_object('res_' || h.element, round((0.05 + 0.09 * g) * 0.4, 4), 'dmg_' || h.element, round((0.006 + 0.009 * g) * 0.7, 4)); end if;
  x := case when t.slot in ('chest', 'legs', 'shield') then 1 else 0.5 end;$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The Jewelry Workshop sets stones and hearts into finished jewelry; the three gear workshops do the rest
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.temper_item(bigint, text, text)', $a$p_station not in ('melee', 'ranged', 'arcane') then$a$, $b$p_station not in ('melee', 'ranged', 'arcane', 'jewelry') then$b$);
select pg_temp.patch('public.heart_item(bigint, text, text)', $a$p_station not in ('melee', 'ranged', 'arcane') then$a$, $b$p_station not in ('melee', 'ranged', 'arcane', 'jewelry') then$b$);
select pg_temp.patch('public.temper_item(bigint, text, text)', $a$  m := public.temper_check(c.id, p_temper, t);$a$, $b$  if (p_station = 'jewelry') is distinct from (t.slot in ('ring', 'necklace', 'artifact')) then
    raise exception 'No workshop has a pattern for that' using detail = public.err_ev('e_no_workshop_has_pattern', '[]'::jsonb);
  end if;
  m := public.temper_check(c.id, p_temper, t);$b$);
select pg_temp.patch('public.heart_item(bigint, text, text)', $a$  perform public.heart_check(p_heart, t.name, t);$a$, $b$  if (p_station = 'jewelry') is distinct from (t.slot in ('ring', 'necklace', 'artifact')) then
    raise exception 'No workshop has a pattern for that' using detail = public.err_ev('e_no_workshop_has_pattern', '[]'::jsonb);
  end if;
  perform public.heart_check(p_heart, t.name, t);$b$);
select pg_temp.patch('public.temper_item(bigint, text, text)', $a$  perform public.write_log(c.id, 'loot', format('You temper %s with %s: %s.', t.name, rn, m.word || ' temper'));$a$,
  $b$  if p_station = 'jewelry' then perform public.write_log(c.id, 'loot', format('You set %s into %s: %s.', rn, t.name, public.temper_noun(m.id)));
  else perform public.write_log(c.id, 'loot', format('You temper %s with %s: %s.', t.name, rn, public.temper_noun(m.id))); end if;$b$);
select public.shapes_refresh();
-- ---- Ukrainian (written by scripts/l10n0291/gen.mjs) ----
-- Interface, patch notes and journal lines (93)
with t(k, uk, src) as (values
  ('Band of Might', 'Каблучка сили', 'Band of Might'),
  ('Band of Swiftness', 'Каблучка спритності', 'Band of Swiftness'),
  ('Band of Insight', 'Каблучка проникливості', 'Band of Insight'),
  ('Fang Pendant', 'Кулон-ікло', 'Fang Pendant'),
  ('Ward Amulet', 'Захисний амулет', 'Ward Amulet'),
  ('Focus Pendant', 'Кулон зосередження', 'Focus Pendant'),
  ('Carved Idol', 'Різьблений ідол', 'Carved Idol'),
  ('Ground Lens', 'Шліфована лінза', 'Ground Lens'),
  ('{0}% higher attributes and armor', 'на {0}% більше характеристик і броні', '{0}% higher attributes and armor'),
  ('{0}% lower attributes and armor', 'на {0}% менше характеристик і броні', '{0}% lower attributes and armor'),
  ('{0}% higher attributes', 'на {0}% більше характеристик', '{0}% higher attributes'),
  ('{0}% lower attributes', 'на {0}% менше характеристик', '{0}% lower attributes'),
  ('Clear stone', 'Прозорий камінь', 'Clear stone'),
  ('Golden stone', 'Золотистий камінь', 'Golden stone'),
  ('Lucky stone', 'Щасливий камінь', 'Lucky stone'),
  ('Crimson stone', 'Багряний камінь', 'Crimson stone'),
  ('Calm stone', 'Спокійний камінь', 'Calm stone'),
  ('Dreamy stone', 'Мрійливий камінь', 'Dreamy stone'),
  ('Keen stone', 'Гострий камінь', 'Keen stone'),
  ('Icy stone', 'Крижаний камінь', 'Icy stone'),
  ('Bottomless stone', 'Бездонний камінь', 'Bottomless stone'),
  ('Twilit stone', 'Сутінковий камінь', 'Twilit stone'),
  ('Stormy stone', 'Грозовий камінь', 'Stormy stone'),
  ('Blazing stone', 'Палючий камінь', 'Blazing stone'),
  ('Beating stone', 'Живий камінь', 'Beating stone'),
  ('Regal stone', 'Величний камінь', 'Regal stone'),
  ('Flawless stone', 'Бездоганний камінь', 'Flawless stone'),
  ('Soothing stone', 'Цілющий камінь', 'Soothing stone'),
  ('Eclipsed stone', 'Затьмарений камінь', 'Eclipsed stone'),
  ('Everlasting stone', 'Вічний камінь', 'Everlasting stone'),
  ('Quartz', 'Кварц', 'Quartz'),
  ('Amber', 'Бурштин', 'Amber'),
  ('Jade', 'Нефрит', 'Jade'),
  ('Garnet', 'Гранат', 'Garnet'),
  ('Sapphire', 'Сапфір', 'Sapphire'),
  ('Moonstone', 'Місячний камінь', 'Moonstone'),
  ('Briar Diamond', 'Терновий діамант', 'Briar Diamond'),
  ('Ice Topaz', 'Крижаний топаз', 'Ice Topaz'),
  ('Abyssal Opal', 'Безодній опал', 'Abyssal Opal'),
  ('Tanzanite', 'Танзаніт', 'Tanzanite'),
  ('Stormheart Ruby', 'Рубін грозового серця', 'Stormheart Ruby'),
  ('Sunstone', 'Сонячний камінь', 'Sunstone'),
  ('Royal Amethyst', 'Королівський аметист', 'Royal Amethyst'),
  ('Black Diamond', 'Чорний діамант', 'Black Diamond'),
  ('Leviathan Pearl', 'Перлина левіафана', 'Leviathan Pearl'),
  ('Eclipse Stone', 'Камінь затемнення', 'Eclipse Stone'),
  ('Worldshard', 'Уламок світу', 'Worldshard'),
  ('stone', 'камінь', 'stone'),
  ('Stone', 'Камінь', 'Stone'),
  ('Second stone', 'Другий камінь', 'Second stone'),
  ('Second stones', 'Другі камені', 'Second stones'),
  ('No second stone', 'Без другого каменя', 'No second stone'),
  ('no second stone', 'без другого каменя', 'no second stone'),
  ('A plain piece. One can be set into it later.', 'Проста річ. Камінь можна вставити й пізніше.', 'A plain piece. One can be set into it later.'),
  ('Without a second stone: a plain piece.', 'Без другого каменя: проста річ.', 'Without a second stone: a plain piece.'),
  ('To set {0} you need {1} {2} (you have {3})', 'Щоб вставити «{0}», треба {1} {2} (у вас {3})', 'To set {0} you need {1} {2} (you have {3})'),
  ('Every cut gem has a nature of its own, and any tier goes into any piece: old gems stay useful. What it gives grows with the tier of the piece. A ring gets two thirds of what a necklace or an artifact gets.', 'Кожен огранований камінь має власну вдачу, і будь-який ранг пасує до будь-якої речі: старі камені лишаються корисними. Що дає камінь, зростає з рангом речі. Каблучка отримує дві третини від того, що намисто чи артефакт.', 'Every cut gem has a nature of its own, and any tier goes into any piece: old gems stay useful. What it gives grows with the tier of the piece. A ring gets two thirds of what a necklace or an artifact gets.'),
  ('A piece takes 1 to 7 stones, by its tier. Only pieces that come out use them. To set a gem you need the Gemcutting its tier asks for.', 'На одну річ іде від 1 до 7 каменів, залежно від рангу. Їх витрачають лише речі, що вдалися. Щоб вставити камінь, треба Огранювання того рівня, якого вимагає ранг каменя.', 'A piece takes 1 to 7 stones, by its tier. Only pieces that come out use them. To set a gem you need the Gemcutting its tier asks for.'),
  ('A finished piece can get a second stone later, or another one: open "Stone and heart" above.', 'Готовій речі можна дати другий камінь і пізніше або замінити його: відкрийте «Камінь і серце» вгорі.', 'A finished piece can get a second stone later, or another one: open "Stone and heart" above.'),
  ('Hearts are rare finds without a tier: any of them goes into any weapon, shield, piece of armor or jewelry. A weapon with a heart strikes again with its element now and then and leaves the foe open for a combo. Armor with a heart resists the element and makes your own blows of it a little stronger. A ring does only the second, a necklace only the first, an artifact a little of both.', 'Серця — рідкісні знахідки без рангу: будь-яке можна вставити в будь-яку зброю, щит, частину броні чи прикрасу. Зброя із серцем інколи б''є ще раз своєю стихією й залишає ворога відкритим для комбо. Броня із серцем опирається стихії та трохи посилює ваші власні удари нею. Каблучка лише посилює удари, намисто лише захищає, артефакт робить потроху те й інше.', 'Hearts are rare finds without a tier: any of them goes into any weapon, shield, piece of armor or jewelry. A weapon with a heart strikes again with its element now and then and leaves the foe open for a combo. Armor with a heart resists the element and makes your own blows of it a little stronger. A ring does only the second, a necklace only the first, an artifact a little of both.'),
  ('One heart goes into one piece. A finished piece can get one later, or another one: open "Stone and heart" above.', 'В одну річ іде одне серце. Готовій речі можна дати серце й пізніше або замінити його: відкрийте «Камінь і серце» вгорі.', 'One heart goes into one piece. A finished piece can get one later, or another one: open "Stone and heart" above.'),
  ('Stone and heart', 'Камінь і серце', 'Stone and heart'),
  ('Set a second stone into it', 'Вставити другий камінь', 'Set a second stone into it'),
  ('Pick a stone', 'Оберіть камінь', 'Pick a stone'),
  ('You have no ring, necklace or artifact to set a stone or a heart into.', 'У вас немає каблучки, намиста чи артефакту, куди можна вставити камінь або серце.', 'You have no ring, necklace or artifact to set a stone or a heart into.'),
  ('You have nothing that takes a temper or a heart. Weapons, shields and armor do; jewelry has its own workshop, tools take none.', 'У вас немає нічого, що можна загартувати чи наділити серцем. Для цього годяться зброя, щити й броня. Прикраси мають власну майстерню, а інструменти нічого не приймають.', 'You have nothing that takes a temper or a heart. Weapons, shields and armor do; jewelry has its own workshop, tools take none.'),
  ('You set {0} into {1}: {2}.', 'Ви вставляєте «{0}» у річ «{1}»: {2}.', 'You set {0} into {1}: {2}.'),
  ('Rings, necklaces and artifacts', 'Каблучки, намиста й артефакти', 'Rings, necklaces and artifacts'),
  ('Necklace or artifact', 'Намисто чи артефакт', 'Necklace or artifact'),
  ('Every weapon, shield, piece of armor and jewelry from the workshops can be made in <strong>several shapes</strong>. A Steel Sword can be a Steel Sabre, a Steel Falchion or a Steel Broadsword, a Steel Helm can be a Steel Great Helm or a Steel Winged Helm, a Garnet Band of Might can be a Garnet Signet or a Garnet Bear Ring. You pick the shape in the forge window, right under the kind of piece you make.', 'Кожну зброю, щит, частину броні й прикрасу в майстернях можна зробити в <strong>кількох формах</strong>. Замість сталевого меча може вийти шабля, фальшіон або палаш зі сталі, замість сталевого шолома великий чи крилатий шолом, замість каблучки сили з гранатом печатка або каблучка-ведмідь. Форму обирають у вікні кузні, одразу під тим, що саме ви робите.', 'Every weapon, shield, piece of armor and jewelry from the workshops can be made in <strong>several shapes</strong>. A Steel Sword can be a Steel Sabre, a Steel Falchion or a Steel Broadsword, a Steel Helm can be a Steel Great Helm or a Steel Winged Helm, a Garnet Band of Might can be a Garnet Signet or a Garnet Bear Ring. You pick the shape in the forge window, right under the kind of piece you make.'),
  ('<strong>Each shape gives something and takes something.</strong> A sabre is quick but hits less hard, a broadsword the other way round. Shapes of armor give up some armor for something else, or take more armor and cost attack speed. Shapes of jewelry give up a fifth of the attributes for a line of their own. No shape is simply the best one: take the one that fits your hero.', '<strong>Кожна форма щось дає і щось забирає.</strong> Шабля швидка, але б''є слабше, палаш навпаки. Форми обладунку віддають частину броні за щось інше або дають більше броні й забирають швидкість атаки. Форми прикрас віддають п''яту частину характеристик за власну властивість. Найкращої форми немає: беріть ту, що пасує вашому герою.', '<strong>Each shape gives something and takes something.</strong> A sabre is quick but hits less hard, a broadsword the other way round. Shapes of armor give up some armor for something else, or take more armor and cost attack speed. Shapes of jewelry give up a fifth of the attributes for a line of their own. No shape is simply the best one: take the one that fits your hero.'),
  ('<strong>What takes what</strong>: metal weapons, shields and heavy armor are tempered with metal; bows, crossbows, staves, wands, totems, quarterstaves, lutes, quills and decks of cards with wood; light and medium armor and grimoires with leather; robes with cloth. A ring, a necklace or an artifact takes a <strong>second stone</strong>: a cut gem, which works just like a temper. Tools, belts and backpacks take none.', '<strong>Що чим гартують</strong>: металеву зброю, щити й важку броню — металом; луки, арбалети, посохи, палички, тотеми, бойові жердини, лютні, пера й колоди карт — деревиною; легку й середню броню та гримуари — шкірою; мантії — тканиною. Каблучка, намисто чи артефакт приймає <strong>другий камінь</strong>: огранований самоцвіт, який діє так само, як гарт. Інструменти, пояси й рюкзаки не гартуються.', '<strong>What takes what</strong>: metal weapons, shields and heavy armor are tempered with metal; bows, crossbows, staves, wands, totems, quarterstaves, lutes, quills and decks of cards with wood; light and medium armor and grimoires with leather; robes with cloth. A ring, a necklace or an artifact takes a <strong>second stone</strong>: a cut gem, which works just like a temper. Tools, belts and backpacks take none.'),
  ('<strong>When</strong>: while the piece is made, in the forge window, or later in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop. A piece from a shop or from a monster can be tempered too, and every one of the three benches takes every piece. For jewelry it is the <strong>Stone and heart</strong> tab of the Jewelry Workshop.', '<strong>Коли</strong>: поки річ робиться, у вікні кузні, або пізніше на вкладці <strong>«Гарт і серце»</strong> у майстернях зброї ближнього бою, дальнього бою й чародійства. Гартувати можна й річ із крамниці чи з монстра, і кожен із трьох верстатів бере будь-яку річ. Для прикрас це вкладка <strong>«Камінь і серце»</strong> в Ювелірній майстерні.', '<strong>When</strong>: while the piece is made, in the forge window, or later in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop. A piece from a shop or from a monster can be tempered too, and every one of the three benches takes every piece. For jewelry it is the <strong>Stone and heart</strong> tab of the Jewelry Workshop.'),
  ('<strong>Price</strong>: 2 units of the material for every tier of the piece for a weapon, a shield, chest or legs, 1 unit for the smaller pieces, half a unit (rounded up) for jewelry. While you craft it costs no extra gold and only pieces that come out use it. A finished piece also costs a fee: a tenth of what an equal amount of its own tier''s metal is worth. In your own workshop there is no fee.', '<strong>Ціна</strong>: 2 одиниці матеріалу за кожен ранг речі для зброї, щита, нагрудника чи поножів, 1 одиниця для менших речей, пів одиниці (з округленням угору) для прикрас. Під час виготовлення золота понад плату не треба, і матеріал витрачають лише речі, що вдалися. Гарт готової речі має ще й плату: десяту частину вартості такої самої кількості металу її рангу. У власній майстерні плати немає.', '<strong>Price</strong>: 2 units of the material for every tier of the piece for a weapon, a shield, chest or legs, 1 unit for the smaller pieces, half a unit (rounded up) for jewelry. While you craft it costs no extra gold and only pieces that come out use it. A finished piece also costs a fee: a tenth of what an equal amount of its own tier''s metal is worth. In your own workshop there is no fee.'),
  ('<strong>Skill</strong>: Smithing for metal, Woodworking for wood, Leatherworking for leather, Tailoring for cloth, Gemcutting for a second stone, at the level the material''s own tier asks for: 0 for Copper, 50 for Thornheart, 80 for Heartstone, 100 for Worldsteel. It teaches a little of that trade.', '<strong>Навичка</strong>: Ковальство для металу, Теслярство для деревини, Шкірництво для шкіри, Кравецтво для тканини, Огранювання для другого каменя, того рівня, якого вимагає ранг самого матеріалу: 0 для рангу «Мідь», 50 для «Тернове серце», 80 для «Серцекамінь», 100 для «Світова сталь». Гартування трохи вчить цього ремесла.', '<strong>Skill</strong>: Smithing for metal, Woodworking for wood, Leatherworking for leather, Tailoring for cloth, Gemcutting for a second stone, at the level the material''s own tier asks for: 0 for Copper, 50 for Thornheart, 80 for Heartstone, 100 for Worldsteel. It teaches a little of that trade.'),
  ('What a temper gives <strong>grows with the tier of the piece</strong>, not with its own. One-handed weapons get 60% of what two-handed ones do, small pieces of armor half of what chest and legs do, a ring two thirds of what a necklace or an artifact does.', 'Те, що дає гарт, <strong>зростає з рангом речі</strong>, а не з його власним. Одноручна зброя отримує 60% від дворучної, малі частини броні половину від нагрудника й поножів, каблучка дві третини від намиста чи артефакту.', 'What a temper gives <strong>grows with the tier of the piece</strong>, not with its own. One-handed weapons get 60% of what two-handed ones do, small pieces of armor half of what chest and legs do, a ring two thirds of what a necklace or an artifact does.'),
  ('What a two-handed weapon, a chest, a shield, a necklace or an artifact of the last tier gets. A Copper piece gets about a third of it.', 'Стільки отримує дворучна зброя, нагрудник, щит, намисто чи артефакт останнього рангу. Мідна річ отримує приблизно третину цього.', 'What a two-handed weapon, a chest, a shield, a necklace or an artifact of the last tier gets. A Copper piece gets about a third of it.'),
  ('A <strong>heart</strong> is a rare find of the lands. It has no tier: the same heart is good in a piece of level 5 and in one of level 90. One heart goes into one weapon, shield, piece of armor or jewelry and gives it an element.', '<strong>Серце</strong> — рідкісна знахідка країв. Рангу воно не має: те саме серце годиться і для речі 5 рівня, і для речі 90 рівня. Одне серце йде в одну зброю, щит, частину броні чи прикрасу й дає їй стихію.', 'A <strong>heart</strong> is a rare find of the lands. It has no tier: the same heart is good in a piece of level 5 and in one of level 90. One heart goes into one weapon, shield, piece of armor or jewelry and gives it an element.'),
  ('<strong>In a weapon:</strong> about one blow in five strikes a second time with the element, for 20% of the blow with a two-handed weapon of the first tier and 47% with one of the last (one-handed weapons 60% of that). The resistance or the weak spot of the foe counts for the second strike. If no state is open on the foe, it opens one that your next skill can cash in: see Combat, Skill combos.', '<strong>У зброї:</strong> приблизно кожен п''ятий удар б''є вдруге цією стихією: на 20% удару для дворучної зброї першого рангу й на 47% для останнього (одноручна отримує 60% від цього). Для другого удару враховується опір або слабке місце ворога. Якщо на ворогові немає відкритого стану, удар відкриває його, і ваше наступне вміння може його розрядити: див. «Бій», «Комбо вмінь».', '<strong>In a weapon:</strong> about one blow in five strikes a second time with the element, for 20% of the blow with a two-handed weapon of the first tier and 47% with one of the last (one-handed weapons 60% of that). The resistance or the weak spot of the foe counts for the second strike. If no state is open on the foe, it opens one that your next skill can cash in: see Combat, Skill combos.'),
  ('<strong>In armor or a shield:</strong> resistance to the element, 5% at the first tier and 17% at the last, and 0.6% to 1.8% more damage with your own blows of that element. Small pieces give half.', '<strong>У броні чи щиті:</strong> опір стихії, 5% на першому рангу й 17% на останньому, а також від 0,6% до 1,8% більше шкоди від ваших власних ударів цією стихією. Малі частини дають половину.', '<strong>In armor or a shield:</strong> resistance to the element, 5% at the first tier and 17% at the last, and 0.6% to 1.8% more damage with your own blows of that element. Small pieces give half.'),
  ('<strong>In jewelry:</strong> a ring makes your own blows of the element 0.8% to 2.5% stronger, a necklace gives 4% to 14% resistance to it, an artifact 2% to 7% resistance and 0.4% to 1.3% more damage.', '<strong>У прикрасах:</strong> каблучка посилює ваші власні удари цією стихією на 0,8–2,5%, намисто дає від 4% до 14% опору їй, артефакт від 2% до 7% опору й від 0,4% до 1,3% більше шкоди.', '<strong>In jewelry:</strong> a ring makes your own blows of the element 0.8% to 2.5% stronger, a necklace gives 4% to 14% resistance to it, an artifact 2% to 7% resistance and 0.4% to 1.3% more damage.'),
  ('<strong>Setting it:</strong> while you craft a piece, in the forge window, it costs nothing extra. Later you do it in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop (for jewelry <strong>Stone and heart</strong> at the Jewelry Workshop), for the same fee as a temper. It asks for no skill and teaches a little Enchanting.', '<strong>Як вставити:</strong> поки ви робите річ, у вікні кузні, це нічого не коштує. Пізніше це роблять на вкладці <strong>«Гарт і серце»</strong> у майстернях зброї ближнього бою, дальнього бою й чародійства (для прикрас на вкладці <strong>«Камінь і серце»</strong> в Ювелірній майстерні) за ту саму плату, що й гарт. Навичка не потрібна, а Зачарування трохи зростає.', '<strong>Setting it:</strong> while you craft a piece, in the forge window, it costs nothing extra. Later you do it in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop (for jewelry <strong>Stone and heart</strong> at the Jewelry Workshop), for the same fee as a temper. It asks for no skill and teaches a little Enchanting.'),
  ('<strong>Jewelry Workshop</strong> (Linnea Goldwright): rings (Might, Swiftness, Insight) and pendants (Ward, Fang, Focus) by Gemcutting, artifacts (Idol, Lens) by Enchanting. Rings and pendants take ingots and cut gems; artifacts take essence, a cut gem and planks or ingots. It also sets second stones and hearts into jewelry.', '<strong>Ювелірна майстерня</strong> (Ліннея Голдрайт): каблучки (сили, спритності, проникливості) й кулони (захисту, ікла, зосередження) робить Огранювання, артефакти (ідоли, лінзи) — Зачарування. На каблучки й кулони йдуть зливки та ограновані камені, на артефакти есенція, огранований камінь і дошки чи зливки. Тут також вставляють у прикраси другий камінь і серце.', '<strong>Jewelry Workshop</strong> (Linnea Goldwright): rings (Might, Swiftness, Insight) and pendants (Ward, Fang, Focus) by Gemcutting, artifacts (Idol, Lens) by Enchanting. Rings and pendants take ingots and cut gems; artifacts take essence, a cut gem and planks or ingots. It also sets second stones and hearts into jewelry.'),
  ('Weapons, armor and jewelry are made in the', 'Зброю, броню й прикраси роблять у', 'Weapons, armor and jewelry are made in the'),
  (': pick the piece, its shape, its body (the tier) and its temper or second stone, and see it before you make it. Everything else stands in a list with a Type and Tier filter.', ': оберіть річ, її форму, тіло (ранг) і гарт чи другий камінь та побачте її ще до виготовлення. Усе інше стоїть у списку з фільтрами типу й рангу.', ': pick the piece, its shape, its body (the tier) and its temper or second stone, and see it before you make it. Everything else stands in a list with a Type and Tier filter.'),
  ('Signets, Lockets and a Wooden Hedgehog', 'Печатки, медальйони й дерев''яний їжак', 'Signets, Lockets and a Wooden Hedgehog'),
  ('Rings, necklaces and artifacts have shapes now, like weapons and armor: 34 new ones. A Band of Might can be a signet or a bear ring, a Ward Amulet a locket or a gorget, a Carved Idol a turtle, a war horn or a hedgehog, a Ground Lens a compass or a music box. Each has its own name and its own drawing.', 'Каблучки, намиста й артефакти тепер мають форми, як зброя і броня: 34 нові. Замість каблучки сили може вийти печатка чи каблучка-ведмідь, замість захисного амулета медальйон чи горжет, замість різьбленого ідола черепаха, бойовий ріг чи їжак, замість шліфованої лінзи компас чи музична скринька. Кожна має власну назву й власний малюнок.', 'Rings, necklaces and artifacts have shapes now, like weapons and armor: 34 new ones. A Band of Might can be a signet or a bear ring, a Ward Amulet a locket or a gorget, a Carved Idol a turtle, a war horn or a hedgehog, a Ground Lens a compass or a music box. Each has its own name and its own drawing.'),
  ('A shape of jewelry gives up a fifth of the attributes (and of the armor, where there is any) for something of its own: critical hits, dodge, health, mana, stronger healing, damage of your allies, gold and more.', 'Форма прикраси віддає п''яту частину характеристик (і броні, якщо вона є) за щось своє: критичні удари, ухилення, здоров''я, ману, сильніше зцілення, шкоду союзників, золото та інше.', 'A shape of jewelry gives up a fifth of the attributes (and of the armor, where there is any) for something of its own: critical hits, dodge, health, mana, stronger healing, damage of your allies, gold and more.'),
  ('Jewelry takes a second stone: any cut gem, each of the 18 with a nature of its own. A lucky stone brings gold, a crimson one heals you with every kill, a stormy one makes critical hits hit harder. It works like a temper, so old gems stay useful.', 'Прикраси приймають другий камінь: будь-який огранований самоцвіт, і кожен із 18 має власну вдачу. Щасливий камінь приносить золото, багряний зцілює вас за кожного вбитого ворога, грозовий посилює критичні удари. Він діє як гарт, тож старі камені лишаються корисними.', 'Jewelry takes a second stone: any cut gem, each of the 18 with a nature of its own. A lucky stone brings gold, a crimson one heals you with every kill, a stormy one makes critical hits hit harder. It works like a temper, so old gems stay useful.'),
  ('Jewelry takes a heart too. In a ring it makes your own blows of its element stronger, in a necklace it protects you from the element, in an artifact it does a little of both.', 'Прикраси приймають і серце. У каблучці воно посилює ваші власні удари своєю стихією, у намисті захищає від неї, в артефакті робить потроху те й інше.', 'Jewelry takes a heart too. In a ring it makes your own blows of its element stronger, in a necklace it protects you from the element, in an artifact it does a little of both.'),
  ('The Jewelry Workshop has the same window as the other workshops: pick the piece, its shape, its stone, a second stone and a heart, and see it before you make it. For jewelry you already have there is the new tab Stone and heart.', 'Ювелірна майстерня має таке саме вікно, як інші майстерні: оберіть річ, її форму, камінь, другий камінь і серце та побачте її ще до виготовлення. Для прикрас, які ви вже маєте, є нова вкладка «Камінь і серце».', 'The Jewelry Workshop has the same window as the other workshops: pick the piece, its shape, its stone, a second stone and a heart, and see it before you make it. For jewelry you already have there is the new tab Stone and heart.'),
  ('Jewelry from bosses and dungeon chests has a heart one time in four, like other gear.', 'Прикраси з босів і скринь підземель мають серце один раз із чотирьох, як й інше спорядження.', 'Jewelry from bosses and dungeon chests has a heart one time in four, like other gear.'),
  ('The guide shows all shapes of jewelry and all second stones. The numbers in the tables of tempers and hearts are now those of the real last tier.', 'Посібник показує всі форми прикрас і всі другі камені. Числа в таблицях гарту й сердець тепер відповідають справжньому останньому рангу.', 'The guide shows all shapes of jewelry and all second stones. The numbers in the tables of tempers and hearts are now those of the real last tier.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.38.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (56)
with t(k, uk, src) as (values
  ('Signet', 'Печатка', 'Signet'),
  ('Bear Ring', 'Каблучка-ведмідь', 'Bear Ring'),
  ('Spiked Ring', 'Шипаста каблучка', 'Spiked Ring'),
  ('Twisted Ring', 'Кручена каблучка', 'Twisted Ring'),
  ('Feather Ring', 'Каблучка-перо', 'Feather Ring'),
  ('Serpent Ring', 'Каблучка-змія', 'Serpent Ring'),
  ('Archer''s Ring', 'Каблучка лучника', 'Archer''s Ring'),
  ('Cat''s-Eye Ring', 'Каблучка «Котяче око»', 'Cat''s-Eye Ring'),
  ('Rune Ring', 'Рунна каблучка', 'Rune Ring'),
  ('Star Ring', 'Зоряна каблучка', 'Star Ring'),
  ('All-Seeing Ring', 'Всевидюча каблучка', 'All-Seeing Ring'),
  ('Halo Ring', 'Каблучка-німб', 'Halo Ring'),
  ('Claw Necklace', 'Намисто з пазурів', 'Claw Necklace'),
  ('War Torc', 'Бойова гривна', 'War Torc'),
  ('Skull Pendant', 'Кулон-череп', 'Skull Pendant'),
  ('Tusk Collar', 'Нашийник з іклами', 'Tusk Collar'),
  ('Locket', 'Медальйон', 'Locket'),
  ('Bead Necklace', 'Разок намиста', 'Bead Necklace'),
  ('Gorget', 'Горжет', 'Gorget'),
  ('Shield Amulet', 'Амулет-щиток', 'Shield Amulet'),
  ('Moon Pendant', 'Кулон-місяць', 'Moon Pendant'),
  ('Prayer Beads', 'Чотки', 'Prayer Beads'),
  ('Teardrop Pendant', 'Кулон-крапля', 'Teardrop Pendant'),
  ('Key Pendant', 'Кулон-ключ', 'Key Pendant'),
  ('Motanka Doll', 'Лялька-мотанка', 'Motanka Doll'),
  ('Turtle Idol', 'Ідол-черепаха', 'Turtle Idol'),
  ('War Horn', 'Бойовий ріг', 'War Horn'),
  ('Hedgehog Idol', 'Ідол-їжак', 'Hedgehog Idol'),
  ('Hearth Spirit', 'Домовик', 'Hearth Spirit'),
  ('Compass', 'Компас', 'Compass'),
  ('Hourglass', 'Пісковий годинник', 'Hourglass'),
  ('Music Box', 'Музична скринька', 'Music Box'),
  ('Crystal Ball', 'Кришталева куля', 'Crystal Ball'),
  ('Lantern', 'Ліхтар', 'Lantern'),
  ('Quartz {0}', '{0} з кварцом', 'Quartz {0}'),
  ('Amber {0}', '{0} з бурштином', 'Amber {0}'),
  ('Jade {0}', '{0} з нефритом', 'Jade {0}'),
  ('Garnet {0}', '{0} з гранатом', 'Garnet {0}'),
  ('Sapphire {0}', '{0} із сапфіром', 'Sapphire {0}'),
  ('Moonstone {0}', '{0} з місячним каменем', 'Moonstone {0}'),
  ('Briar Diamond {0}', '{0} з терновим діамантом', 'Briar Diamond {0}'),
  ('Ice Topaz {0}', '{0} з крижаним топазом', 'Ice Topaz {0}'),
  ('Abyssal Opal {0}', '{0} з безоднім опалом', 'Abyssal Opal {0}'),
  ('Tanzanite {0}', '{0} з танзанітом', 'Tanzanite {0}'),
  ('Stormheart Ruby {0}', '{0} з рубіном грозового серця', 'Stormheart Ruby {0}'),
  ('Sunstone {0}', '{0} із сонячним каменем', 'Sunstone {0}'),
  ('Royal Amethyst {0}', '{0} з королівським аметистом', 'Royal Amethyst {0}'),
  ('Black Diamond {0}', '{0} з чорним діамантом', 'Black Diamond {0}'),
  ('Leviathan Pearl {0}', '{0} з перлиною левіафана', 'Leviathan Pearl {0}'),
  ('Eclipse Stone {0}', '{0} з каменем затемнення', 'Eclipse Stone {0}'),
  ('Worldshard {0}', '{0} з уламком світу', 'Worldshard {0}'),
  ('Birch {0}', '{0} з берези', 'Birch {0}'),
  ('Oak {0}', '{0} з дуба', 'Oak {0}'),
  ('Ash {0}', '{0} з ясена', 'Ash {0}'),
  ('Emberpine {0}', '{0} з жарососни', 'Emberpine {0}'),
  ('Elderthorn {0}', '{0} зі старотерну', 'Elderthorn {0}')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.38.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
