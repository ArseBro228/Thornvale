-- 0347: fair fights. Six changes of the balance.
--   1. Duels above level 20 last longer.                            2. Rulers of level 19 to 74 are as strong as the creatures of their level.
--   3. 53 blessings of attack or critical hits also strike.         4. A notice about a ruler pays 12 wins of its level.
--   5. The Junk Dealer pays less for the relics of companions.      6. The embassy sells the Pack Mule only.
-- One transaction, may be run again (what is a step, and not a value, is taken once). No row of a player is touched.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. Duels above level 20 last longer
-- ------------------------------------------------------------------------------------------------
-- Up to level 20 nothing changes: a blow between heroes counts 0.45 of what it would do to a creature. Above it the share goes on falling
-- with the root of the level: 0.37 at level 30, 0.32 at 40, 0.28 at 50, 0.24 at 70. A duel at level 50 or 70 then lasts about five rounds,
-- like one at level 20. Siege companies hit, and are hit, as before.

create or replace function public.pvp_dmg_scale(p_level numeric default 40) returns numeric
language sql immutable as $function$
  select greatest(0.45, 1 - 0.1 * (coalesce(p_level, 40) - 1)) * case when coalesce(p_level, 40) > 20 then sqrt(20.0 / p_level) else 1 end
$function$;

create or replace function public.pvp_scale_vs(a jsonb, t jsonb) returns numeric
language plpgsql stable set search_path to 'public' as $function$
declare lv numeric := public.pvp_fn(a, 'level');
begin
  if public.pvp_troop(a) then return greatest(0.45, 1 - 0.1 * (lv - 1)); end if;                             -- a company strikes at its own scale
  if t is not null and public.pvp_troop(t) then return greatest(public.pvp_dmg_scale(lv), public.ct('lb_vs_troops')); end if;
  return public.pvp_dmg_scale(lv);
end $function$;

-- ------------------------------------------------------------------------------------------------
-- 2. Rulers
-- ------------------------------------------------------------------------------------------------
-- Rulers of lands and dungeons from level 19 to 74 are as strong as the creatures of their level again.
-- Health x1.9 and attack x1.45 at the full step, rising from level 19 to 30 and running out from 72 to 74. The rulers of Worldsend (wp_*) had
-- that strength from the start and stay as they are. What rulers pay, their notices and their loot do not change. The step is taken once
-- (combat_tune 'rulers_step').
do $$
begin
  if exists (select 1 from public.combat_tune where key = 'rulers_step') then return; end if;
  update public.monsters m set hp = round(m.hp * (1 + 0.90 * f.k)), atk = round(m.atk * (1 + 0.45 * f.k))
    from (select l, least(1, (l - 18) / 12.0) * case l when 72 then 0.7 when 73 then 0.4 when 74 then 0.3 else 1 end k from generate_series(19, 74) l) f
   where m.kind = 'boss' and m.level = f.l and m.zone_id not like 'wp\_%';
  insert into public.combat_tune (key, val, note) values ('rulers_step', 1, 'rulers of level 19 to 74: health x1.9 and attack x1.45 taken once');
end $$;

-- ------------------------------------------------------------------------------------------------
-- 3. Blessings that strike
-- ------------------------------------------------------------------------------------------------
-- A blessing of attack or critical hits also strikes: 53 skills that only raised the attack or the chance of a critical hit now hit for 70% of
-- the attack as well. Mana, waiting time, strength and length of the blessing stay. Their descriptions say so in every language they have.
with s as (
  select id, description from public.skills
   where mult = 0 and buff_k in ('atk', 'crit') and heal_pct = 0 and shield_pct = 0 and summon is null and not guard
), hit as (
  update public.skills k set mult = 0.7, hits = 1, description = s.description || ' It also strikes for 70% damage.'
    from s where k.id = s.id returning k.id, s.description old, k.description new
), langs as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select t.lang, 'content', h.new, t.text || case t.lang when 'ru' then ' Также наносит 70% урона.' else ' Також завдає 70% шкоди.' end, h.new, 'blessings migration'
    from hit h join public.translations t on t.section = 'content' and t.key = h.old and t.text <> ''
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from langs);

-- In everything else they stay the support skills they are (kind 'support'), and the strike is a plain one:
--   ready from the first turn on, as before;
--   they can be given to an ally in every kind of fight, and a group's supporter keeps them up on Auto-Battle;
--   what a class saves up (Grit, Chi, Aim, Zeal, the Monk's harmony, the tide) and a state that waits for a combo are neither spent nor gathered by them.
-- The client asks the same in src/lib/targeting.ts, combos.ts and tides.ts. An Augur's card shows its suit by what it does: with a strike it is no longer one of the Cups.
select pg_temp.patch('public.battle_tempo_on_insert()', $a$k.mult > 0 and k.cooldown >=$a$, $b$k.mult > 0 and k.kind <> 'support' and k.cooldown >=$b$);
select pg_temp.patch('public.skill_for_one(public.skills)', $a$coalesce(sk.mult, 0) = 0 and$a$, $b$(coalesce(sk.mult, 0) = 0 or sk.kind = 'support') and$b$);
select pg_temp.patch('public.party_auto_pick(public.battles, public.party_fights, jsonb)', $a$k.shield_pct = 0 and k.mult = 0$a$, $b$k.shield_pct = 0 and (k.mult = 0 or k.kind = 'support')$b$);
select pg_temp.patch('public.cm_pre_skill(jsonb, public.skills, jsonb)', $a$dmg boolean := sk.mult > 0;$a$, $b$dmg boolean := sk.mult > 0 and sk.kind <> 'support';$b$);
select pg_temp.patch('public.cm_after(jsonb, text, public.skills, integer)', $a$or (kind = 'skill' and sk.mult > 0);$a$, $b$or (kind = 'skill' and sk.mult > 0 and sk.kind <> 'support');$b$);
select pg_temp.patch('public.cm_after(jsonb, text, public.skills, integer)', $a$sup boolean := kind = 'skill' and sk.mult = 0 and ($a$, $b$sup boolean := kind = 'skill' and (sk.mult = 0 or sk.kind = 'support') and ($b$);
select pg_temp.patch('public.cm_after(jsonb, text, public.skills, integer)', $a$if kind = 'skill' and sk.mult > 0 and landed > 0 then$a$, $b$if kind = 'skill' and dmg and landed > 0 then$b$);
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', $a$when cm ->> 'k' = 'grit' and sk.mult > 0 and$a$, $b$when cm ->> 'k' = 'grit' and sk.mult > 0 and sk.kind <> 'support' and$b$);
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', $a$when cm ->> 'k' in ('chi', 'aim') and sk.mult > 0 and$a$, $b$when cm ->> 'k' in ('chi', 'aim') and sk.mult > 0 and sk.kind <> 'support' and$b$);
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', $a$cm ->> 'h' = 'atk' and sk.mult = 0 then$a$, $b$cm ->> 'h' = 'atk' and (sk.mult = 0 or sk.kind = 'support') then$b$);
select pg_temp.patch('public.tide_fits(jsonb, public.skills)', $a$if sk.mult > 0 then$a$, $b$if sk.mult > 0 and sk.kind <> 'support' then$b$);
select pg_temp.patch('public.combo_closes(jsonb, public.skills, integer)', $a$or coalesce(sk.mult, 0) <= 0 then$a$, $b$or coalesce(sk.mult, 0) <= 0 or sk.kind = 'support' then$b$);
select pg_temp.patch('public.hour_wise(public.battles, public.skills)', $a$if s.fx ? 'credit' then return s.mult > 0 or$a$, $b$if s.fx ? 'credit' then return (s.mult > 0 and s.kind <> 'support') or$b$);

-- ------------------------------------------------------------------------------------------------
-- 4. Notices about rulers
-- ------------------------------------------------------------------------------------------------
-- A notice about a ruler pays as much as 12 wins of its level instead of 25. The boards show the new pay by themselves.
-- A notice that already pays the new sum is left alone.
-- The lands from level 72 up have notices with one fixed sum. They go down by the same share, and pay 18 to 25 wins after it.
create or replace function public.quest_gold(p_kind text, p_need integer, p_level integer, p_boss boolean) returns integer
language sql immutable as $function$
  select greatest(5, round(case when p_boss then public.fight_income(p_level) * 12 else p_need * public.fight_income(p_level) end))::int
$function$;
update public.quests q set reward_gold = greatest(5, round(q.reward_gold * 12 / 25.0))::int
  from public.monsters m
 where m.id = q.target and m.kind = 'boss' and q.kind = 'kill' and q.npc = 'board' and q.repeatable
   and q.reward_gold >= round(public.fight_income(m.level) * 25);

-- ------------------------------------------------------------------------------------------------
-- 5. Oath relics at the Junk Dealer
-- ------------------------------------------------------------------------------------------------
-- The Junk Dealer pays a fifth of the old price for Oath relics: an Oathstone 30, a Heartbound Ember 100, a Kingsworn Seal 300, a Thornfather's
-- Tear 1,000; for a Fealty Shard, the smallest, half of it: 20. How many a companion needs to ascend stays the same, and so do the drops and the price on the dealer's cart.
update public.resources r set value = n.v
  from (values ('oath_1', 20), ('oath_2', 30), ('oath_3', 100), ('oath_4', 300), ('oath_5', 1000)) n(id, v)
 where r.id = n.id and r.value > n.v;
select pg_temp.patch('public.junk_refresh(text)', 'public.junk_start_bid(r.value * q * 2,', 'public.junk_start_bid(r.value * case when r.id = ''oath_1'' then 2 when r.id like ''oath%'' then 5 else 1 end * q * 2,');

-- ------------------------------------------------------------------------------------------------
-- 6. Pack animals
-- ------------------------------------------------------------------------------------------------
-- The Merchant Embassy sells the Pack Mule only; the Ox Cart, the Covered Wagon and the Merchant Caravan leave the shelf until the posts can take
-- loads of their size. Whoever owns one keeps it, sees it in the embassy and drives it as before.
alter table public.pack_mounts add column if not exists on_sale boolean not null default true;
update public.pack_mounts set on_sale = false where id in ('ox_cart', 'cov_wagon', 'caravan') and on_sale;
select pg_temp.patch('public.embassy_state()', 'from public.pack_mounts p join public.item_templates t on t.id = p.id)',
  'from public.pack_mounts p join public.item_templates t on t.id = p.id where p.on_sale or exists (select 1 from public.inventory i where i.character_id = c.id and i.item_id = p.id))');
select pg_temp.patch('public.embassy_buy_mount(text)', 'from public.pack_mounts where id = p_id;', 'from public.pack_mounts where id = p_id and on_sale;');
-- ---- Ukrainian (written by npm run l10n -- 0347) ----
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

-- Interface, patch notes and journal lines (5)
with t(k, uk, src) as (values
  ('<strong>Damage is scaled down</strong> so fights last several rounds: full damage at level 1, easing by 10% a level to <strong>45% from level 7</strong> on (by the attacker''s level). Above level 20 it goes on falling, so that high duels last as long as others: 37% at level 30, 28% at 50, 24% at 70. <strong>Heals and shields work at 50%.</strong>', '<strong>Шкоду зменшено</strong>, щоб бої тривали кілька раундів: повна шкода на 1-му рівні, далі менше на 10% за рівень до <strong>45% з 7-го рівня</strong> (за рівнем того, хто б’є). Вище за 20-й рівень вона падає далі, щоб і дуелі сильних героїв тривали не менше за інші: 37% на 30-му рівні, 28% на 50-му, 24% на 70-му. <strong>Лікування й щити діють на 50%.</strong>', '<strong>Damage is scaled down</strong> so fights last several rounds: full damage at level 1, easing by 10% a level to <strong>45% from level 7</strong> on (by the attacker''s level). Above level 20 it goes on falling, so that high duels last as long as others: 37% at level 30, 28% at 50, 24% at 70. <strong>Heals and shields work at 50%.</strong>'),
  ('<strong>Damage</strong> follows the ring''s rules: hits are scaled down with level (heals and shields by half), so a fight lasts many rounds. Heroes strike soldiers, ballistae and beasts harder (75%) than they strike each other (45% at level 20, 28% at level 50).', '<strong>Шкода</strong> йде за правилами арени: удари слабшають із рівнем (лікування й щити вдвічі), тож бій триває багато раундів. Солдатів, балісти й звірів герої б’ють сильніше (75%), ніж одне одного (45% на 20-му рівні, 28% на 50-му).', '<strong>Damage</strong> follows the ring''s rules: hits are scaled down with level (heals and shields by half), so a fight lasts many rounds. Heroes strike soldiers, ballistae and beasts harder (75%) than they strike each other (45% at level 20, 28% at level 50).'),
  ('<strong>Pack beasts</strong> are sold only at an Embassy and worn in the Mount slot instead of a horse. They add to your Resource Bag but make every road slower: the Pack Mule (Peddler, level 10, 4,000 gold) carries 4,000 units more and is 15% slower. Bigger wagons are not on sale until the trade posts can take loads of their size. If you own an Ox Cart (+10,000, 25% slower), a Covered Wagon (+25,000, 40% slower) or a Merchant Caravan (+60,000, 60% slower), it stays yours and drives as before.', '<strong>В’ючних тварин</strong> продають лише в посольстві, і вони займають слот верхівця замість коня. Вони збільшують сумку ресурсів, але кожна дорога стає довшою: в’ючний мул (коробейник, 10-й рівень, 4 000 золота) везе на 4 000 одиниць більше й іде на 15% повільніше. Більших возів не продають, доки торгові пости не зможуть приймати такі вантажі. Якщо в тебе є воловий віз (+10 000, на 25% повільніше), критий фургон (+25 000, на 40% повільніше) чи купецький караван (+60 000, на 60% повільніше), він лишається твоїм і їздить, як і раніше.', '<strong>Pack beasts</strong> are sold only at an Embassy and worn in the Mount slot instead of a horse. They add to your Resource Bag but make every road slower: the Pack Mule (Peddler, level 10, 4,000 gold) carries 4,000 units more and is 15% slower. Bigger wagons are not on sale until the trade posts can take loads of their size. If you own an Ox Cart (+10,000, 25% slower), a Covered Wagon (+25,000, 40% slower) or a Merchant Caravan (+60,000, 60% slower), it stays yours and drives as before.'),
  ('<strong>The Bounty Board</strong> stands by the gate of every city and port, and in every village, hamlet and town with a trade post. Take a bounty at one board and hand it in at any other. It has two kinds of repeatable notice, each once every 20 hours: a <strong>bounty for a land</strong> (win 15 fights anywhere in that land) and a <strong>Wanted</strong> notice for the strongest boss of a land (about twelve fights'' pay for one head). A board posts the 24 notices that suit you best: up to 2 levels above you and 8 below, in your own kingdom''s lands, the lands around that board and the neutral ones. Each shows how long the road is.', '<strong>Дошка винагород</strong> стоїть біля брами кожного міста й порту, а також у кожному селі, хуторі й містечку з торговим постом. Візьми замовлення на одній дошці, а здай на будь-якій іншій. На ній два види замовлень, кожне раз на 20 годин: <strong>нагорода за край</strong> (виграй 15 боїв будь-де в цьому краї) і <strong>розшук</strong> найсильнішого боса краю (близько дванадцяти боїв платні за одну голову). Дошка вивішує 24 замовлення, які пасують тобі найкраще: до 2 рівнів вище за твій і до 8 нижче, у землях твого королівства, навколо цієї дошки й у нейтральних краях. Біля кожного видно, скільки триває дорога.', '<strong>The Bounty Board</strong> stands by the gate of every city and port, and in every village, hamlet and town with a trade post. Take a bounty at one board and hand it in at any other. It has two kinds of repeatable notice, each once every 20 hours: a <strong>bounty for a land</strong> (win 15 fights anywhere in that land) and a <strong>Wanted</strong> notice for the strongest boss of a land (about twelve fights'' pay for one head). A board posts the 24 notices that suit you best: up to 2 levels above you and 8 below, in your own kingdom''s lands, the lands around that board and the neutral ones. Each shows how long the road is.'),
  ('<strong>Help an ally</strong>: a heal, shield, mana or blessing for one (not a party skill) can go to someone else. A blessing that also strikes hits your target and goes to the ally. In a solo or party fight, tap the hero (or your companion: only for healing) before you cast; the line above your skills says <strong>💚→</strong> and the name. Tap again to help yourself. Your skill then does nothing for you. In the ring and the battle for the land, tap the ally''s card.', '<strong>Допомога союзнику</strong>: лікування, щит, ману чи благословення для одного (не вміння загону) можна віддати іншому. Благословення, яке ще й б’є, влучає в твою ціль, а сила дістається союзнику. В одиночному бою чи бою загону торкнися героя (або свого супутника: лише для лікування), перш ніж застосувати вміння; рядок над уміннями показує <strong>💚→</strong> та ім’я. Торкнися ще раз, щоб допомагати собі. Тоді вміння нічого не дає тобі самому. На арені та в битві за землю торкнися картки союзника.', '<strong>Help an ally</strong>: a heal, shield, mana or blessing for one (not a party skill) can go to someone else. A blessing that also strikes hits your target and goes to the ally. In a solo or party fight, tap the hero (or your companion: only for healing) before you cast; the line above your skills says <strong>💚→</strong> and the name. Tap again to help yourself. Your skill then does nothing for you. In the ring and the battle for the land, tap the ally''s card.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0347 migration'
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
