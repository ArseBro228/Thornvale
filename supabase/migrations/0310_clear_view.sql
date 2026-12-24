-- v0.40.3: trades by hand with every material, and the Ukrainian of the clearer screens.
-- Runs in one transaction and may be run again.

-- The number after "dish:" is read for dishes only. Read for every key, "essence_16" and other long names could stop the
-- trade with a database error, depending on the plan the database chose.
create or replace function public.trade_goods_missing(cid uuid, g jsonb)
 returns text language sql stable security definer set search_path to 'public'
as $function$
  select string_agg(coalesce(d.name, r.name, e.key), ', ' order by e.key)
    from jsonb_each_text(coalesce(g, '{}'::jsonb)) e
    left join public.dishes d on d.id = case when e.key like 'dish:%' then nullif(substr(e.key, 6), '')::bigint end
    left join public.resources r on e.key not like 'dish:%' and r.id = e.key
   where case when e.key like 'dish:%'
              then coalesce((select cd.qty from public.character_dishes cd where cd.character_id = cid and cd.dish_id = d.id), 0) < e.value::int
              else r.id is null or coalesce((select cr.qty from public.character_resources cr where cr.character_id = cid and cr.resource_id = r.id), 0) < e.value::int end
$function$;

create or replace function public.trade_goods_json(g jsonb)
 returns json language sql stable security definer set search_path to 'public'
as $function$
  select coalesce(json_agg(x.j order by x.kind, x.name), '[]'::json) from (
    select 0 kind, r.name, json_build_object('key', e.key, 'kind', 'res', 'id', r.id, 'name', r.name, 'tier', r.tier, 'rkind', r.kind,
                                             'qty', e.value::int, 'value', r.value) j
      from jsonb_each_text(coalesce(g, '{}'::jsonb)) e join public.resources r on r.id = e.key
    union all
    select 1, d.name, json_build_object('key', e.key, 'kind', 'dish', 'id', d.id, 'name', d.name, 'name_parts', d.name_parts,
                                        'tier', d.tier, 'drink', d.drink, 'quality', d.quality, 'qty', e.value::int)
      from jsonb_each_text(coalesce(g, '{}'::jsonb)) e
      join public.dishes d on d.id = case when e.key like 'dish:%' then nullif(substr(e.key, 6), '')::bigint end
  ) x
$function$;
revoke all on function public.trade_goods_missing(uuid, jsonb), public.trade_goods_json(jsonb) from public, anon, authenticated;

-- ---- Ukrainian (written by scripts/l10n0310/gen.mjs) ----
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

-- Interface, patch notes and journal lines (39)
with t(k, uk, src) as (values
  ('Delete', 'Видалити', 'Delete'),
  ('Switch', 'Перейти', 'Switch'),
  ('Change path', 'Змінити шлях', 'Change path'),
  ('Part ways', 'Розлучитися', 'Part ways'),
  ('Break it', 'Розбити', 'Break it'),
  ('Hand over', 'Передати', 'Hand over'),
  ('Proclaim', 'Проголосити', 'Proclaim'),
  ('Break up', 'Розібрати', 'Break up'),
  ('Set sail', 'Відплисти', 'Set sail'),
  ('Declare it', 'Оголосити', 'Declare it'),
  ('Change class', 'Змінити клас', 'Change class'),
  ('Eight lands joined by roads and a Royal charter (a Guild Hall upgrade) can become a kingdom of your own.', 'Вісім земель, поєднаних дорогами, і королівська грамота (покращення залу гільдії) можуть стати вашим власним королівством.', 'Eight lands joined by roads and a Royal charter (a Guild Hall upgrade) can become a kingdom of your own.'),
  ('Your guild holds no land yet. Take one in a siege: eight lands joined by roads can become a kingdom of your own.', 'Ваша гільдія ще не має земель. Здобудьте першу в облозі: вісім земель, поєднаних дорогами, можуть стати вашим власним королівством.', 'Your guild holds no land yet. Take one in a siege: eight lands joined by roads can become a kingdom of your own.'),
  ('Empty. Tap the ingredients to add them.', 'Порожньо. Торкніться інгредієнтів, щоб додати їх.', 'Empty. Tap the ingredients to add them.'),
  ('Party ({0}/{1})', 'Загін ({0}/{1})', 'Party ({0}/{1})'),
  ('Remove {0} from the party?', 'Вилучити {0} із загону?', 'Remove {0} from the party?'),
  ('nothing', 'нічого', 'nothing'),
  ('You give: {0}', 'Ви даєте: {0}', 'You give: {0}'),
  ('you get: {0}', 'ви отримуєте: {0}', 'you get: {0}'),
  ('You wear it already: put it on once more, and the quest is done.', 'Ви вже вдягли його: вдягніть ще раз, і завдання виконано.', 'You wear it already: put it on once more, and the quest is done.'),
  ('Clear View', 'Усе на видноті', 'Clear View'),
  ('On a phone your own health and mana now stay in sight in every fight: they stand right above the skill bar.', 'На телефоні ваші здоров''я та мана тепер завжди перед очима в бою: вони стоять просто над панеллю вмінь.', 'On a phone your own health and mana now stay in sight in every fight: they stand right above the skill bar.'),
  ('When a fight ends, the result and the way back to the map stand right under the scene, and the log stays at the last blow.', 'Коли бій закінчено, результат і шлях назад до мапи стоять одразу під сценою, а журнал лишається на останньому ударі.', 'When a fight ends, the result and the way back to the map stand right under the scene, and the log stays at the last blow.'),
  ('Duels on a phone have the same skill bar and the same big buttons as every other fight.', 'Дуелі на телефоні мають таку саму панель умінь і такі самі великі кнопки, як і будь-який інший бій.', 'Duels on a phone have the same skill bar and the same big buttons as every other fight.'),
  ('The browser''s Back button closes the open window instead of leaving the game, and after a reload you are back on the screen you were on.', 'Кнопка «Назад» у браузері закриває відкрите вікно, а не всю гру, а після перезавантаження ви знову на тому самому екрані.', 'The browser''s Back button closes the open window instead of leaving the game, and after a reload you are back on the screen you were on.'),
  ('You can play a whole fight with the keyboard alone, and screen readers now read out the fight log, the result and the messages of the game.', 'Цілий бій можна провести самою клавіатурою, а програми для читання з екрана тепер озвучують журнал бою, його результат і повідомлення гри.', 'You can play a whole fight with the keyboard alone, and screen readers now read out the fight log, the result and the messages of the game.'),
  ('Escape in a fight puts it away to the map, like "Hide to map". The fight goes on; one press brings it back.', 'Escape у бою згортає його до мапи, так само як кнопка над боєм. Бій триває, і одним натисканням ви до нього повертаєтеся.', 'Escape in a fight puts it away to the map, like "Hide to map". The fight goes on; one press brings it back.'),
  ('The "Save your hero" card no longer covers the chat box, and messages of the game on a phone come at the top, away from the buttons.', 'Картка з порадою зберегти героя більше не закриває поле чату, а повідомлення гри на телефоні з''являються вгорі, осторонь від кнопок.', 'The "Save your hero" card no longer covers the chat box, and messages of the game on a phone come at the top, away from the buttons.'),
  ('With the biggest text on a small phone the hero''s name is back in the header, and the words on the fight buttons stay whole.', 'З найбільшим текстом на малому телефоні ім''я героя знову видно вгорі, а слова на кнопках бою більше не розриваються.', 'With the biggest text on a small phone the hero''s name is back in the header, and the words on the fight buttons stay whole.'),
  ('Small arrows and links are easier to hit with a finger.', 'По малих стрілках і посиланнях тепер легше влучити пальцем.', 'Small arrows and links are easier to hit with a finger.'),
  ('A trade on a phone shows both offers first, and Accept stays in sight with a line that says what you give and what you get.', 'Обмін на телефоні спершу показує обидві пропозиції, а кнопка «Прийняти» завжди на видноті разом із рядком про те, що ви даєте й що отримуєте.', 'A trade on a phone shows both offers first, and Accept stays in sight with a line that says what you give and what you get.'),
  ('Places are easier to use on a phone: your party takes one line, a building opens so far that you see what it offers, and the button of the race you picked stays under your thumb.', 'Місцями на телефоні зручніше користуватися: загін займає один рядок, будівля відкривається так, що видно її послуги, а кнопка вибраної раси завжди під рукою.', 'Places are easier to use on a phone: your party takes one line, a building opens so far that you see what it offers, and the button of the race you picked stays under your thumb.'),
  ('Questions name the deed now: "Abandon", "Sell" or "Remove" instead of "Yes". Dropping a quest and removing somebody from the party ask first, and where something would be lost the Enter key answers "No".', 'Запитання тепер називають саму дію: «Відмовитися», «Продати» чи «Вилучити» замість «Так». Перш ніж кинути завдання або вилучити когось із загону, гра перепитає, а там, де можна щось утратити, клавіша Enter означає «Ні».', 'Questions name the deed now: "Abandon", "Sell" or "Remove" instead of "Yes". Dropping a quest and removing somebody from the party ask first, and where something would be lost the Enter key answers "No".'),
  ('In a translated game the card "Next step" finds the steward of your capital again, and cities and places show their paintings.', 'У перекладеній грі картка «Наступний крок» знову знаходить намісника вашої столиці, а міста й місця показують свої картини.', 'In a translated game the card "Next step" finds the steward of your capital again, and cities and places show their paintings.'),
  ('"Dry clothes" counts the vest you already wear.', 'Завдання «Сухий одяг» зараховує куртку, яку ви вже вдягли.', '"Dry clothes" counts the vest you already wear.'),
  ('A wrong password or a name that is taken is told right under the field.', 'Про хибний пароль або зайняте ім''я гра каже просто під полем.', 'A wrong password or a name that is taken is told right under the field.'),
  ('The "World" button always shows the whole world. Long answers in conversations are no longer cut, and a sea battle fits a small phone with the biggest text.', 'Кнопка «Світ» завжди показує весь світ. Довгі відповіді в розмовах більше не обрізаються, а морський бій уміщається на малому телефоні й із найбільшим текстом.', 'The "World" button always shows the whole world. Long answers in conversations are no longer cut, and a sea battle fits a small phone with the biggest text.'),
  ('The Kingdom page of the Guild tab tells a guild what it still needs for a kingdom of its own.', 'Сторінка «Королівство» на вкладці «Гільдія» підказує, чого гільдії ще бракує для власного королівства.', 'The Kingdom page of the Guild tab tells a guild what it still needs for a kingdom of its own.'),
  ('Essences, gems and every other material can be put into a trade by hand again, not only wood, ore and herbs.', 'Есенції, самоцвіти та всі інші матеріали знову можна пропонувати в обміні, а не лише деревину, руду й трави.', 'Essences, gems and every other material can be put into a trade by hand again, not only wood, ore and herbs.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.40.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
