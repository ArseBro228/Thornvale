-- v0.44.9: a companion no longer appears from nowhere.
--
-- hero_pets() gave a nameless "Companion" to every hero whose class has no pet as soon as the companion power stat was
-- above zero: a Siegewright by picking the specialization, anybody by an enchanted ring or Hunter's Pack. An Arcanist got a
-- Thornling the same way. Now:
--
-- * only a Ranger's wolf and a Rootcaller's Thornling come with the hero;
-- * with neither, companion power goes to the first hired companion at the hero's side (not for a Necromancer, whose
--   companion power is for summons). With nobody hired it only strengthens summons and machines, as before.
--
-- Fights under way keep what they started with. It may be run again.

create or replace function public.hero_pets(h jsonb) returns jsonb
language plpgsql immutable as $$
declare
  cls text := h ->> 'class';
  sub text := h ->> 'subclass';
  pet numeric := least(5, greatest(0, coalesce((h ->> 'pet')::numeric, 0)));
  mhp numeric := greatest(1, coalesce((h ->> 'max_hp')::numeric, 1));
  df numeric := greatest(0, coalesce((h ->> 'def')::numeric, 0));
  pid text; nm text; icon text; verb text; pw numeric; hpf numeric; hp int;
begin
  if cls = 'ranger' then
    pid := 'wolf'; icon := '🐺'; verb := 'bites';
    if sub = 'beastmaster' then
      nm := case when pet >= 0.3 then 'Alpha Wolf' else 'Grey Wolf' end; pw := 0.25; hpf := 0.50;
    else
      nm := 'Young Wolf'; pw := 0.12; hpf := 0.35;
    end if;
  elsif cls = 'arcanist' and sub = 'rootcaller' then
    pid := 'thornling'; icon := '🌿'; verb := 'lashes';
    nm := case when pet >= 0.3 then 'Elder Thornling' else 'Thornling' end; pw := 0.20; hpf := 0.45;
  else
    return '[]'::jsonb;   -- v0.44.9: companion power alone brings nobody
  end if;
  hp := greatest(1, least(1000000000, round(mhp * hpf)))::int;
  return jsonb_build_array(jsonb_build_object(
    'id', pid, 'name', nm, 'icon', icon, 'verb', verb, 'kind', 'companion',
    'hp', hp, 'max_hp', hp, 'power', round(pw + pet, 3),
    'def', least(100000, round(df * 0.5))::int, 'dtype', 'physical'));
end $$;

create or replace function public.hired_pets(cid uuid, h jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare lvl int; mhp numeric; atk numeric; df numeric; out jsonb := '[]'::jsonb; r record; lf numeric; hp int; fx jsonb; mu numeric;
        cls text; sub text; own numeric := 0;
begin
  select level, class, subclass into lvl, cls, sub from public.characters where id = cid;
  if lvl is null then return out; end if;
  mhp := greatest(1, coalesce((h ->> 'max_hp')::numeric, 1));
  atk := greatest(1, coalesce((h ->> 'atk')::numeric, 1));
  df := greatest(0, coalesce((h ->> 'def')::numeric, 0));
  -- v0.44.9: companion power of a hero with no wolf or Thornling. The battle for a land passes the bare stats, without it.
  if cls is distinct from 'necromancer' and public.hero_pets(jsonb_build_object('class', cls, 'subclass', sub)) = '[]'::jsonb
     and exists (select 1 from public.character_companions where character_id = cid and active) then
    own := least(5, greatest(0, coalesce((h ->> 'pet')::numeric, (select p.pet from public.perk_set(cid) p), 0)));
  end if;
  for r in select cc.id as cid2, cc.name as cname, cc.level as clevel, cc.rarity, cc.tree, cr.mult as rmult, m.*
             from public.character_companions cc
             join public.mercenaries m on m.id = cc.merc_id
             join public.companion_rarities cr on cr.id = cc.rarity
            where cc.character_id = cid and cc.active order by cc.id loop
    fx := public.companion_fx(r.tree);
    lf := least(1, (r.clevel + 5)::numeric / (lvl + 5));
    mu := r.rmult * (1 + public.fxn(fx, 'all_pct'));
    hp := greatest(1, least(1000000000, round(mhp * r.hp_share * lf * mu * greatest(0.1, 1 + public.fxn(fx, 'hp_pct')))))::int;
    out := out || jsonb_build_array(jsonb_build_object(
      'id', 'hired_' || r.cid2, 'name', r.cname, 'icon', r.icon, 'verb', r.verb, 'kind', 'companion', 'hired', true, 'merc', r.id,
      'role', r.role, 'cls', r.cls, 'rarity', r.rarity, 'hp', hp, 'max_hp', hp, 'power', round(r.atk_share * lf * mu + own, 3),
      'atk', least(1e9, round(atk * (r.atk_share * lf * mu * greatest(0, 1 + public.fxn(fx, 'atk_pct')) + own))),
      'def', least(100000, round(df * r.def_share * lf * mu * greatest(0, 1 + public.fxn(fx, 'def_pct'))))::int,
      'dtype', r.dmg_type,
      'heal', round(r.heal_pct * (1 + public.fxn(fx, 'heal_mult')) + public.fxn(fx, 'heal') * (1 + public.fxn(fx, 'heal_mult')), 4),
      'taunt', r.taunt or public.fxn(fx, 'wall') > 0,
      'leech', nullif(public.fxn(fx, 'leech'), 0),
      'fx', fx));
    own := 0;   -- once, however many stand beside the hero
  end loop;
  return out;
end $$;
revoke execute on function public.hired_pets(uuid, jsonb) from public, anon, authenticated;

-- ---- Ukrainian (written by npm run l10n -- 0384) ----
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
  ('<strong>Rootcaller</strong> Arcanists have a 🌿 <strong>Thornling</strong>, a creature of living vines (20% of your attack, HP 45% of yours), an <strong>Elder Thornling</strong> with Heart of the Grove.', 'Арканісти-<strong>кличники коріння</strong> мають 🌿 <strong>Терненя</strong>, істоту з живих лоз (20% твоєї атаки та 45% твого ОЗ), а із «Серцем гаю» це <strong>Старше терненя</strong>.', '<strong>Rootcaller</strong> Arcanists have a 🌿 <strong>Thornling</strong>, a creature of living vines (20% of your attack, HP 45% of yours), an <strong>Elder Thornling</strong> with Heart of the Grove.'),
  ('<strong>Companion power</strong> (from the skill tree, masteries, a specialization or enchanted jewelry) makes your wolf or Thornling hit harder. With neither, it goes to the hired companion at your side (a Necromancer''s stays with the summons). It also adds a fifth of its value to the damage of your summons and machines. It never brings a companion by itself.', '<strong>Сила супутника</strong> (з Дерева умінь, майстерностей, спеціалізації чи зачарованих прикрас) посилює удари твого вовка чи терненяти. Якщо немає ні того, ні іншого, вона дістається найнятому супутникові поруч із тобою (у некроманта вона лишається прикликаним істотам). Також вона додає п''яту частину свого значення до шкоди твоїх прикликаних істот і машин. Сама по собі вона ніколи не приводить супутника.', '<strong>Companion power</strong> (from the skill tree, masteries, a specialization or enchanted jewelry) makes your wolf or Thornling hit harder. With neither, it goes to the hired companion at your side (a Necromancer''s stays with the summons). It also adds a fifth of its value to the damage of your summons and machines. It never brings a companion by itself.'),
  ('Nobody Uninvited', 'Без непроханих гостей', 'Nobody Uninvited'),
  ('Fixed: a nameless companion could fight beside you although you had never hired one, and an Arcanist could get a Thornling without being a Rootcaller. Only a Ranger''s wolf, a Rootcaller''s Thornling, your hired companion and your summons fight for you now.', 'Виправлено: поруч із тобою міг битися безіменний супутник, якого ніхто не наймав, а Арканіст міг отримати Терненя, не будучи кличником коріння. Тепер за тебе б''ються лише вовк Слідопита, Терненя кличника коріння, твій найнятий супутник і прикликані істоти.', 'Fixed: a nameless companion could fight beside you although you had never hired one, and an Arcanist could get a Thornling without being a Rootcaller. Only a Ranger''s wolf, a Rootcaller''s Thornling, your hired companion and your summons fight for you now.'),
  ('Companion power no longer brings anybody by itself. Without a wolf or a Thornling it makes your hired companion hit harder (a Necromancer''s stays with the summons), and it still adds a fifth of its value to your summons and machines.', 'Сила супутника більше нікого не приводить сама. Без вовка чи терненяти вона посилює удари твого найнятого супутника (у некроманта вона лишається прикликаним істотам) і, як і раніше, додає п''яту частину свого значення твоїм прикликаним істотам і машинам.', 'Companion power no longer brings anybody by itself. Without a wolf or a Thornling it makes your hired companion hit harder (a Necromancer''s stays with the summons), and it still adds a fifth of its value to your summons and machines.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0384 migration'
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
