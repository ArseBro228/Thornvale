-- v0.45.0: the blunderbuss fires pellets. A shot is five hits, each with its own roll, its own critical chance and its own
-- damage, instead of one large number. Together they deal what the one blow dealt before, on average.
--
-- * weapon_types.pellets says how many (1 for every other weapon), gear_info() hands it to fights while shot is loaded.
-- * The attack and the weapon skills fire pellets; spells do not. One shot still uses one piece of ammunition, and dodge,
--   block, stun, double strike, weapon hearts, lifesteal and thorns count once for the whole shot.
-- * A monster's 'unbreakable' looks at each pellet on its own, so it blunts the blunderbuss far less.
-- * The log line lists the pellets: "(pellets: 24 + 22 + 47! + 19 + 23)".
--
-- It runs in one transaction and may be run again. How it works: docs/DEVELOPMENT.md, "Ammunition and guns".
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

alter table public.weapon_types add column if not exists pellets int not null default 1;
update public.weapon_types set pellets = 5,
  blurb = 'Two hands. Fires 5 pellets, each with its own damage. Reach 3. Point blank: 25% more at 1 step or closer. 10% chance to stun, 15% slower, and falling back looses a parting shot at 50%. Needs shot.'
 where id = 'blunderbuss';

-- ---- a hero's gear says how many pellets the loaded gun fires ----
select pg_temp.patch('public.gear_info_v0110(uuid)', 'n_robe int; n_light int; n_medium int; n_heavy int;', 'n_robe int; n_light int; n_medium int; n_heavy int; npel int := 1;   /* pellets v0450 */');
select pg_temp.patch('public.gear_info_v0110(uuid)', 'w.ammo_kind, i.quality_mult', 'w.ammo_kind, i.quality_mult, coalesce(w.pellets, 1) as pellets');
select pg_temp.patch('public.gear_info_v0110(uuid)', 'shot_atk := shot_atk + r.eff; end if;', 'shot_atk := shot_atk + r.eff; npel := greatest(npel, r.pellets); end if;');
select pg_temp.patch('public.gear_info_v0110(uuid)', $a$'armor', jsonb_build_object('robe', n_robe, 'light', n_light, 'medium', n_medium, 'heavy', n_heavy));$a$,
  $b$'armor', jsonb_build_object('robe', n_robe, 'light', n_light, 'medium', n_medium, 'heavy', n_heavy))
    || case when arrow_id is not null and npel > 1 then jsonb_build_object('pellets', npel) else '{}'::jsonb end;$b$);
select pg_temp.patch('public.pvp_fighter_live_v0170(uuid, text)', $a$'ammo', gi ->> 'ammo_kind',$a$, $b$'ammo', gi ->> 'ammo_kind', 'pellets', gi -> 'pellets',$b$);

-- ---- monster fights ----
-- A blow that fires the gun. Spells, items and what companions do go to battle_hit() as before.
create or replace function public.battle_shot(b public.battles, mult numeric, force_crit boolean, label text, dtype text default 'physical') returns public.battles
language plpgsql security definer set search_path to 'public' as $$
begin
  if coalesce((b.hero -> 'gear' ->> 'pellets')::int, 1) <= 1 then return public.battle_hit(b, mult, force_crit, label, dtype); end if;
  b.h_state := coalesce(b.h_state, '{}'::jsonb) || '{"gun": true}'::jsonb;
  b := public.battle_hit(b, mult, force_crit, label, dtype);
  b.h_state := b.h_state - 'gun';
  return b;
end $$;
revoke all on function public.battle_shot(public.battles, numeric, boolean, text, text) from public, anon, authenticated;

select pg_temp.patch('public.battle_act_core_v0170(public.battles, text)', 'public.battle_hit(b, ', 'public.battle_shot(b, ');
select pg_temp.patch('public.battle_use_skill_core(public.battles, public.skills)', 'b := public.battle_hit(b, m * pw, sk.crit, lbl, dt);',
  $b$b := case when sk.kind = 'magic' then public.battle_hit(b, m * pw, sk.crit, lbl, dt) else public.battle_shot(b, m * pw, sk.crit, lbl, dt) end;$b$);

select pg_temp.patch('public.battle_hit_v0170(public.battles, numeric, boolean, text, text)', $a$cap int; n int; note text := ''; soak int := 0; back int; raw numeric; phase0 int; rmul numeric := 1;$a$,
  $b$cap int; n int; note text := ''; soak int := 0; back int; raw numeric; phase0 int; rmul numeric := 1;
        pn int; crit_n int := 0; total bigint := 0; shots text[] := '{}'; dev boolean := false; blunted boolean := false; shelled boolean;$b$);
select pg_temp.patch('public.battle_hit_v0170(public.battles, numeric, boolean, text, text)', $a$  dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * mult * rmul * (0.85 + public.rnd() * 0.3) * (1 - r)
                                    * (1 - least(0.9, public.hs_n(b, 'enfeeble_p'))))))::int;
  if b.hits = 0 and public.hn(b, 'first_strike') > 0 then
    dmg := round(least(1e9, dmg * (1 + public.hn(b, 'first_strike'))))::int;
  end if;
  if public.hn(b, 'boss_pct') > 0 and exists (select 1 from public.monsters bm where bm.id = b.monster_id and bm.kind = 'boss') then
    dmg := round(least(1e9, dmg * (1 + public.soft_log(public.hn(b, 'boss_pct'), 0.60))))::int;
  end if;
  crit := force_crit or public.rnd() < public.hn(b, 'crit');
  if crit then
    dmg := round(least(1e9, dmg * (2 + public.hn(b, 'crit_dmg'))))::int;
    b.crits := b.crits + 1;
    -- Crit past 100%: a chance (or more) of a Devastating crit (v0.19.0).
    raw := public.overcrit_mult(public.hn(b, 'crit'), public.hn(b, 'crit_dmg'));
    if raw > 1 then dmg := round(least(1e9, dmg * raw))::int; note := note || ' (devastating!)'; end if;
  end if;
  if ms ->> 'next' = 'guard' then   /* v0226 */
    dmg := greatest(1, round(dmg * public.ct('guard_take')))::int;
    note := note || ' (it is guarding)';
  end if;
  if public.ms_has(ms, 'shell') and coalesce((ms ->> 'shell_t')::int, -1) <> b.turn then   -- v0158
    dmg := greatest(1, round(dmg * 0.4))::int;
    ms := ms || jsonb_build_object('shell_t', b.turn);
    note := note || ' (its shell takes the first blow of the turn)';
  end if;
  if public.ms_has(ms, 'unbreakable') then
    cap := greatest(1, ceil(b.monster_max_hp * 0.12))::int;
    if dmg > cap then dmg := public.unbreakable_cut(dmg, b.monster_max_hp); note := note || ' (unbreakable: the rest is blunted)'; end if;
  end if;
$a$,
  $b$  -- A gun that fires pellets (gear.pellets, the blunderbuss) deals its blow as that many hits: each rolls, can turn
  -- critical and meets 'unbreakable' on its own. Everything else of the blow counts once.          /* pellets v0450 */
  pn := case when coalesce((b.h_state ->> 'gun')::boolean, false) then greatest(1, coalesce((b.hero -> 'gear' ->> 'pellets')::int, 1)) else 1 end;
  shelled := public.ms_has(ms, 'shell') and coalesce((ms ->> 'shell_t')::int, -1) <> b.turn;   -- v0158
  for pel in 1 .. pn loop
    dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * mult * rmul * (0.85 + public.rnd() * 0.3) * (1 - r)
                                      * (1 - least(0.9, public.hs_n(b, 'enfeeble_p'))) / pn)))::int;
    if b.hits = 0 and public.hn(b, 'first_strike') > 0 then
      dmg := round(least(1e9, dmg * (1 + public.hn(b, 'first_strike'))))::int;
    end if;
    if public.hn(b, 'boss_pct') > 0 and exists (select 1 from public.monsters bm where bm.id = b.monster_id and bm.kind = 'boss') then
      dmg := round(least(1e9, dmg * (1 + public.soft_log(public.hn(b, 'boss_pct'), 0.60))))::int;
    end if;
    crit := force_crit or public.rnd() < public.hn(b, 'crit');
    if crit then
      dmg := round(least(1e9, dmg * (2 + public.hn(b, 'crit_dmg'))))::int;
      crit_n := crit_n + 1;
      -- Crit past 100%: a chance (or more) of a Devastating crit (v0.19.0).
      raw := public.overcrit_mult(public.hn(b, 'crit'), public.hn(b, 'crit_dmg'));
      if raw > 1 then dmg := round(least(1e9, dmg * raw))::int; dev := true; end if;
    end if;
    if ms ->> 'next' = 'guard' then   /* v0226 */
      dmg := greatest(1, round(dmg * public.ct('guard_take')))::int;
    end if;
    if shelled then
      dmg := greatest(1, round(dmg * 0.4))::int;
    end if;
    if public.ms_has(ms, 'unbreakable') then
      cap := greatest(1, ceil(b.monster_max_hp * 0.12))::int;
      if dmg > cap then dmg := public.unbreakable_cut(dmg, b.monster_max_hp); blunted := true; end if;
    end if;
    total := total + dmg;
    shots := shots || (dmg::text || case when crit then '!' else '' end);
  end loop;
  dmg := least(total, 1000000000)::int;
  crit := crit_n > 0;
  -- One blow is counted as critical as often as with any other weapon, however many pellets it has.
  if crit and (pn = 1 or public.rnd() < crit_n::numeric / pn) then b.crits := b.crits + 1; end if;
  if pn > 1 then note := note || format(' (pellets: %s)', array_to_string(shots, ' + ')); end if;
  if dev then note := note || ' (devastating!)'; end if;
  if ms ->> 'next' = 'guard' then note := note || ' (it is guarding)'; end if;
  if shelled then
    ms := ms || jsonb_build_object('shell_t', b.turn);
    note := note || ' (its shell takes the first blow of the turn)';
  end if;
  if blunted then note := note || ' (unbreakable: the rest is blunted)'; end if;
$b$);

-- ---- the ring ----
create or replace function public.pvp_shot(p public.pvp_fights, ai integer, ti integer, mult numeric, force_crit boolean, label text, dtype text default 'physical', p_gun boolean default true) returns public.pvp_fights
language plpgsql security definer set search_path to 'public' as $$
begin
  if not p_gun or coalesce((p.state -> 'f' -> ai ->> 'pellets')::int, 1) <= 1 then return public.pvp_hit(p, ai, ti, mult, force_crit, label, dtype); end if;
  p := public.pvp_put(p, ai, '{"gun": true}');
  p := public.pvp_hit(p, ai, ti, mult, force_crit, label, dtype);
  return public.pvp_put(p, ai, '{"gun": null}');
end $$;
revoke all on function public.pvp_shot(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean) from public, anon, authenticated;

select pg_temp.patch('public.pvp_do_v0170(public.pvp_fights, integer, text, integer)', 'public.pvp_hit(p, ai, ti, ', 'public.pvp_shot(p, ai, ti, ');
select pg_temp.patch('public.pvp_use_skill_v0170(public.pvp_fights, integer, integer, public.skills)', 'p := public.pvp_hit(p, ai, ti, m * pw, sk.crit,', 'p := public.pvp_shot(p, ai, ti, m * pw, sk.crit,');
select pg_temp.patch('public.pvp_use_skill_v0170(public.pvp_fights, integer, integer, public.skills)', $a$format(' (%s)', n) end), dt);$a$, $b$format(' (%s)', n) end), dt, sk.kind <> 'magic');$b$);

select pg_temp.patch('public.pvp_hit_v0170(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', $a$rmul numeric := 1; note text := ''; melee boolean;$a$,
  $b$rmul numeric := 1; note text := ''; melee boolean;
  pn int; crit_n int := 0; total bigint := 0; sum_raw numeric := 0; d int; shots text[] := '{}';$b$);
select pg_temp.patch('public.pvp_hit_v0170(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', $a$  raw := public.pvp_fn(a, 'atk') * mult * rmul * (0.85 + public.rnd() * 0.3)
         * (1 - least(0.9, coalesce((a -> 'weak' ->> 'p')::numeric, 0))) * (1 - public.pvp_fn(t, 'weaken'));
  if not p_pet and public.pvp_fn(a, 'hits') = 0 and public.pvp_fn(a, 'first') > 0 then
    raw := raw * (1 + public.pvp_fn(a, 'first'));
  end if;
  if not p_pet then
    crit := force_crit or public.rnd() < public.pvp_fn(a, 'crit');
    if crit then raw := raw * (2 + public.pvp_fn(a, 'critd')) * public.overcrit_mult(public.pvp_fn(a, 'crit'), public.pvp_fn(a, 'critd')); end if;
  end if;
  raw := least(1e9, raw * public.pvp_scale_vs(a, t));
  if dtype = 'physical' then
    dmg := greatest(1, round(raw * (1 - r)))::int;
    if public.pvp_fn(t, 'block') > 0 and public.rnd() < public.pvp_fn(t, 'block') then
      dmg := greatest(1, round(dmg * 0.5))::int; blk := true;
    end if;
  else
    dmg := greatest(1, round(raw * (1 - r) - public.pvp_fn(t, 'def') / 4.0 * public.pvp_scale_vs(a, t) * coalesce((a ->> 'hsh')::numeric, 1)))::int;   /* hearts v0446 */
  end if;
  if coalesce((t ->> 'guard')::boolean, false) then dmg := greatest(1, round(dmg * 0.5))::int; end if;
$a$,
  $b$  -- Pellets (the blunderbuss), as in battle_hit_v0170(): each rolls and can turn critical on its own. The dodge above
  -- and the block are rolled once for the whole shot.                                             /* pellets v0450 */
  pn := case when not p_pet and coalesce((a ->> 'gun')::boolean, false) then greatest(1, coalesce((a ->> 'pellets')::int, 1)) else 1 end;
  blk := dtype = 'physical' and public.pvp_fn(t, 'block') > 0 and public.rnd() < public.pvp_fn(t, 'block');
  for pel in 1 .. pn loop
    raw := public.pvp_fn(a, 'atk') * mult * rmul * (0.85 + public.rnd() * 0.3)
           * (1 - least(0.9, coalesce((a -> 'weak' ->> 'p')::numeric, 0))) * (1 - public.pvp_fn(t, 'weaken')) / pn;
    if not p_pet and public.pvp_fn(a, 'hits') = 0 and public.pvp_fn(a, 'first') > 0 then
      raw := raw * (1 + public.pvp_fn(a, 'first'));
    end if;
    if not p_pet then
      crit := force_crit or public.rnd() < public.pvp_fn(a, 'crit');
      if crit then raw := raw * (2 + public.pvp_fn(a, 'critd')) * public.overcrit_mult(public.pvp_fn(a, 'crit'), public.pvp_fn(a, 'critd')); crit_n := crit_n + 1; end if;
    end if;
    raw := least(1e9, raw * public.pvp_scale_vs(a, t));
    if dtype = 'physical' then
      d := greatest(1, round(raw * (1 - r)))::int;
      if blk then d := greatest(1, round(d * 0.5))::int; end if;
    else
      d := greatest(1, round(raw * (1 - r) - public.pvp_fn(t, 'def') / 4.0 * public.pvp_scale_vs(a, t) * coalesce((a ->> 'hsh')::numeric, 1) / pn))::int;   /* hearts v0446 */
    end if;
    if coalesce((t ->> 'guard')::boolean, false) then d := greatest(1, round(d * 0.5))::int; end if;
    total := total + d;
    sum_raw := sum_raw + raw;
    shots := shots || (d::text || case when crit then '!' else '' end);
  end loop;
  dmg := least(total, 1000000000)::int;
  raw := sum_raw;
  crit := crit_n > 0 and (pn = 1 or public.rnd() < crit_n::numeric / pn);
$b$);
select pg_temp.patch('public.pvp_hit_v0170(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', $a$note := note || case when crit then ' (critical!)' else '' end$a$,
  $b$note := note || case when pn > 1 then format(' (pellets: %s)', array_to_string(shots, ' + ')) else '' end
          || case when crit_n > 0 then ' (critical!)' else '' end$b$);

-- ---- Ukrainian (written by npm run l10n -- 0385) ----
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
  ('(pellets: {0})', '(шротини: {0})', '(pellets: {0})'),
  ('<strong>Guns.</strong> Three guns any hero may carry, all shooting shot with Dexterity and training the Firearms skill. The <strong>pistol</strong> is one-handed (reach 3, +5% crit, a parting shot when you fall back) and goes with another pistol, a shield or a grimoire. The <strong>musket</strong> is two-handed and slow (reach 7, ignores 30% of physical resistance, you open a fight 2 steps further away, +10% from 4 steps, −15% point blank). The <strong>blunderbuss</strong> is two-handed (reach 3, 25% more at 1 step or closer, 10% of its blows stun). Its shot is 5 pellets: each deals its own damage and can turn critical on its own, and together they do what one blow would. The Fletcher sells them, and they are cast by Smithing at the Ranged Workshop.', '<strong>Вогнепальна зброя.</strong> Три види, які може носити будь-який герой; усі стріляють кулями, б’ють Вправністю й розвивають навичку «Вогнепальна зброя». <strong>Пістоль</strong> одноручний (досяжність 3, +5% криту, прощальний постріл, коли відступаєш) і носиться з іншим пістолем, щитом чи гримуаром. <strong>Мушкет</strong> дворучний і повільний (досяжність 7, ігнорує 30% фізичного опору, бій починаєш на 2 кроки далі, +10% з 4 кроків, −15% упритул). <strong>Мушкетон</strong> дворучний (досяжність 3, на 25% більше з 1 кроку чи ближче, 10% його ударів приголомшують). Його постріл складається з 5 шротин: кожна завдає своєї шкоди і може сама стати критичною, а разом вони роблять те саме, що й один удар. Їх продає Стрілороб, а відливають їх Ковальством у Стрілецькій майстерні.', '<strong>Guns.</strong> Three guns any hero may carry, all shooting shot with Dexterity and training the Firearms skill. The <strong>pistol</strong> is one-handed (reach 3, +5% crit, a parting shot when you fall back) and goes with another pistol, a shield or a grimoire. The <strong>musket</strong> is two-handed and slow (reach 7, ignores 30% of physical resistance, you open a fight 2 steps further away, +10% from 4 steps, −15% point blank). The <strong>blunderbuss</strong> is two-handed (reach 3, 25% more at 1 step or closer, 10% of its blows stun). Its shot is 5 pellets: each deals its own damage and can turn critical on its own, and together they do what one blow would. The Fletcher sells them, and they are cast by Smithing at the Ranged Workshop.'),
  ('Buckshot', 'Картеч', 'Buckshot'),
  ('The blunderbuss now fires 5 pellets with every shot. Each deals its own damage and can turn critical on its own, and the fight log lists them all. Together they hit as hard as the one blow did before, on average, and a shot still uses one piece of ammunition.', 'Мушкетон тепер вистрілює 5 шротин кожним пострілом. Кожна завдає своєї шкоди і може сама стати критичною, а журнал бою показує їх усі. Разом вони в середньому б''ють так само сильно, як раніше один удар, а постріл, як і раніше, витрачає один боєприпас.', 'The blunderbuss now fires 5 pellets with every shot. Each deals its own damage and can turn critical on its own, and the fight log lists them all. Together they hit as hard as the one blow did before, on average, and a shot still uses one piece of ammunition.'),
  ('Against monsters with the unbreakable trait the blunderbuss now loses less of its shot, because each pellet is measured against the limit on its own.', 'Проти незламних монстрів мушкетон тепер втрачає меншу частину пострілу, бо кожну шротину порівнюють із межею окремо.', 'Against monsters with the unbreakable trait the blunderbuss now loses less of its shot, because each pellet is measured against the limit on its own.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0385 migration'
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
  ('Two hands. Fires 5 pellets, each with its own damage. Reach 3. Point blank: 25% more at 1 step or closer. 10% chance to stun, 15% slower, and falling back looses a parting shot at 50%. Needs shot.', 'Дві руки. Стріляє 5 шротинами, кожна завдає своєї шкоди. Досяжність 3. Упритул: на 25% більше за 1 крок чи ближче. 10% шансу приголомшити, на 15% повільніший, а відступаючи, ти стріляєш на прощання на 50% сили. Потрібні кулі.', 'Two hands. Fires 5 pellets, each with its own damage. Reach 3. Point blank: 25% more at 1 step or closer. 10% chance to stun, 15% slower, and falling back looses a parting shot at 50%. Needs shot.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, '0385 migration'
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
