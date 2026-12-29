-- A lot won at the Junk Dealer is the winner's, also when the pouch or the Resource Bag is full at the moment it ends.
--
-- Until now what did not fit was not handed over: its share of the price came back and the thing was gone, with one line in
-- the journal. Now what does not fit waits (pending_goods, 0359) and arrives by itself when there is room. Pieces of gear
-- arrive as before. Settling stays once only: the lot is marked in the same step that hands it over.
--
-- It runs in one transaction and may be run again.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.junk_settle()', 'on conflict (character_id, consumable_id) do update set qty = public.character_consumables.qty + excluded.qty;
      end if;',
  'on conflict (character_id, consumable_id) do update set qty = public.character_consumables.qty + excluded.qty;
      end if;
      perform public.goods_keep(s.bidder, ''consumable'', s.ref, s.qty - got, ''junk'');   /* v0431 */');
select pg_temp.patch('public.junk_settle()', 'got := public.res_add(s.bidder, s.ref, s.qty);', 'got := public.goods_res(s.bidder, s.ref, s.qty, ''junk'');');
select pg_temp.patch('public.junk_settle()', 'back := floor(s.bid::numeric * (s.qty - got) / s.qty)::int;
      perform public.bank_note(s.bidder, back);   /* v0357 */
      update public.characters set gold = least(2147483647, gold::bigint + back)::int where id = s.bidder;
      perform public.write_log(s.bidder, ''info'', format(''You had room for %s of %s. The Junk Dealer keeps the rest and gives you %s gold back.'', got, s.qty, back));',
  'perform public.write_log(s.bidder, ''info'', format(''You had room for %s of %s. The rest waits and arrives when you have room.'', got, s.qty));   /* v0431 */');

-- ---- Ukrainian (written by npm run l10n -- 0360) ----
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

-- Interface, patch notes and journal lines (1)
with t(k, uk, src) as (values
  ('You had room for {0} of {1}. The rest waits and arrives when you have room.', 'Місця вистачило на {0} з {1}. Решта чекає й прибуде, коли буде місце.', 'You had room for {0} of {1}. The rest waits and arrives when you have room.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0360 migration'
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
