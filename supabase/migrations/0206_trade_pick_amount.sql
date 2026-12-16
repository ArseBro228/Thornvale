-- v0.27.4: a trade post asks for an amount first. Re-runnable. Needs 0205.
--
-- Arsen (2026-12-16): buying 0 goods at a trade post said "Your Resource Bag is full" (the bag check came first
-- and n was clamped to 0). Both trade_buy and trade_sell now refuse 0 or less with "Pick an amount".

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;       -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.trade_buy(text,integer)'::regprocedure,
  $a$  n := least(n, greatest(0, public.res_cap(c.id) - public.res_used(c.id)));$a$,
  $b$  if coalesce(p_qty, 0) <= 0 then raise exception 'Pick an amount' using detail = public.err_ev('e_pick_amount', '[]'::jsonb); end if;  /* v0274 */
  n := least(n, greatest(0, public.res_cap(c.id) - public.res_used(c.id)));$b$);

select pg_temp.patch('public.trade_sell(text,integer)'::regprocedure,
  $a$  select qty into have from public.character_resources where character_id = c.id and resource_id = p_res;$a$,
  $b$  if coalesce(p_qty, 0) <= 0 then raise exception 'Pick an amount' using detail = public.err_ev('e_pick_amount', '[]'::jsonb); end if;  /* v0274 */
  select qty into have from public.character_resources where character_id = c.id and resource_id = p_res;$b$);

-- ---- Ukrainian (written by scripts/l10n0206/gen.mjs) ----
-- Interface, patch notes and journal lines (1)
with t(k, uk, src) as (values
  ('Buying or selling 0 goods at a trade post now asks you to pick an amount, instead of saying that your Resource Bag is full.', 'Купівля чи продаж 0 товарів на торговому посту тепер просить обрати кількість, а не каже, що твоя Сумка ресурсів повна.', 'Buying or selling 0 goods at a trade post now asks you to pick an amount, instead of saying that your Resource Bag is full.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.27.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
