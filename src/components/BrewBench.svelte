<script lang="ts">
  /**
   * v0.38.7: the alchemy bench, a window like the forge (Forge.svelte). You say what you brew (how strong it is, the tier), in which form (another name and look, a plus and a minus) and
   * which extra herb goes in, and see the bottle and its numbers before you brew it. The rules are in lib/brews.ts, costs and chances in lib/bench.svelte.ts.
   */
  import { onMount, untrack } from 'svelte';
  import { above, bench, canMake, goldOf, have, lacks, needs, skillOf } from '../lib/bench.svelte';
  import { brewLook, HERB_COLOR } from '../lib/brewart';
  import { brewed, brewFamily, brewRecipe, FAMILIES, FAMILY_NAME, formLines, formName, formOf, formsFor, herbName, herbOf, HERBS, herbText, type BrewFamily } from '../lib/brews';
  import { city, loadCity, type Consumable } from '../lib/city.svelte';
  import { effectText } from '../lib/consumables';
  import { game } from '../lib/game.svelte';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import { prefs } from '../lib/prefs.svelte';
  import { TIER_NEED } from '../lib/profbonus';
  import { PROF_LABEL, profLevel, wearLevel, type Recipe } from '../lib/types';
  import CraftActs from './CraftActs.svelte';
  import CraftOdds from './CraftOdds.svelte';
  import ForgeArt from './ForgeArt.svelte';
  import Info from './Info.svelte';
  import Metal from './Metal.svelte';
  import Swatches, { type Swatch } from './Swatches.svelte';

  let { working }: { working: boolean } = $props();
  const me = $derived(game.me!);
  onMount(() => { if (!city.state) void loadCity(); });

  interface Brew { r: Recipe; c: Consumable; family: BrewFamily }
  const all = $derived.by<Brew[]>(() => {
    const by = new Map((city.state?.shop ?? []).map((c) => [c.id, c]));
    return game.recipes.filter((r) => r.kind === 'medicine' && by.has(r.out_id)).sort((a, b) => a.tier - b.tier || a.sort - b.sort).map((r) => { const c = by.get(r.out_id)!; return { r, c, family: brewFamily(c) }; });
  });

  // What was brewed last is there again.
  interface Pick { brew?: string; form?: Partial<Record<BrewFamily, string>>; herb?: string }
  const KEEP = 'tv-brews';
  let p = $state<Pick>((() => { try { return JSON.parse(localStorage.getItem(KEEP) ?? '{}') as Pick; } catch { return {}; } })());
  function set(x: Partial<Pick>) {
    p = { ...p, ...x };
    try { localStorage.setItem(KEEP, JSON.stringify(p)); } catch { /* private window */ }
  }
  let choosing = $state(false);
  // "Make it" on a town order: the town takes the plain brew.
  $effect(() => {
    const o = bench.order;
    if (!o || o.shown) return;
    untrack(() => {
      const x = all.find((q) => q.r.id === o.recipe);
      if (!x) return;
      set({ brew: x.r.id, form: { ...p.form, [x.family]: '' }, herb: '' });
      choosing = false; o.shown = true;
    });
  });

  /** The best healing draught the hero can brew and drink, until something is picked. */
  const start = $derived(all.filter((x) => x.family === 'draught' && !lacks(x.r) && !above(x.r) && x.c.min_level <= me.character.level).at(-1) ?? all.find((x) => !lacks(x.r)) ?? all[0]);
  const B = $derived(all.find((x) => x.r.id === p.brew) ?? start);
  const forms = $derived(B ? formsFor(B.c) : []);
  const form = $derived.by(() => { const f = formOf(p.form?.[B?.family ?? 'salve']); return f && forms.includes(f) ? f : null; });
  const herb = $derived(herbOf(p.herb));
  const made = $derived(B ? brewed(B.c, form, herb) : null);
  const name = $derived(made ? trData(made.name, 'Consumable') : '');
  const r = $derived(B ? brewRecipe(B.r, form, herb, name) : null);
  const look = $derived(made ? brewLook(made.id) : null);

  const skill = $derived(profLevel(me.profs?.alchemy));
  const blocked = $derived(!B ? null : above(B.r) ? __t('Your workshop is not good enough for this pattern yet')
    : form && skill < form.need ? __t('To make a {0} you need {1} {2} (you have {3})', [formName(form), PROF_LABEL.alchemy, form.need, skill])
    : herb && skill < TIER_NEED[herb.tier - 1] ? __t('To brew with {0} you need {1} {2} (you have {3})', [herbName(herb), PROF_LABEL.alchemy, TIER_NEED[herb.tier - 1], skill]) : null);

  const herbs = $derived<Swatch[]>(!B ? [] : [
    { id: '', color: null, name: __t('No extra herb'), sub: __t('Only what the brew takes.') },
    ...HERBS.map((h) => {
      const n = have(h.id), s = TIER_NEED[h.tier - 1], need = (B.r.inputs[h.id] ? Math.ceil(B.r.inputs[h.id] * (form?.cost ?? 1)) : 0) + 1;
      return { id: h.id, color: HERB_COLOR[h.id], name: herbName(h), sub: herbText(h, B.family), note: skill < s ? `${PROF_LABEL.alchemy} ${s}` : __t('you have {0}', [n.toLocaleString()]), ok: skill < s ? false : n >= need ? true : undefined, dim: skill < s || n < need };
    }),
  ]);

  const extraPct = $derived(Math.min(60, 0.5 * profLevel(me.profs?.herbalism) + 0.25 * skill).toFixed(1).replace(/\.0$/, ''));
  const cost = $derived(r ? Object.entries(needs(r)) : []);
  const pouch = $derived(made ? city.state?.pouch[made.id] ?? 0 : 0);
</script>

{#if B && r && made && look}
  <div class="wrap"><div class="forge">
    <section class="stage" style:--c={look.body} style:--t={look.temper ?? look.body}>
      <ForgeArt {...look} anvil={false} heart={look.temper} label={name} />
      <div class="about">
        <h4>{r.out_qty > 1 ? `${r.out_qty} × ` : ''}{name}</h4>
        <div class="small"><Metal t={B.r.tier} /> <span class:bad={wearLevel(B.c.min_level) > me.character.level} class:muted={wearLevel(B.c.min_level) <= me.character.level}>lv {B.c.min_level}</span></div>
        <p class="small effect" aria-live="polite">{effectText(made)}</p>
        {#if prefs.flavor && made.flavor}<p class="small muted"><em>{trData(made.flavor)}</em></p>{/if}
        {#if city.state}<div class="small muted">{__t('In your pouch: {0} of {1}', [pouch.toLocaleString(), city.state.pouch_max.toLocaleString()])}</div>{/if}
      </div>
    </section>

    <section class="picks">
      <div>
        <h5>What do you brew?{#if p.brew} <button class="link small" aria-expanded={choosing} onclick={() => (choosing = !choosing)}>{choosing ? 'Close ▴' : 'Something else ▾'}</button>{/if}</h5>
        {#if choosing || !p.brew}
          <div class="row cats">{#each FAMILIES as f (f)}<button class="chip" class:sel={B.family === f} aria-pressed={B.family === f} onclick={() => { const same = all.filter((x) => x.family === f), at = same.filter((x) => x.r.tier <= B.r.tier).at(-1) ?? same[0]; if (at) { set({ brew: at.r.id }); choosing = true; } }}>{FAMILY_NAME(f)}</button>{/each}</div>
          <div class="kinds">
            {#each all.filter((x) => x.family === B.family) as x (x.r.id)}{@const l = brewLook(x.c.id)}
              <button class:on={x.r.id === B.r.id} class:dim={canMake(x.r) < 1} aria-pressed={x.r.id === B.r.id} onclick={() => { set({ brew: x.r.id }); choosing = false; }}>
                {#if l}<ForgeArt {...l} size={42} anvil={false} />{/if}
                <span class="n">{trData(x.c.name, 'Consumable')}</span><span class="s">{effectText(x.c)}</span>
                <span class="s"><Metal t={x.r.tier} /> <span class:bad={lacks(x.r)} class:muted={!lacks(x.r)}>{PROF_LABEL.alchemy} {x.r.prof_level ?? 0}</span></span>
              </button>
            {/each}
          </div>
        {:else}<p class="now"><ForgeArt {...brewLook(B.c.id)!} size={34} anvil={false} /> {trData(B.c.name, 'Consumable')} <span class="muted small">{FAMILY_NAME(B.family)}</span></p>{/if}
      </div>

      {#if forms.length}
        <div>
          <h5>Form <span class="muted">its look, a plus and a minus</span> <Info label="Form"><p>One recipe, several forms. Each has a name and a look of its own, gives something and takes something: none is simply better than another. More Alchemy opens more of them.</p>
            <p>Each form is a stack of its own in your pouch, so a belt that carries 30 of each carries 30 of every form. A town order takes only the plain brew.</p></Info></h5>
          <div class="forms" role="group" aria-label="Form">
            <button class:on={!form} aria-pressed={!form} onclick={() => set({ form: { ...p.form, [B.family]: '' } })}>
              <ForgeArt {...brewLook(B.c.id)!} temper={look.temper} size={46} anvil={false} /><span class="n">{trData(B.c.name, 'Consumable')}</span><span class="s muted">The plain brew: nothing more, nothing less.</span>
            </button>
            {#each forms as f (f.id)}{@const x = formLines(f)}
              <button class:on={form === f} class:dim={skill < f.need} aria-pressed={form === f} onclick={() => set({ form: { ...p.form, [B.family]: f.id } })}>
                <ForgeArt {...brewLook(`${B.c.id}~${f.id}`)!} temper={look.temper} size={46} anvil={false} /><span class="n">{formName(f)}</span>
                {#each x.plus as t (t)}<span class="s good">{t}</span>{/each}{#each x.minus as t (t)}<span class="s bad">{t}</span>{/each}
                {#if skill < f.need}<span class="s muted">{__t('opens at {0} {1}', [PROF_LABEL.alchemy, f.need])}</span>{/if}
              </button>
            {/each}
          </div>
        </div>
      {/if}

      <div>
        <h5>Extra herb <span class="muted">what it brings along</span> <Info label="Extra herb"><p>One more herb can go into every lot, whatever the brew is made of. It adds its own nature: a little health or mana, attack, resistances or crit. In a thrown flask most herbs also decide the kind of damage.</p>
          <p>A brew without boosts of its own keeps the ones from a herb for 3 turns. In a fight the stronger of two boosts of the same kind stays: a weak one never replaces it.</p>
          <p>One herb is enough for a whole lot. To brew with a herb you need the Alchemy its tier asks for. The same herbs go into food, one for each pot.</p></Info></h5>
        <Swatches gem label={__t('Extra herb')} list={herbs} value={herb?.id ?? ''} onpick={(id) => set({ herb: id })} />
      </div>

      <div class="make">
        <h5>It takes</h5>
        <div class="cost">
          {#each cost as [k, v] (k)}<span class:short={have(k) < v}><i style:background={HERB_COLOR[k] ?? 'var(--muted)'}></i><strong>{v}</strong> {game.resources[k]?.name ?? k} <span class="muted">({have(k).toLocaleString()})</span></span>{/each}
          {#if goldOf(r, '')}<span class:short={me.character.gold < goldOf(r, '')}><i style:background="#e0b34c"></i>{goldOf(r, '').toLocaleString()} gold</span>{/if}
          {#if r.prof}<span class:short={lacks(r)}>{PROF_LABEL[r.prof]} {r.prof_level ?? 0}{lacks(r) ? ` (you: ${skillOf(r)})` : ''}</span>{/if}
        </div>
        <CraftOdds {r} />
        <p class="small">Extra brew chance: <strong>{extraPct}%</strong><Info>(Herbalism {profLevel(me.profs?.herbalism)} × 0.5% + Alchemy {skill} × 0.25%, max 60%)</Info></p>
        {#if blocked}<p class="small bad">{blocked}</p>{/if}
        <CraftActs {r} aim="" onaim={() => {}} temper={herb?.id ?? null} shape={form?.id ?? null} {name} {working} {blocked} />
      </div>
    </section>
  </div></div>
{:else if !city.state}<p class="muted small">Loading…</p>{/if}

<style>
  /* The same places as in Forge.svelte: one column in the side panel and on phones, two where it is wide. */
  .wrap { container-type: inline-size; }
  .forge { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.9rem 1.2rem; align-items: start; }
  .stage {
    position: sticky; top: 0; z-index: 2; display: grid; grid-template-columns: 7.6rem minmax(0, 1fr); align-items: center; gap: 0.2rem 0.8rem; padding: 0.5rem 0.7rem; border-radius: 12px; border: 1px solid var(--line);
    background: radial-gradient(circle at 4.2rem 45%, color-mix(in srgb, var(--c) 26%, transparent), transparent 9rem), linear-gradient(180deg, color-mix(in srgb, var(--c) 10%, #14100e), #0f0c0a); box-shadow: 0 -0.9rem 0 0 var(--panel), 0 6px 14px -8px #000;
  }
  .stage :global(.fa) { width: 100%; height: auto; }
  .about { display: grid; gap: 0.2rem; min-width: 0; justify-items: start; }
  .about p { margin: 0; }
  h4 { margin: 0; font-size: 1.1rem; line-height: 1.2; overflow-wrap: anywhere; }
  .effect { color: color-mix(in srgb, var(--c) 35%, #fff); line-height: 1.3; font-weight: 600; }
  @container (min-width: 720px) {
    .forge { grid-template-columns: 17rem minmax(0, 1fr); }
    .stage { grid-template-columns: minmax(0, 1fr); padding: 0.8rem; text-align: center; background: radial-gradient(circle at 50% 34%, color-mix(in srgb, var(--c) 24%, transparent), transparent 62%), linear-gradient(180deg, color-mix(in srgb, var(--c) 8%, #14100e), #0f0c0a); }
    .about { justify-items: center; }
  }
  .picks { display: grid; gap: 1rem; min-width: 0; grid-template-columns: minmax(0, 1fr); }
  h5 { margin: 0 0 0.4rem; font-size: 1rem; }
  h5 .muted, h5 .link { font-weight: 400; font-size: 0.86em; }
  h5 .link { margin-left: 0.5rem; }
  .chip { min-height: 34px; padding: 0 0.75rem; border-radius: 999px; font-size: 0.85rem; }
  .chip.sel { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 20%, transparent); }
  .cats { gap: 0.35rem; margin-bottom: 0.4rem; flex-wrap: wrap; }
  .kinds, .forms { display: grid; grid-template-columns: repeat(auto-fill, minmax(10.4rem, 1fr)); gap: 0.35rem; }
  .kinds button, .forms button {
    display: grid; grid-template-columns: auto minmax(0, 1fr); align-content: start; align-items: center; gap: 0 0.4rem; padding: 0.35rem 0.5rem 0.45rem 0.35rem; text-align: left; line-height: 1.25; white-space: normal;
    background: var(--panel-2); border: 1px solid var(--line); border-radius: 8px;
  }
  .kinds button.on, .forms button.on { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 16%, var(--panel-2)); box-shadow: 0 0 0 1px var(--accent); }
  button.dim:not(.on) :global(svg), button.dim:not(.on) .n { opacity: 0.55; }
  .n { font-weight: 600; font-size: 0.92em; overflow-wrap: anywhere; }
  .s { grid-column: 1 / -1; padding-left: 0.15rem; font-size: 0.8em; overflow-wrap: anywhere; }
  .s.good { color: var(--good); } .bad { color: var(--bad); }
  .now { display: flex; align-items: center; gap: 0.5rem; margin: 0; flex-wrap: wrap; }
  .cost { display: flex; flex-wrap: wrap; gap: 0.25rem 0.9rem; }
  .cost > span { color: var(--good); } .cost > span.short { color: var(--bad); }
  .cost i { display: inline-block; width: 0.65em; height: 0.65em; border-radius: 50%; margin-right: 0.35em; }
  .make { display: grid; gap: 0.35rem; padding: 0.7rem 0.8rem; border: 1px solid var(--line); border-radius: 10px; background: var(--panel-2); }
  .make h5, .make p { margin: 0; }
</style>
