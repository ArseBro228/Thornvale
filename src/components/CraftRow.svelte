<script lang="ts">
  // v0.36.5: Craftsmen's Row: six building plots. A finished workshop is the same bench as the city's, without a fee and with the bonuses of its grade.
  import { onMount } from 'svelte';
  import Info from './Info.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import Metal from './Metal.svelte';
  import PlaceIcon from './PlaceIcon.svelte';
  import Workshop from './Workshop.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { __t, fmtDur } from '../lib/i18n/index.svelte';
  import { buildShop, homes, loadHomes, pct, secsTo, SHOP_KINDS, SHOP_ORDER, unbuildShop, type ShopGrade } from '../lib/homes.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import type { Station } from '../lib/types';

  onMount(() => { void loadHomes(); });
  const me = $derived(game.me!);
  const st = $derived(homes.state?.city === me.character.location ? homes.state : null);
  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 1000); return () => clearInterval(t); });

  const saved = localStorage.getItem('tv-own-shop') as Station | null;
  let picked = $state<Station | null>(saved && SHOP_ORDER.includes(saved) ? saved : null);
  function pick(s: Station) { picked = s; localStorage.setItem('tv-own-shop', s); }
  const shopOf = (s: Station) => st?.shops.find((x) => x.station === s) ?? null;
  /** The one you last looked at, else one that stands, else the first. */
  const cur = $derived<Station>(picked ?? st?.shops.find((x) => x.grade > 0)?.station ?? st?.shops[0]?.station ?? SHOP_ORDER[0]);
  const shop = $derived(shopOf(cur));
  const grade = $derived<ShopGrade | null>(st?.grades[(shop?.grade ?? 0) - 1] ?? null);
  const next = $derived<ShopGrade | null>(st?.grades[shop?.grade ?? 0] ?? null);
  const buildLeft = $derived(secsTo(shop?.ready_at, now));
  // The builders are done: ask the server once.
  let asked = '';
  $effect(() => {
    const done = st?.shops.find((x) => x.ready_at && secsTo(x.ready_at, now) === 0)?.ready_at;
    if (done && asked !== done) { asked = done; setTimeout(() => void loadHomes(), 1200); }
  });

  const have = (id: string) => (me.resources?.[id] ?? 0) + (st?.home?.goods[id] ?? 0);
  /** What the next grade takes: needed, already on the site, still missing, and how much of that the hero can bring now. */
  const needs = $derived(Object.entries(st?.shop_mats[cur]?.[shop?.grade ?? 0] ?? {}).map(([id, n]) => {
    const there = shop?.brought[id] ?? 0;
    return { id, n, there, bring: Math.min(n - there, have(id)), r: game.resources[id] };
  }).sort((a, b) => (a.r?.sort ?? 0) - (b.r?.sort ?? 0)));
  const all = $derived(needs.every((x) => x.there + x.bring >= x.n));
  const some = $derived(needs.some((x) => x.bring > 0));
  const waiting = $derived(needs.reduce((a, x) => a + x.there, 0));
  const busy = $derived(game.busy || !!me.character.action);
  async function build() {
    if (all && next && !(await confirm(__t('Let the builders start? They use up the materials, and it takes {0}.', [fmtDur(next.secs)])))) return;
    void buildShop(cur);
  }
</script>

{#snippet facts(g: ShopGrade)}
  <span>Patterns up to <Metal t={g.tier} /></span>
  <span>Quality bonus <strong>+{pct(g.quality)}</strong></span>
  <span>Work {pct(g.speed)} faster</span>
{/snippet}

<div class="row-of stack">
{#if !st}
  <div class="panel"><p class="muted small">Jory looks for the drawings…</p></div>
{:else}
  <div class="panel stack">
    <h3>Your own workshops<Info><p>Bring planks and materials and the builders put a workshop up. It costs no gold, it stays yours, and nobody asks a fee for the work in it, however much you make. The city's own workshops stay as they are.</p><p>You can bring the materials in many trips. They wait on the building site, and you can take them back until the builders start.</p><p>Materials are taken from your Resource Bag first, then from the chest of your house in this city.</p></Info></h3>
    <p class="story">“Bring me boards and I give you walls. The plot costs nothing, the city has plenty.”</p>
    <div class="shops" role="tablist" aria-label="Your own workshops">
      {#each SHOP_ORDER as s (s)}
        {@const x = shopOf(s)}
        {@const l = secsTo(x?.ready_at, now)}
        <button role="tab" class="shop" class:on={cur === s} class:lit={!!x?.grade} aria-selected={cur === s} onclick={() => pick(s)}>
          <PlaceIcon name={SHOP_KINDS[s].icon} size={26} />
          <span class="st"><strong>{SHOP_KINDS[s].short}</strong>
            <span class="small {x?.grade ? 'good' : 'muted'}">{l > 0 ? __t('ready in {0}', [fmtDur(l)]) : x?.grade ? st.grades[x.grade - 1].name : x ? 'building site' : 'empty plot'}</span></span>
        </button>
      {/each}
    </div>
    <div class="deal stack">
      <div class="spread">
        <span><strong class="big">{SHOP_KINDS[cur].name}</strong> <span class="muted small">{grade ? grade.name : SHOP_KINDS[cur].makes}</span></span>
        {#if grade}<span class="pips" title="Grade {grade.grade} of {st.grades.length}" aria-label="Grade {grade.grade} of {st.grades.length}">{#each st.grades as g (g.grade)}<i class:f={g.grade <= grade.grade}></i>{/each}</span>{/if}
      </div>
      {#if grade}<div class="facts small"><span>Fee for the work: <strong class="good">none</strong></span>{@render facts(grade)}</div>{/if}
      {#if buildLeft > 0 && next}
        <div class="small">The builders are at work: {next.name} in {fmtDur(buildLeft)}.</div>
        <div class="bar thin"><div style="width:{Math.min(100, 100 - (buildLeft / Math.max(1, next.secs)) * 100)}%;background:var(--good)"></div></div>
      {:else if next}
        <div class="next stack" class:first={!grade}>
          <div class="facts small"><strong>{next.name}</strong>{#if !grade}<span>Fee for the work: <strong class="good">none</strong></span>{/if}{@render facts(next)}<span>Building time {fmtDur(next.secs)}</span></div>
          <div class="needs">
            {#each needs as x (x.id)}
              <div class="need small" class:done={x.there >= x.n}>
                <ItemIcon kind={RESOURCE_GLYPH[x.r?.kind] ?? 'ore'} tint={RESOURCE_TINT[x.r?.kind]} size={22} />
                <span class="grow">{x.r?.name ?? x.id}</span>
                <span class="nums"><strong class={x.there >= x.n ? 'good' : ''}>{x.there}/{x.n}</strong>{#if x.there < x.n}<span class={x.there + x.bring >= x.n ? 'good' : 'bad'}>you have {have(x.id).toLocaleString()}</span>{/if}</span>
              </div>
            {/each}
          </div>
          <div class="row">
            <button class:primary={all || !grade} disabled={busy || !some} onclick={build}>{all ? 'Build' : 'Bring what I have'}</button>
            {#if waiting}<button disabled={busy} onclick={() => void unbuildShop(cur)}>Take back</button>{/if}
            <span class="small muted">No gold, no upkeep.</span>
          </div>
        </div>
      {/if}
    </div>
  </div>
  {#if grade}
    <Workshop npc={null} station={cur} />
  {/if}
  {#if st.elsewhere.length}
    <div class="panel">
      <h3>Your workshops in other cities</h3>
      {#each st.elsewhere as x (`${x.city}:${x.station}`)}
        <div class="line small"><span class="grow">{game.zones.find((z) => z.id === x.city)?.name ?? x.city} · {SHOP_KINDS[x.station].name}</span><span class="muted">{x.grade ? st.grades[x.grade - 1]?.name : 'building site'}</span></div>
      {/each}
    </div>
  {/if}
{/if}
</div>

<style>
  /* The panel is narrow on a PC too, so the layout follows its own width, not the screen's. */
  .row-of { container-type: inline-size; min-width: 0; }
  .shops { display: grid; grid-template-columns: repeat(auto-fill, minmax(12.5rem, 1fr)); gap: 0.45rem; }
  .shop { display: flex; align-items: center; gap: 0.6rem; text-align: left; padding: 0.5rem 0.6rem; border-radius: 10px; min-width: 0; }
  .shop :global(svg) { flex: none; opacity: 0.55; }
  .shop.lit :global(svg) { opacity: 1; }
  .shop.on { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 12%, var(--panel)); }
  .st { display: flex; flex-direction: column; min-width: 0; overflow-wrap: anywhere; }
  .deal { --gap: 0.5rem; padding: 0.7rem 0.9rem; border: 1px solid color-mix(in srgb, var(--accent) 40%, var(--line)); border-radius: 12px; background: var(--panel-2); }
  .big { font-size: 1.1rem; }
  .pips { display: inline-flex; gap: 0.25rem; }
  .pips i { width: 0.7rem; height: 0.7rem; border-radius: 50%; border: 1px solid var(--accent); }
  .pips i.f { background: var(--accent); }
  .facts { display: flex; flex-wrap: wrap; gap: 0.25rem 1rem; align-items: center; }
  .next.first { padding-top: 0; border-top: 0; }
  .needs { display: grid; grid-template-columns: repeat(auto-fill, minmax(16rem, 1fr)); gap: 0.3rem 1rem; }
  .need { display: flex; align-items: center; gap: 0.5rem; }
  .need.done { opacity: 0.75; }
  .nums { display: inline-flex; gap: 0.5rem; font-variant-numeric: tabular-nums; white-space: nowrap; }
  .next { --gap: 0.35rem; padding-top: 0.55rem; border-top: 1px dashed var(--line); }
  .line { display: flex; gap: 0.6rem; padding: 0.35rem 0; border-bottom: 1px solid var(--line); }
  .line:last-child { border-bottom: none; }
  .grow { flex: 1; min-width: 0; }
  @container (max-width: 30rem) { .shops { grid-template-columns: 1fr 1fr; } .shop { gap: 0.4rem; padding: 0.45rem; } }
</style>
