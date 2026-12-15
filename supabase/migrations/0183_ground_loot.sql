-- v0.25.1 "Full bag drops lie on the ground": loot that does not fit in a full bag lies on the ground where
-- the hero fought, for the usual 30 minutes (ground_ttl), instead of vanishing. Arsen (2026-12-15): "Items don't
-- seem to drop and remain on the ground for a while." Until now a drop that did not fit was deleted outright,
-- although the Auto-Battle summary said it "stayed on the ground".
--
-- * ground_leave(cid, inv_id): moves a bag row onto the ground at the hero's place, marked "left" (bag full).
--   At most 30 such finds of one hero lie in one place; older ones crumble first.
-- * battle_conclude: with a full bag and auto-dismantle off, the drop is still rolled (it used to be skipped);
--   the battle_auto_salvage trigger then leaves it on the ground.
-- * battle_auto_salvage / auto_ff_wins (offline fast-forward): "left behind" now means "on the ground".
--   Fast-forward rolls at most 30 such finds; any beyond that are lost as before.
-- * ground_here() also says whether a find was left because the bag was full.
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

alter table public.ground_items add column if not exists left_full boolean not null default false;

create or replace function public.ground_left_cap() returns int language sql immutable as $$ select 30 $$;

create or replace function public.ground_leave(cid uuid, p_inv bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; i public.inventory; t public.item_templates;
begin
  select * into c from public.characters where id = cid;
  select * into i from public.inventory where id = p_inv and character_id = cid;
  if c.id is null or i.id is null then return; end if;
  select * into t from public.item_templates where id = i.item_id;
  update public.character_runes set socketed_in = null where socketed_in = i.id;
  delete from public.ground_items where expires_at < now();
  insert into public.ground_items (id, zone_id, item, item_id, name, rarity, dropped_by, dropper, expires_at, left_full)
  values (i.id, c.location, to_jsonb(i), i.item_id, public.inv_name(i, t), coalesce(i.rarity, t.rarity), c.id, c.name,
          now() + public.ground_ttl(), true)
  on conflict (id) do nothing;
  delete from public.inventory where id = i.id;
  -- Keep the place tidy: only the newest finds of one hero's full bag stay.
  delete from public.ground_items g
   where g.dropped_by = cid and g.zone_id = c.location and g.left_full
     and g.id not in (select g2.id from public.ground_items g2
                       where g2.dropped_by = cid and g2.zone_id = c.location and g2.left_full
                       order by g2.dropped_at desc, g2.id desc limit public.ground_left_cap());
end $$;
revoke all on function public.ground_leave(uuid, bigint) from public, anon, authenticated;

-- A full bag no longer skips the drop: it is rolled, and the trigger below leaves it on the ground.
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  E'    if loot.id is not null and public.bag_used(c.id) >= public.bag_capacity(c.id) and not coalesce((c.auto_salvage ->> ''on'')::boolean, false) then\n      perform public.write_log(c.id, ''info'', format(''Your bag is full, so you leave the %s behind.'', loot.name));\n      loot := null;\n    end if;\n',
  E'    /* v02501: a drop that does not fit is rolled anyway; battle_auto_salvage leaves it on the ground */\n');

select pg_temp.patch('public.battle_auto_salvage()'::regprocedure,
  E'    delete from public.inventory where id = i.id;\n    perform public.write_log(new.character_id, ''info'', format(''Your bag is full, so you leave the %s behind.'', public.inv_name(i, t)));\n    perform set_config(''tv.loot_fate'', jsonb_build_object(''fate'', ''left'', ''why'', ''bag full'', ''name'', public.inv_name(i, t), ''rarity'', i.rarity)::text, true);',
  E'    perform public.ground_leave(new.character_id, i.id);\n    perform public.write_log(new.character_id, ''info'', format(''Your bag is full, so the %s stays on the ground here for 30 minutes.'', public.inv_name(i, t)));\n    perform set_config(''tv.loot_fate'', jsonb_build_object(''fate'', ''left'', ''why'', ''bag full'', ''ground'', true, ''name'', public.inv_name(i, t), ''rarity'', coalesce(i.rarity, t.rarity))::text, true);');

-- The session's item entry keeps the "on the ground" mark.
select pg_temp.patch('public.auto_session_fight()'::regprocedure,
  E'''why'', f ->> ''why'', ''rule'', f ->> ''rule'',',
  E'''why'', f ->> ''why'', ''ground'', (f ->> ''ground'')::boolean, ''rule'', f ->> ''rule'',');

-- Offline fast-forward: the same, for up to ground_left_cap() finds per catch-up.
select pg_temp.patch('public.auto_ff_wins(uuid,bigint,text,integer,numeric)'::regprocedure,
  E'    if not salv and bag_now >= bag_cap then\n      left_n := left_n + 1;',
  E'    if not salv and bag_now >= bag_cap and left_n >= public.ground_left_cap() then   /* v02501 */\n      left_n := left_n + 1;');
select pg_temp.patch('public.auto_ff_wins(uuid,bigint,text,integer,numeric)'::regprocedure,
  E'    if fate = ''kept'' and bag_now >= bag_cap then\n      delete from public.inventory where id = inv.id;\n      fate := ''left''; why := ''bag full''; left_n := left_n + 1;\n    end if;',
  E'    if fate = ''kept'' and bag_now >= bag_cap then\n      if left_n < public.ground_left_cap() then\n        perform public.ground_leave(cid, inv.id);\n        found := found || jsonb_strip_nulls(jsonb_build_object(''id'', tpl.id, ''name'', nm, ''rarity'', rar, ''slot'', tpl.slot,\n                   ''salvaged'', false, ''fate'', ''left'', ''why'', ''bag full'', ''ground'', true, ''monster'', m.name));\n        left_n := left_n + 1;\n        continue;\n      end if;\n      delete from public.inventory where id = inv.id;\n      fate := ''left''; why := ''bag full''; left_n := left_n + 1;\n    end if;');
select pg_temp.patch('public.auto_ff_wins(uuid,bigint,text,integer,numeric)'::regprocedure,
  E'    perform public.write_log(cid, ''info'', format(''Your bag was full, so %s finds were left behind.'', left_n));',
  E'    perform public.write_log(cid, ''info'', format(''Your bag was full, so %s finds were left on the ground here. They lie there for 30 minutes.'', least(left_n, public.ground_left_cap())));\n    if left_n > public.ground_left_cap() then\n      perform public.write_log(cid, ''info'', format(''%s more finds did not fit and were lost.'', left_n - public.ground_left_cap()));\n    end if;');

create or replace function public.ground_here() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', g.id, 'item_id', g.item_id, 'name', g.name, 'rarity', g.rarity, 'dropper', g.dropper,
           'mine', g.dropped_by = c.id, 'dropped_at', g.dropped_at, 'expires_at', g.expires_at,
           'left_full', g.left_full,
           'quality', g.item ->> 'quality', 'enchanted', coalesce((g.item ->> 'enchanted')::boolean, false),
           'upgrade', coalesce((g.item ->> 'upgrade')::int, 0),
           'bonus', case when jsonb_typeof(g.item -> 'bonus') = 'object' then g.item -> 'bonus' else '{}'::jsonb end,
           'quality_mult', (g.item ->> 'quality_mult')::numeric,
           'durability', (g.item ->> 'durability')::int, 'max_durability', (g.item ->> 'max_durability')::int)
         order by g.dropped_at desc), '[]'::jsonb)
    from public.my_character() c join public.ground_items g on g.zone_id = c.location and g.expires_at > now()
$$;
grant execute on function public.ground_here() to authenticated;

-- Ukrainian for the new texts of v0.25.1 (interface, guide, patch notes, journal lines).
with t(k, uk) as (values
  ('Items lying here: anyone in this place can pick them up',
   'Речі, що лежать тут: будь-хто в цьому місці може їх підняти'),
  ('You see what lies here once you stand here',
   'Побачиш, що тут лежить, коли стоятимеш тут'),
  ('dismantled',
   'розібрано'),
  ('on the ground',
   'на землі'),
  ('Last drop:',
   'Остання здобич:'),
  ('✓ {0} kept',
   '✓ {0} залишено'),
  ('🔨 {0} dismantled',
   '🔨 {0} розібрано'),
  ('⤓ {0} on the ground',
   '⤓ {0} на землі'),
  ('dismantled by the rule "{0}"',
   'розібрано правилом «{0}»'),
  ('bag full: on the ground here for 30 minutes',
   'сумка повна: лежить тут на землі 30 хвилин'),
  ('bag full: left behind',
   'сумка повна: залишено'),
  ('kept in your bag',
   'залишено в сумці'),
  ('Your bag was full, so {0} {1} that no rule dismantles stayed on the ground where you fought. They lie there for 30 minutes: open the Ground tab of that place to pick them up.',
   'Твоя сумка була повна, тож {0} {1}, яких не розбирає жодне правило, залишилися на землі там, де ти бився. Вони лежать там 30 хвилин: відкрий вкладку «Земля» того місця, щоб їх підняти.'),
  ('⤓ On the ground',
   '⤓ На землі'),
  ('Nothing lies on the ground here. A drop that does not fit in a full bag lands here for 30 minutes, and so does anything a hero drops with ⤓.',
   'Тут на землі нічого не лежить. Здобич, що не влазить у повну сумку, падає сюди на 30 хвилин, як і все, що герой кидає через ⤓.'),
  ('your bag was full',
   'твоя сумка була повна'),
  ('{0}''s bag was full',
   'сумка героя {0} була повна'),
  ('A drop that does not fit in a full item bag lands on the ground where you fought and lies there for 30 minutes (the place''s Ground tab shows how many); make room and pick it up. Sell at the Junk Dealer, dismantle (🔨), turn on auto-dismantle, wear a bigger backpack, ride a horse, or raise Strength (1 slot per 5).',
   'Здобич, що не влазить у повну сумку для речей, падає на землю там, де ти бився, і лежить там 30 хвилин (вкладка «Земля» цього місця показує, скільки її); звільни місце й підніми її. Продавай Торговцю мотлохом, розбирай (🔨), увімкни авторозбирання, носи більший рюкзак, їдь верхи або підвищ Силу (1 місце за кожні 5).'),
  ('<strong>Session summary:</strong> from the moment you turn Auto-Battle on until it stops (you stop it, a defeat stops it, or you switch monster) the game keeps a tally: fights won and lost, XP, gold won and lost, every item that dropped (by rarity, and whether auto-dismantle took it apart) and every material and essence that went into your Resource Bag. When the session ends, even while you were away, the summary pops up over the map. Each drop is marked <strong>In your bag</strong> (with what kept it: no rule matched, kept by rarity, better than worn...), <strong>🔨 Dismantled</strong> (with the rule that did it) or <strong>⤓ On the ground</strong> (bag full: it lies where you fought for 30 minutes; a night away leaves at most the last 30 there). Auto-dismantle runs on the server for every Auto-Battle fight, also the ones fought while you were away, and a full bag doesn''t stop it. While it runs, the Auto card on the map and the Auto-Battle window (tap the status line) show the totals so far and the latest drops, each marked 🔨 dismantled, ⤓ on the ground or kept, with the last drop''s fate spelled out; tap <strong>summary</strong> for the full list.',
   '<strong>Підсумок сесії:</strong> з моменту, коли ти вмикаєш автобій, і доки він не зупиниться (ти зупиняєш його, поразка зупиняє його або ти змінюєш монстра), гра веде облік: виграні й програні бої, досвід, вигране й втрачене золото, кожна річ, що випала (за рідкісністю і чи розібрало її авторозбирання), і кожен матеріал та есенція, що потрапили до твоєї сумки ресурсів. Коли сесія закінчується, навіть поки тебе не було, підсумок з''являється над мапою. Кожна здобич позначена <strong>У сумці</strong> (з тим, що її зберегло: жодне правило не підійшло, збережено за рідкісністю, краще за вдягнене...), <strong>🔨 Розібрано</strong> (з правилом, яке це зробило) або <strong>⤓ На землі</strong> (сумка повна: лежить там, де ти бився, 30 хвилин; ніч відсутності залишає там щонайбільше останні 30). Авторозбирання працює на сервері для кожного бою автобою, також тих, що відбулися без тебе, і повна сумка його не зупиняє. Поки воно працює, картка автобою на мапі та вікно автобою (торкнися рядка стану) показують підсумки на цю мить і останню здобич, кожна позначена 🔨 розібрано, ⤓ на землі або залишено, а доля останньої здобичі описана словами; торкнися <strong>підсумок</strong>, щоб побачити весь список.'),
  ('Full bag drops lie on the ground',
   'Здобич із повної сумки лежить на землі'),
  ('Loot that does not fit in a full bag no longer vanishes: it lands on the ground where you fought and lies there for 30 minutes, for you (or anyone there) to pick up. This works in hand-played fights, in Auto-Battle and in the fast-forward after time away (at most the last 30 finds of one hero stay in one place).',
   'Здобич, що не влазить у повну сумку, більше не зникає: вона падає на землю там, де ти бився, і лежить там 30 хвилин, щоб ти (або будь-хто там) міг її підняти. Це працює в боях уручну, в автобою і в перемотуванні після відсутності (в одному місці залишаються щонайбільше останні 30 знахідок одного героя).'),
  ('The Ground tab of a place shows how many items lie there, says when the ground is empty, and marks finds a full bag left behind.',
   'Вкладка «Земля» місця показує, скільки речей там лежить, каже, коли там порожньо, і позначає знахідки, які залишила повна сумка.'),
  ('Auto-Battle shows again what auto-dismantle did with each drop while it runs: on the Auto card and in the Auto-Battle window every recent drop is marked 🔨 dismantled, ⤓ on the ground or kept, the last drop''s fate is spelled out (with the rule that took it apart), and a line counts kept, dismantled and on the ground.',
   'Автобій знову показує під час роботи, що авторозбирання зробило з кожною здобиччю: на картці автобою та у вікні автобою кожна нещодавня здобич позначена 🔨 розібрано, ⤓ на землі або залишено, доля останньої здобичі описана словами (з правилом, яке її розібрало), а рядок рахує залишене, розібране й те, що на землі.'),
  ('{0} more finds did not fit and were lost.',
   'Ще {0} знахідок не влізли й пропали.'),
  ('Your bag is full, so the {0} stays on the ground here for 30 minutes.',
   'Твоя сумка повна, тож {0} лежить тут на землі 30 хвилин.'),
  ('Your bag was full, so {0} finds were left on the ground here. They lie there for 30 minutes.',
   'Твоя сумка була повна, тож {0} знахідок залишилися тут на землі. Вони лежать там 30 хвилин.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.k, 'v0.25.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
