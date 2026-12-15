-- v0.25.8 "Bigger packs for bigger groups" (Arsen, 2026-12-15). Re-runnable. Needs 0189.
--
-- Group Auto-Battle (mass farming):
-- * A bigger group draws a bigger pack: for every hero past the first, one more monster of the same kind of pack
--   comes to the fight (combat_tune group_pack_per_hero), on top of any pack the monster brings anyway. They
--   arrive one per turn from turn 2. Each has the usual pack share of health (60%). Its pay (60% of a kill) is
--   split among the heroes, so the extra monsters feed the group as a whole, not every hero in full.
-- * Group farming efficiency: XP, gold and the chance of an item drop are multiplied by 0.95^n, where n is the
--   number of heroes in the fight (combat_tune group_farm_eff). Two heroes get 90%, five 77%, ten 60%.
-- Hand-played party fights are not changed. Numbers are guesses to tune.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('group_pack_per_hero', 1, 'Group Auto-Battle: extra pack monsters per hero past the first'),
  ('group_farm_eff', 0.95, 'Group Auto-Battle: XP, gold and drop chance x this^n, n = heroes in the fight')
on conflict (key) do nothing;

-- The share of XP, gold and drop chance a group of n heroes gets in Group Auto-Battle.
create or replace function public.group_farm_mult(n int) returns numeric
language sql stable set search_path = public as $$
  select round(power(public.ct('group_farm_eff'), greatest(1, coalesce(n, 1))), 4)
$$;

-- Adds k more pack monsters to a fight against m: the same pack where the land has one, otherwise ordinary
-- monsters of the land no stronger than it, otherwise more of its own kind. They arrive one per turn from turn 2.
-- p_pay: the share of a kill each hero is paid for one of them.
create or replace function public.m_group_pack(ms jsonb, m public.monsters, k int, p_pay numeric) returns jsonb
language plpgsql volatile set search_path = public as $$
declare h public.monsters; i int;
begin
  ms := coalesce(ms, '{}'::jsonb);
  if m.id is null or k <= 0 or m.kind not in ('normal', 'aggressive') or m.phase2 is not null then return ms; end if;
  if ms = '{}'::jsonb then
    ms := jsonb_build_object('phase', 1, 'phases', 1, 'traits', to_jsonb(m.traits), 'moves', to_jsonb(m.moves), 'every', m.move_every);
  end if;
  for i in 1 .. least(k, 20) loop
    h := null;
    if m.pack is not null then
      select x.* into h from public.monsters x
       where x.zone_id = m.zone_id and x.pack = m.pack and x.kind in ('normal', 'aggressive') and x.level <= m.level + 1
         and x.phase2 is null and not (x.traits && array['pack_leader', 'hoarder'])
       order by random() limit 1;
    end if;
    if h.id is null then
      select x.* into h from public.monsters x
       where x.zone_id = m.zone_id and x.kind in ('normal', 'aggressive') and x.level <= m.level
         and x.phase2 is null and not (x.traits && array['pack_leader', 'hoarder'])
       order by random() limit 1;
    end if;
    if h.id is null then h := m; end if;
    ms := public.m_add_member(ms, public.m_member(h, public.pack_helper_hp(), 1 + i), p_pay);
  end loop;
  return ms;
end $$;
revoke execute on function public.m_group_pack(jsonb, public.monsters, int, numeric) from public, anon, authenticated;

select pg_temp.patch('public.party_auto_fight(public.party_autos,timestamptz)',
  'rounds int := 0; names text;',
  'rounds int := 0; names text; extra int; eff numeric;');
select pg_temp.patch('public.party_auto_fight(public.party_autos,timestamptz)',
  '  returning * into g;
',
  '  returning * into g;

  /* v0258: a bigger group draws a bigger pack, and farms a little less per hero */
  extra := floor(public.ct(''group_pack_per_hero'') * (n - 1))::int;
  if extra > 0 and m.kind in (''normal'', ''aggressive'') and m.phase2 is null then
    g.m_state := public.m_group_pack(g.m_state, m, extra, round(public.pack_helper_pay() / n, 4));
    g.log := g.log || public.log_ev(1, ''monster'', ''l_group_pack_more'', jsonb_build_array(n, extra),
      format(''A group of %s draws a bigger pack: %s more are coming.'', n, extra));
    update public.party_fights set m_state = g.m_state, log = g.log where id = g.id;
  end if;
  eff := public.group_farm_mult(n);
  perform set_config(''tv.farm_eff'', eff::text, true);
');
select pg_temp.patch('public.party_auto_fight(public.party_autos,timestamptz)',
  'xp_share = 1, gold_share = 0.75, log = g.log',
  'xp_share = eff, gold_share = round(0.75 * eff, 4), log = g.log');
select pg_temp.patch('public.party_auto_fight(public.party_autos,timestamptz)',
  '  return g.status;
end',
  '  perform set_config(''tv.farm_eff'', '''', true);
  return g.status;
end');

-- The item drop chance follows the group's farming efficiency.
select pg_temp.patch('public.battle_conclude(public.battles)',
  '* coalesce((b.variant ->> ''loot'')::numeric, 1))',
  '* coalesce((b.variant ->> ''loot'')::numeric, 1) * coalesce(nullif(current_setting(''tv.farm_eff'', true), '''')::numeric, 1))');

-- ---- Ukrainian (written by scripts/l10n0190/gen.mjs) ----
-- Interface, patch notes and journal lines (9)
with t(k, uk, src) as (values
  ('Bigger packs for bigger groups', 'Більші зграї для більших загонів', 'Bigger packs for bigger groups'),
  ('Group Auto-Battle: a bigger group draws a bigger pack. For every hero past the first, one more monster of the land answers the call, one per turn from turn 2, with 60% of its health. What they pay is shared by the group, so a bigger group fights longer for a little more each.', 'Груповий автобій: більший загін приваблює більшу зграю. За кожного героя, крім першого, на поклик відгукується ще один монстр цієї землі, по одному за хід починаючи з 2-го, з 60% здоров’я. Нагорода за них ділиться між загоном, тож більший загін б’ється довше, а кожен отримує трохи більше.', 'Group Auto-Battle: a bigger group draws a bigger pack. For every hero past the first, one more monster of the land answers the call, one per turn from turn 2, with 60% of its health. What they pay is shared by the group, so a bigger group fights longer for a little more each.'),
  ('Group farming efficiency: in Group Auto-Battle, XP, gold and the chance of an item drop are multiplied by 0.95 for each hero in the group (0.95^n): 90% for two heroes, 86% for three, 77% for five, 60% for ten.', 'Ефективність групового фарму: у груповому автобою досвід, золото й шанс випадіння предмета множаться на 0,95 за кожного героя в загоні (0,95^n): 90% для двох героїв, 86% для трьох, 77% для п’ятьох, 60% для десяти.', 'Group farming efficiency: in Group Auto-Battle, XP, gold and the chance of an item drop are multiplied by 0.95 for each hero in the group (0.95^n): 90% for two heroes, 86% for three, 77% for five, 60% for ten.'),
  ('Hand-played party fights are not changed.', 'Бої загону вручну не змінилися.', 'Hand-played party fights are not changed.'),
  ('Your party fights this monster together again and again, by the party fight rules (+75% monster HP per extra hero, a second strike from 3 heroes). A bigger group draws a bigger pack: one more monster comes for every hero past the first. Each hero follows their own group role and strategy, set in the Party panel. It keeps going with everyone offline, until you stop it, fewer than two are left, the group is beaten, or nobody has opened the game for {0} hours.', 'Твій загін знову й знову б’ється з цим монстром разом, за правилами бою загону (+75% здоров’я монстра за кожного додаткового героя, другий удар від 3 героїв). Більший загін приваблює більшу зграю: за кожного героя, крім першого, приходить ще один монстр. Кожен герой діє за своєю груповою роллю й стратегією, заданими в панелі загону. Бій триває, навіть коли всі офлайн, доки ти його не зупиниш, не лишиться менше двох, загін не буде переможено або ніхто із загону не відкриватиме гру {0} год.', 'Your party fights this monster together again and again, by the party fight rules (+75% monster HP per extra hero, a second strike from 3 heroes). A bigger group draws a bigger pack: one more monster comes for every hero past the first. Each hero follows their own group role and strategy, set in the Party panel. It keeps going with everyone offline, until you stop it, fewer than two are left, the group is beaten, or nobody has opened the game for {0} hours.'),
  ('Everyone gets their own roll for drops, XP and 75% of the gold, times the group''s farming efficiency: 0.95 for each hero in the group ({0}% with {1} heroes). The same efficiency lowers the chance of a drop. Each member sees their own share in the Party panel and in their Auto-Battle summaries.', 'Кожен отримує власний кидок на здобич, досвід і 75% золота, помножені на ефективність фарму загону: 0,95 за кожного героя в загоні ({0}% для {1} героїв). Та сама ефективність знижує шанс випадіння предмета. Кожен учасник бачить свою частку в панелі загону та у своїх підсумках автобою.', 'Everyone gets their own roll for drops, XP and 75% of the gold, times the group''s farming efficiency: 0.95 for each hero in the group ({0}% with {1} heroes). The same efficiency lowers the chance of a drop. Each member sees their own share in the Party panel and in their Auto-Battle summaries.'),
  ('Changes count from the next fight. Everyone gets the same share whatever their role: XP, 75% of the gold and their own roll for drops, times 0.95 for each hero in the group.', 'Зміни діють з наступного бою. Кожен отримує однакову частку незалежно від ролі: досвід, 75% золота й власний кидок на здобич, помножені на 0,95 за кожного героя в загоні.', 'Changes count from the next fight. Everyone gets the same share whatever their role: XP, 75% of the gold and their own roll for drops, times 0.95 for each hero in the group.'),
  ('<strong>Bigger groups draw bigger packs.</strong> For every hero past the first, one more monster of the land (of the same pack where it has one) answers the call, one per turn from turn 2, with 60% of its health. What they pay is shared by the group (each hero gets their part of 60% of a kill), so a bigger group fights longer for a little more each. This comes on top of any pack the monster brings anyway. Bosses and two-phase monsters come alone.', '<strong>Більші загони приваблюють більші зграї.</strong> За кожного героя, крім першого, на поклик відгукується ще один монстр цієї землі (з тієї ж зграї, якщо вона там є), по одному за хід починаючи з 2-го, з 60% здоров’я. Нагорода за них ділиться між загоном (кожен герой отримує свою частину від 60% нагороди за вбивство), тож більший загін б’ється довше, а кожен отримує трохи більше. Це додається до зграї, яку монстр і так може привести. Боси й двофазні монстри приходять самі.', '<strong>Bigger groups draw bigger packs.</strong> For every hero past the first, one more monster of the land (of the same pack where it has one) answers the call, one per turn from turn 2, with 60% of its health. What they pay is shared by the group (each hero gets their part of 60% of a kill), so a bigger group fights longer for a little more each. This comes on top of any pack the monster brings anyway. Bosses and two-phase monsters come alone.'),
  ('<strong>Rewards are the same for every role</strong>: XP, 75% of the gold and your own roll for drops, with your auto-dismantle rules. All three are multiplied by the group''s <strong>farming efficiency</strong>, 0.95 for each hero in the group (0.95^n): 90% for two heroes, 86% for three, 77% for five, 60% for ten. The run panel shows what each member has earned, and each member gets their own Auto-Battle summary.', '<strong>Нагорода однакова для кожної ролі</strong>: досвід, 75% золота й власний кидок на здобич, з твоїми правилами авторозбору. Усе це множиться на <strong>ефективність фарму</strong> загону, 0,95 за кожного героя (0,95^n): 90% для двох героїв, 86% для трьох, 77% для п’ятьох, 60% для десяти. Панель забігу показує, що заробив кожен учасник, і кожен отримує власний підсумок автобою.', '<strong>Rewards are the same for every role</strong>: XP, 75% of the gold and your own roll for drops, with your auto-dismantle rules. All three are multiplied by the group''s <strong>farming efficiency</strong>, 0.95 for each hero in the group (0.95^n): 90% for two heroes, 86% for three, 77% for five, 60% for ten. The run panel shows what each member has earned, and each member gets their own Auto-Battle summary.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.25.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (1)
with t(k, uk, src) as (values
  ('l_group_pack_more', 'Загін із {0} героїв приваблює більшу зграю: підходять ще {1}.', 'A group of {0} draws a bigger pack: {1} more are coming.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.25.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
