-- v0.25.9: Thornvale as an installable app. The app itself is all client side (manifest, service worker, install
-- button, no pull-to-refresh). This migration only:
--   1. lets devices keep nine more small content tables while they are unchanged: the same change triggers as
--      0159_content_revs.sql, on the tables the client now reads through keptQuery() (races, kingdoms, horses,
--      the Guide's tables, companion trees). Nothing a player can change; the client works without it (it then
--      simply downloads these tables every time, as before).
--   2. adds the Ukrainian texts of the new interface and patch notes.
-- Re-runnable.

do $$
declare t text;
begin
  foreach t in array array[
    'races', 'sides', 'mounts', 'consumables', 'rune_kinds', 'settlement_types',
    'companion_rarities', 'companion_nodes', 'companion_branches'
  ] loop
    continue when to_regclass('public.' || t) is null;
    execute format('drop trigger if exists content_note_ins on public.%I', t);
    execute format('drop trigger if exists content_note_upd on public.%I', t);
    execute format('drop trigger if exists content_note_del on public.%I', t);
    execute format('drop trigger if exists content_note_trunc on public.%I', t);
    execute format('create trigger content_note_ins after insert on public.%I referencing new table as n for each statement execute function public.content_note_ins()', t);
    execute format('create trigger content_note_upd after update on public.%I referencing old table as o new table as n for each statement execute function public.content_note_upd()', t);
    execute format('create trigger content_note_del after delete on public.%I referencing old table as o for each statement execute function public.content_note_del()', t);
    execute format('create trigger content_note_trunc after truncate on public.%I for each statement execute function public.content_note_trunc()', t);
    -- A first noted change, so devices have a number to keep their copy under.
    insert into public.content_changes (name) values (t);
  end loop;
end $$;

-- ---- Ukrainian (24 texts: patch notes and the new interface) ----
with t(k, uk, src) as (values
  ('Thornvale as an app', 'Thornvale як застосунок', 'Thornvale as an app'),
  ('Install Thornvale as an app on your phone or computer: it gets its own icon and window, without the browser''s bars. Find it in Settings under App, or in More on phones (on iPhone and iPad: Safari''s Share, then Add to Home Screen). It is the same game and the same hero, and it updates itself like the website.', 'Встанови Thornvale як застосунок на телефон чи комп’ютер: він отримає власну іконку й вікно, без панелей браузера. Шукай у Налаштуваннях у розділі «Застосунок» або в «Ще» на телефоні (на iPhone та iPad: «Поділитися» в Safari, потім «На початковий екран»). Це та сама гра й той самий герой, і оновлюється вона сама, як і сайт.', 'Install Thornvale as an app on your phone or computer: it gets its own icon and window, without the browser''s bars. Find it in Settings under App, or in More on phones (on iPhone and iPad: Safari''s Share, then Add to Home Screen). It is the same game and the same hero, and it updates itself like the website.'),
  ('No more accidental reloads: pulling down or scrolling past the end of a screen on a phone no longer refreshes the game or makes the page bounce.', 'Більше жодних випадкових перезавантажень: якщо на телефоні потягнути вниз чи прокрутити за край екрана, гра більше не перезавантажується, а сторінка не підстрибує.', 'No more accidental reloads: pulling down or scrolling past the end of a screen on a phone no longer refreshes the game or makes the page bounce.'),
  ('The game''s files are downloaded once and kept on your device: it starts faster, every window (Guide, Skill tree, Admin) opens at once, and on a slow or lost connection the game starts from the copy on your device. A new version still arrives as soon as it is out.', 'Файли гри завантажуються один раз і зберігаються на твоєму пристрої: гра запускається швидше, кожне вікно (Довідник, Дерево вмінь, Адмінка) відкривається одразу, а за повільного чи відсутнього зв’язку гра стартує з копії на пристрої. Нова версія, як і раніше, приходить щойно виходить.', 'The game''s files are downloaded once and kept on your device: it starts faster, every window (Guide, Skill tree, Admin) opens at once, and on a slow or lost connection the game starts from the copy on your device. A new version still arrives as soon as it is out.'),
  ('More of the world is kept on your device: races, kingdoms, horses, companion trees and the Guide''s tables are downloaded again only when they change.', 'Більше світу зберігається на твоєму пристрої: раси, королівства, коні, дерева супутників і таблиці Довідника завантажуються знову лише тоді, коли змінюються.', 'More of the world is kept on your device: races, kingdoms, horses, companion trees and the Guide''s tables are downloaded again only when they change.'),
  ('In the installed app, the phone''s Back button closes the open window instead of the whole game. With nothing open, press it twice to leave.', 'У встановленому застосунку кнопка «Назад» на телефоні закриває відкрите вікно, а не всю гру. Коли нічого не відкрито, натисни її двічі, щоб вийти.', 'In the installed app, the phone''s Back button closes the open window instead of the whole game. With nothing open, press it twice to leave.'),
  ('The new texts are in Ukrainian too.', 'Нові тексти є й українською.', 'The new texts are in Ukrainian too.'),
  ('Install app', 'Встановити застосунок', 'Install app'),
  ('App', 'Застосунок', 'App'),
  ('You are playing in the Thornvale app. New versions arrive on their own, like on the website.', 'Ти граєш у застосунку Thornvale. Нові версії приходять самі, як і на сайті.', 'You are playing in the Thornvale app. New versions arrive on their own, like on the website.'),
  ('Thornvale is installed. Open it from your home screen or your apps.', 'Thornvale встановлено. Відкривай його з головного екрана або зі списку застосунків.', 'Thornvale is installed. Open it from your home screen or your apps.'),
  ('Install Thornvale as an app: it gets its own icon and window, starts faster and keeps more of the game on your device. It is still the same game and the same hero, and it updates itself.', 'Встанови Thornvale як застосунок: він отримає власну іконку й вікно, запускатиметься швидше й зберігатиме більше гри на твоєму пристрої. Це та сама гра й той самий герой, і оновлюється вона сама.', 'Install Thornvale as an app: it gets its own icon and window, starts faster and keeps more of the game on your device. It is still the same game and the same hero, and it updates itself.'),
  ('Install the app', 'Встановити застосунок', 'Install the app'),
  ('To play Thornvale as an app on iPhone or iPad, in Safari:', 'Щоб грати в Thornvale як у застосунок на iPhone чи iPad, у Safari:', 'To play Thornvale as an app on iPhone or iPad, in Safari:'),
  ('Tap the Share button (the square with an arrow).', 'Натисни кнопку «Поділитися» (квадрат зі стрілкою).', 'Tap the Share button (the square with an arrow).'),
  ('Choose Add to Home Screen, then Add.', 'Обери «На початковий екран», потім «Додати».', 'Choose Add to Home Screen, then Add.'),
  ('Open Thornvale from its new icon.', 'Відкрий Thornvale з його нової іконки.', 'Open Thornvale from its new icon.'),
  ('To install Thornvale as an app, open it in Chrome, Edge or Samsung Internet (on iPhone: Safari) and use the browser''s menu: Install app, or Add to Home Screen.', 'Щоб встановити Thornvale як застосунок, відкрий його в Chrome, Edge чи Samsung Internet (на iPhone — у Safari) і скористайся меню браузера: «Встановити застосунок» або «Додати на головний екран».', 'To install Thornvale as an app, open it in Chrome, Edge or Samsung Internet (on iPhone: Safari) and use the browser''s menu: Install app, or Add to Home Screen.'),
  ('Play Thornvale as an app.', 'Грай у Thornvale як у застосунок.', 'Play Thornvale as an app.'),
  ('It opens in its own window, starts faster and keeps more of the game on your device.', 'Він відкривається у власному вікні, запускається швидше й зберігає більше гри на твоєму пристрої.', 'It opens in its own window, starts faster and keeps more of the game on your device.'),
  ('On iPhone and iPad: tap Share, then Add to Home Screen.', 'На iPhone та iPad: натисни «Поділитися», потім «На початковий екран».', 'On iPhone and iPad: tap Share, then Add to Home Screen.'),
  ('Install', 'Встановити', 'Install'),
  ('How?', 'Як?', 'How?'),
  ('Press Back again to close Thornvale.', 'Натисни «Назад» ще раз, щоб закрити Thornvale.', 'Press Back again to close Thornvale.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.25.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
