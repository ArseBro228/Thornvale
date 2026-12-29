-- v0.42.9: the two lists of the admin panel's Localization tab are read in pages, and each page went through the list
-- from its first row, past everything already sent. Now a page starts where the one before it ended. The answers are
-- the same. It may be run again.

create or replace function public.admin_tr_rows_page(p_lang text, p_after_s text DEFAULT NULL::text, p_after_k text DEFAULT NULL::text, p_limit integer DEFAULT 2500)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  who text := public.admin_check();
  lim integer := least(greatest(coalesce(p_limit, 2500), 1), 5000);
  res jsonb;
  nxt jsonb;
  n integer;
begin
  select coalesce(jsonb_agg(jsonb_build_array(x.section, x.key, x.text, nullif(x.source, x.key), x.updated_by, x.updated_at)
                            order by x.section, x.key), '[]'::jsonb),
         (array_agg(jsonb_build_array(x.section, x.key) order by x.section desc, x.key desc))[1], count(*)
    into res, nxt, n
    from (select * from public.translations t
           -- v0429: no "p_after_s is null or": with it every page was read from the first row on
           where t.lang = p_lang and (t.section, t.key) > (coalesce(p_after_s, ''), coalesce(p_after_k, ''))
           order by t.section, t.key limit lim) x;
  return jsonb_build_object('rows', res, 'next', case when n = lim then nxt end)
      || case when p_after_s is null
              then jsonb_build_object('total', (select count(*) from public.translations where lang = p_lang))
              else '{}'::jsonb end;
end $function$;

create or replace function public.admin_tr_content_page(p_after uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 3000)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  who text := public.admin_check();
  lim integer := least(greatest(coalesce(p_limit, 3000), 1), 5000);
  res jsonb;
  last_id uuid;
  n integer;
begin
  select coalesce(jsonb_agg(jsonb_build_array(x.cat, x.txt, x.place) order by x.id), '[]'::jsonb), max(x.id::text)::uuid, count(*)
    into res, last_id, n
    -- v0429: the same here
    from (select * from public.tr_content_list l where l.id > coalesce(p_after, '00000000-0000-0000-0000-000000000000'::uuid)
           order by l.id limit lim) x;
  return jsonb_build_object('rows', res, 'next', case when n = lim then last_id end)
      || case when p_after is null then jsonb_build_object('total', (select count(*) from public.tr_content_list))
              else '{}'::jsonb end;
end $function$;
-- ---- Ukrainian (written by npm run l10n -- 0355) ----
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

-- Interface, patch notes and journal lines (3)
with t(k, uk, src) as (values
  ('One Thing at a Time', 'По черзі', 'One Thing at a Time'),
  ('The admin panel now asks the server for far less, and its own requests go one after another, so players wait less while an admin works in it.', 'Панель адміністратора тепер просить у сервера набагато менше, а її власні запити йдуть один за одним, тож гравці менше чекають, поки в ній працює адміністратор.', 'The admin panel now asks the server for far less, and its own requests go one after another, so players wait less while an admin works in it.'),
  ('The admin panel opens sooner, and its Localization tab keeps what it has loaded until you close the page.', 'Панель адміністратора відкривається швидше, а її вкладка «Локалізація» зберігає завантажене, доки ти не закриєш сторінку.', 'The admin panel opens sooner, and its Localization tab keeps what it has loaded until you close the page.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0355 migration'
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
