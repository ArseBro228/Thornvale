-- v0.43.8: more to choose in Auto-Dismantle, and tools can go.
--
-- A tempered piece and a piece with a heart were kept whatever the player set. A tool made with a handle is a tempered
-- piece, so most tools could never be taken apart. Both are now protections like the others: on unless the player
-- switches them off. New with them: keeping every tool, "Possible upgrades" looking at tools too, a rule condition for
-- the tier of a tool (tools have no item level), and tools that are found at work or in a chest go through
-- Auto-Dismantle like any other loot.
--
-- Safe to run again.

drop function if exists pg_temp.patch(regprocedure, text, text);
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---- One tool against another -----------------------------------------------------------------
-- What a tool does beside its tier: the lines of its shape (a better make gives more and takes no more, as in
-- shape_work) and the lines that were rolled, tempered or enchanted onto it.
create or replace function public.tool_lines(i public.inventory, t public.item_templates) returns jsonb
language sql stable set search_path = public as $$
  select coalesce(jsonb_object_agg(s.k, s.v), '{}'::jsonb) from (
    select x.k, sum(x.v) as v from (
      select e.key as k, e.value::numeric * case when e.value::numeric > 0 then public.quality_power(i.quality) else 1 end as v
        from jsonb_each_text(coalesce(t.mods, '{}'::jsonb)) e
      union all
      select e.key, e.value::numeric from jsonb_each_text(case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end) e) x
     group by x.k) s
$$;

/** Is tool a at least as good as tool b in every way: tier, quality, +N and every line? */
create or replace function public.tool_beats(a public.inventory, ta public.item_templates, b public.inventory, tb public.item_templates) returns boolean
language sql stable set search_path = public as $$
  select coalesce(ta.tool_tier, 0) >= coalesce(tb.tool_tier, 0)
     and public.quality_power(a.quality) >= public.quality_power(b.quality)
     and coalesce(a.upgrade, 0) >= coalesce(b.upgrade, 0)
     and not exists (select 1 from (select public.tool_lines(a, ta) as la, public.tool_lines(b, tb) as lb) x,
                                   lateral jsonb_object_keys(x.la || x.lb) n(k)
                      where coalesce((x.la ->> n.k)::numeric, 0) < coalesce((x.lb ->> n.k)::numeric, 0))
$$;

-- "Possible upgrades" for a tool: it stays unless the tool of its kind that the hero works with, or a copy in the bag,
-- is at least as good in every way. Of equal copies one stays. Null = nothing keeps it.
create or replace function public.tool_keep(cid uuid, i public.inventory, t public.item_templates) returns text
language plpgsql stable security definer set search_path = public as $$
declare w public.inventory; wt public.item_templates; has boolean;
begin
  select * into w from public.inventory where character_id = cid and equip_slot = 'tool_' || t.tool_kind limit 1;
  has := found;
  if has then
    select * into wt from public.item_templates where id = w.item_id;
    if public.tool_beats(w, wt, i, t) then return null; end if;
  end if;
  if exists (select 1 from public.inventory o join public.item_templates ot on ot.id = o.item_id
              where o.character_id = cid and o.id <> i.id and not o.equipped and o.equip_slot is null
                and ot.slot = 'tool' and ot.tool_kind = t.tool_kind
                and public.tool_beats(o, ot, i, t) and (o.id < i.id or not public.tool_beats(i, t, o, ot))) then
    return null;
  end if;
  return case when has then 'better' else 'empty slot' end;
end $$;

-- ---- The check ----------------------------------------------------------------------------------
select pg_temp.patch('public.auto_salvage_check(uuid, public.inventory, jsonb)',
  'if i.temper is not null then return', 'if i.temper is not null and coalesce((k ->> ''tempered'')::boolean, true) then return');
select pg_temp.patch('public.auto_salvage_check(uuid, public.inventory, jsonb)',
  'if i.heart is not null then return', 'if i.heart is not null and coalesce((k ->> ''hearted'')::boolean, true) then return');
select pg_temp.patch('public.auto_salvage_check(uuid, public.inventory, jsonb)',
  E'  if k ->> ''min_rarity'' is not null',
  E'  if t.slot = ''tool'' and coalesce((k ->> ''tools'')::boolean, false) then return jsonb_build_object(''keep'', ''tool''); end if;   /* v0438 */\n  if k ->> ''min_rarity'' is not null');
select pg_temp.patch('public.auto_salvage_check(uuid, public.inventory, jsonb)',
  E'  -- rules\n',
  E'  if t.slot = ''tool'' and coalesce((k ->> ''better'')::boolean, false) and public.tool_keep(cid, i, t) is not null then   /* v0438 */\n    return jsonb_build_object(''keep'', public.tool_keep(cid, i, t));\n  end if;\n  -- rules\n');
select pg_temp.patch('public.auto_salvage_check(uuid, public.inventory, jsonb)',
  E'    if ok then return jsonb_build_object(''rule'',',
  E'    if ok and (r ->> ''tool_tier_max'') is not null and (t.slot <> ''tool'' or coalesce(t.tool_tier, 1) > (r ->> ''tool_tier_max'')::int) then ok := false; end if;   /* v0438 */\n    if ok then return jsonb_build_object(''rule'',');

-- ---- Tools that are found -----------------------------------------------------------------------
-- No monster drops a tool: they are found at work and in the chests of dungeons. Those finds now go the way of other loot.
create or replace function public.auto_salvage_found(cid uuid, p_inv bigint) returns void
language plpgsql security definer set search_path = public as $$
declare cfg jsonb; i public.inventory; t public.item_templates; chk jsonb; y jsonb;
begin
  select auto_salvage into cfg from public.characters where id = cid;
  if not coalesce((cfg ->> 'on')::boolean, false) then return; end if;
  select * into i from public.inventory where id = p_inv and character_id = cid;
  chk := public.auto_salvage_check(cid, i, cfg);
  if chk ->> 'rule' is null then return; end if;
  select * into t from public.item_templates where id = i.item_id;
  begin
    y := public.dismantle_core(cid, i.id, true);
    perform public.write_log(cid, 'loot', format('Auto-dismantled %s (%s): %s.', public.inv_name(i, t), chk ->> 'rule', public.res_text(y)));
  exception when others then   -- the Resource Bag is full: the tool stays
    perform public.write_log(cid, 'info', format('Auto-dismantle could not take apart %s: %s', public.inv_name(i, t), sqlerrm));
  end;
end $$;

select pg_temp.patch('public.tool_find_gather(uuid, integer, integer, numeric)',
  'you find a forgotten tool: %s.'', public.inv_name(inv, t)));',
  E'you find a forgotten tool: %s.'', public.inv_name(inv, t)));\n  perform public.auto_salvage_found(cid, inv_id);  /* v0438 */');
select pg_temp.patch('public.tool_find_chest(uuid, integer, integer)',
  'lies a well-kept tool: %s.'', public.inv_name(inv, t)));',
  E'lies a well-kept tool: %s.'', public.inv_name(inv, t)));\n  perform public.auto_salvage_found(cid, inv_id);  /* v0438 */');

revoke all on function public.tool_lines(public.inventory, public.item_templates),
  public.tool_beats(public.inventory, public.item_templates, public.inventory, public.item_templates),
  public.tool_keep(uuid, public.inventory, public.item_templates), public.auto_salvage_found(uuid, bigint) from public, anon, authenticated;
-- ---- Ukrainian (written by npm run l10n -- 0373) ----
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

-- Interface, patch notes and journal lines (27)
with t(k, uk, src) as (values
  ('Tempered items', 'Загартовані предмети', 'Tempered items'),
  ('many tools are tempered: untick to take them apart too, and half of the temper''s material comes back', 'багато інструментів загартовані: зніми позначку, щоб розбирати і їх; половина матеріалу гарту повертається', 'many tools are tempered: untick to take them apart too, and half of the temper''s material comes back'),
  ('Items with a heart', 'Предмети з серцем', 'Items with a heart'),
  ('taken apart, a heart is saved one time in two', 'під час розбирання серце зберігається в половині випадків', 'taken apart, a heart is saved one time in two'),
  ('keeps every pickaxe, rod, needle and other tool', 'лишає всі кайла, вудки, голки та інші інструменти', 'keeps every pickaxe, rod, needle and other tool'),
  ('gear you can wear now that is better than what you wear, or may be: when in doubt it stays (also what fills an empty slot); weapons only of the kind you fight with; only the best copy. A tool stays unless the one you work with, or a copy in your bag, is at least as good in every way', 'спорядження, яке ти вже можеш вдягнути і яке краще за вдягнене або може бути кращим: якщо є сумнів, річ лишається (також те, що займе порожнє місце); зброя лише того виду, яким ти б’єшся; лише найкращий екземпляр. Інструмент лишається, хіба що той, яким ти працюєш, або інший у сумці нічим не гірший за нього', 'gear you can wear now that is better than what you wear, or may be: when in doubt it stays (also what fills an empty slot); weapons only of the kind you fight with; only the best copy. A tool stays unless the one you work with, or a copy in your bag, is at least as good in every way'),
  ('Pick what to dismantle and it is taken apart the moment it drops, even with a full bag, and the materials go to your Resource Bag. Locked and worn gear is never touched.', 'Вибери, що розбирати, і воно розбиратиметься одразу, як випаде, навіть коли сумка повна, а матеріали підуть у твою сумку ресурсів. Заблоковані та вдягнені предмети ніколи не чіпаються.', 'Pick what to dismantle and it is taken apart the moment it drops, even with a full bag, and the materials go to your Resource Bag. Locked and worn gear is never touched.'),
  ('Your rarity protection below keeps {0} and better, so {1}', 'Захист за рідкістю нижче залишає «{0}» і краще, тому {1}', 'Your rarity protection below keeps {0} and better, so {1}'),
  ('only Junk is dismantled.', 'розбирається лише мотлох.', 'only Junk is dismantled.'),
  ('only Junk to {0} is dismantled.', 'розбирається лише від мотлоху до «{0}».', 'only Junk to {0} is dismantled.'),
  ('Let {0} go too', 'Розбирати й «{0}»', 'Let {0} go too'),
  ('Tools up to Rare', 'Інструменти до «Рідкісний»', 'Tools up to Rare'),
  ('Tool tier', 'Ранг інструмента', 'Tool tier'),
  ('Up to', 'Не вище', 'Up to'),
  ('Only tools of this tier or lower. Tools have no item level, so this is how a rule tells old tools from new ones.', 'Лише інструменти цього рангу чи нижчого. Інструменти не мають рівня предмета, тож саме за рангом правило відрізняє старі від нових.', 'Only tools of this tier or lower. Tools have no item level, so this is how a rule tells old tools from new ones.'),
  ('of tier {0} or lower', 'рангу {0} чи нижчого', 'of tier {0} or lower'),
  ('Tool tier {0} or lower', 'Ранг інструмента: {0} чи нижчий', 'Tool tier {0} or lower'),
  ('a tool', 'інструмент', 'a tool'),
  ('A piece has one temper. A new one takes the place of the old. Dismantling gives half of the temper''s material back. Auto-dismantle leaves a tempered piece alone unless you untick <strong>Tempered items</strong> in its settings.', 'Річ має один гарт. Новий заступає старий. Розбирання повертає половину матеріалу гарту. Авторозбирання не чіпає загартованої речі, доки в його налаштуваннях стоїть позначка <strong>Загартовані предмети</strong>.', 'A piece has one temper. A new one takes the place of the old. Dismantling gives half of the temper''s material back. Auto-dismantle leaves a tempered piece alone unless you untick <strong>Tempered items</strong> in its settings.'),
  ('<strong>One piece, one heart.</strong> A new one takes the place of the old, and the old one is lost. Dismantling a piece saves its heart one time in two. The orders of the town leave such pieces alone, and so does auto-dismantle unless you untick <strong>Items with a heart</strong>.', '<strong>Одна річ, одне серце.</strong> Нове заступає старе, а старе втрачається. Розбирання речі зберігає її серце в половині випадків. Замовлення міста таких речей не чіпають, і авторозбирання теж, доки стоїть позначка <strong>Предмети з серцем</strong>.', '<strong>One piece, one heart.</strong> A new one takes the place of the old, and the old one is lost. Dismantling a piece saves its heart one time in two. The orders of the town leave such pieces alone, and so does auto-dismantle unless you untick <strong>Items with a heart</strong>.'),
  ('<strong>Auto-dismantle</strong> (Hero tab, the 🔨 strip at the top of your bag): loot that matches your settings is taken apart the moment it drops, even with a full bag, and the materials go to your Resource Bag. <strong>Simple</strong> mode is one choice, "dismantle new drops up to" Junk, Common, Uncommon or Rare, with two optional limits (only plain items with no bonus lines; only items 5+ levels below you). <strong>Rules</strong> mode lets you write up to 12 rules, each read as a sentence ("Dismantle Uncommon or worse that are 5+ levels below me"); a rule can look at rarity, quality, slot, weapon type, armor type, item level, levels below yours, tool tier, bonus lines, gear you can''t wear yet and the name. A drop goes if <em>any</em> rule matches. <strong>Never dismantle</strong> always wins: enchanted items, tempered items and items with a heart (all three kept unless you untick them), all tools if you tick <strong>Tools</strong>, a rarity and better (Epic by default), possible upgrades (gear you can wear now that beats what you wear, only of the weapon kind you fight with, only the best copy; a tool stays unless the one you work with, or a copy in your bag, is at least as good in every way), shields with Spikes, items with many bonus lines, and bonuses you pick. Locked and worn items are never touched. Tools you find while gathering or in a dungeon chest go through auto-dismantle like any drop. <strong>Your bag right now</strong> shows what your settings would take and why the rest stays, and can dismantle exactly those items at once. Every change saves at once with a short Undo; a rule you edit goes live when you press Save rule.', '<strong>Авторозбирання</strong> (вкладка «Герой», смужка 🔨 угорі сумки): здобич, що підходить під твої налаштування, розбирається одразу, як випаде, навіть коли сумка повна, а матеріали йдуть у сумку ресурсів. <strong>Простий</strong> режим це один вибір, «розбирати нову здобич до»: мотлох, звичайний, незвичайний чи рідкісний, з двома необов’язковими обмеженнями (лише прості предмети без бонусних рядків; лише предмети на 5+ рівнів нижчі за твій). У режимі <strong>Правила</strong> можна скласти до 12 правил, кожне читається як речення («Розбирати незвичайне й гірше, що на 5+ рівнів нижче за мене»); правило може дивитися на рідкість, якість, комірку, вид зброї, тип броні, рівень предмета, на скільки рівнів він нижчий за твій, ранг інструмента, бонусні рядки, спорядження, яке ти ще не можеш вдягнути, і назву. Здобич розбирається, якщо підходить <em>будь-яке</em> правило. <strong>Ніколи не розбирати</strong> завжди сильніше: зачаровані предмети, загартовані предмети й предмети з серцем (усі три лишаються, доки не знімеш позначку), усі інструменти, якщо позначиш <strong>Інструменти</strong>, певна рідкість і краще (типово «Епічний»), можливі покращення (спорядження, яке ти вже можеш вдягнути і яке краще за вдягнене, зброя лише того виду, яким ти б’єшся, лише найкращий екземпляр; інструмент лишається, хіба що той, яким ти працюєш, або інший у сумці нічим не гірший), щити з шипами, предмети з багатьма бонусними рядками та обрані тобою бонуси. Заблоковані та вдягнені предмети ніколи не чіпаються. Інструменти, знайдені під час збирання чи в скрині підземелля, проходять авторозбирання, як і будь-яка здобич. <strong>Твоя сумка зараз</strong> показує, що забрали б твої налаштування і чому лишається решта, і може одразу розібрати саме ці предмети. Кожна зміна зберігається одразу, її можна ненадовго скасувати; змінене правило набуває чинності після натискання «Зберегти правило».', '<strong>Auto-dismantle</strong> (Hero tab, the 🔨 strip at the top of your bag): loot that matches your settings is taken apart the moment it drops, even with a full bag, and the materials go to your Resource Bag. <strong>Simple</strong> mode is one choice, "dismantle new drops up to" Junk, Common, Uncommon or Rare, with two optional limits (only plain items with no bonus lines; only items 5+ levels below you). <strong>Rules</strong> mode lets you write up to 12 rules, each read as a sentence ("Dismantle Uncommon or worse that are 5+ levels below me"); a rule can look at rarity, quality, slot, weapon type, armor type, item level, levels below yours, tool tier, bonus lines, gear you can''t wear yet and the name. A drop goes if <em>any</em> rule matches. <strong>Never dismantle</strong> always wins: enchanted items, tempered items and items with a heart (all three kept unless you untick them), all tools if you tick <strong>Tools</strong>, a rarity and better (Epic by default), possible upgrades (gear you can wear now that beats what you wear, only of the weapon kind you fight with, only the best copy; a tool stays unless the one you work with, or a copy in your bag, is at least as good in every way), shields with Spikes, items with many bonus lines, and bonuses you pick. Locked and worn items are never touched. Tools you find while gathering or in a dungeon chest go through auto-dismantle like any drop. <strong>Your bag right now</strong> shows what your settings would take and why the rest stays, and can dismantle exactly those items at once. Every change saves at once with a short Undo; a rule you edit goes live when you press Save rule.'),
  ('Spare Tools', 'Зайві інструменти', 'Spare Tools'),
  ('Auto-dismantle can now take your tools apart. It always kept tempered pieces, which many tools are. There is now a Tempered items tick under Never dismantle: it is on as before, so untick it to let them go.', 'Авторозбирання тепер може розбирати інструменти. Воно завжди лишало загартовані речі, а багато інструментів саме такі. У розділі «Ніколи не розбирати» тепер є позначка «Загартовані предмети»: вона стоїть, як і було, тож зніми її, щоб вони розбиралися.', 'Auto-dismantle can now take your tools apart. It always kept tempered pieces, which many tools are. There is now a Tempered items tick under Never dismantle: it is on as before, so untick it to let them go.'),
  ('Two more ticks there: Items with a heart, on as before, and Tools, which keeps every tool. Possible upgrades now looks at tools too: a tool stays unless one at hand is at least as good in every way.', 'Там же ще дві позначки: «Предмети з серцем» (стоїть, як і було) та «Інструменти», яка лишає всі інструменти. «Можливі покращення» тепер зважають і на інструменти: інструмент лишається, хіба що інший, який маєш, нічим не гірший.', 'Two more ticks there: Items with a heart, on as before, and Tools, which keeps every tool. Possible upgrades now looks at tools too: a tool stays unless one at hand is at least as good in every way.'),
  ('Tools you find while gathering or in a dungeon chest are now dismantled like other loot, when your rules take them.', 'Інструменти, знайдені під час збирання чи в скрині підземелля, тепер розбираються, як і інша здобич, якщо підходять під твої правила.', 'Tools you find while gathering or in a dungeon chest are now dismantled like other loot, when your rules take them.'),
  ('A rule can now ask for a tool''s tier, and there is a ready-made rule for tools up to Rare.', 'Правило тепер може зважати на ранг інструмента, і є готове правило для інструментів до «Рідкісний».', 'A rule can now ask for a tool''s tier, and there is a ready-made rule for tools up to Rare.'),
  ('When your rarity protection keeps something the Simple level would dismantle, the window now says so, with a button that lets it go.', 'Коли захист за рідкістю лишає те, що мав би розібрати простий режим, вікно тепер про це каже й має кнопку, яка це дозволяє.', 'When your rarity protection keeps something the Simple level would dismantle, the window now says so, with a button that lets it go.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0373 migration'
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
