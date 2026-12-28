<script lang="ts">
  import { untrack } from 'svelte';
  // v0342: the "Feats" view of the Hero tab: what a hero has done in all their days, in six groups with three seals each, and the titles that come of it.
  import { num } from '../lib/num';
  import { game } from '../lib/game.svelte';
  import { feats, GROUP_LABEL, hasTitle, loadFeats, sealed, sealFeats, takeWords, waiting, wayTo, wearTitle, type Feat, type FeatGroup } from '../lib/feats.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import Info from './Info.svelte';
  import LoadLine from './LoadLine.svelte';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const id = $derived(c.id);
  // asked when the page opens and when the hero changes, never because the state came in again
  $effect(() => { void id; untrack(() => void loadFeats()); });
  const wait = $derived(waiting(feats.list));
  const groups = $derived((Object.keys(GROUP_LABEL) as FeatGroup[]).map((g) => ({ g, rows: feats.list.filter((d) => d.grp === g) })).filter((x) => x.rows.length));
  const ROMAN = ['I', 'II', 'III'];
  const mine = $derived(feats.list.filter(hasTitle).length);
  const fresh = (d: Feat) => feats.fresh.some((x) => x.startsWith(`${d.id}:`));
  /** The feats whose seals wait, or were taken a moment ago: the page is long, so the head names them and leads there. */
  const hot = $derived(feats.list.filter((d) => (wait ? d.got > d.sealed : fresh(d))));
  const HOT = 3;
  // a drop of wax with a soft, uneven edge
  const WAX = 'M16 1.8c2.6 0 3.6 1.7 5.6 2.4 2 .7 4.1.3 5.6 2 1.4 1.7.9 3.7 1.5 5.6.6 1.8 2.3 3 2.1 5.2-.2 2-1.9 3-2.6 4.9-.7 1.9-.4 4-2.1 5.4-1.7 1.4-3.6.8-5.5 1.4-1.9.6-2.8 2.2-4.9 2.2-2.1 0-3-1.6-4.9-2.2-1.9-.6-3.9-.1-5.5-1.5-1.6-1.4-1.3-3.4-2-5.3-.7-1.9-2.4-2.9-2.5-5-.1-2.1 1.5-3.2 2.1-5.1.6-1.9.1-3.9 1.5-5.6 1.4-1.6 3.6-1.3 5.5-2 1.9-.7 3.5-2.4 6.1-2.4Z';
</script>

{#snippet seals(d: Feat)}
  <span class="seals" role="img" aria-label={__t('{0} of 3 seals', [d.sealed])}>
    {#each ROMAN as r, i (r)}
      <span class="seal s{i + 1}" class:has={d.sealed > i} class:ready={d.sealed <= i && d.got > i} class:pop={feats.fresh.includes(`${d.id}:${i + 1}`)} title={num(d.steps[i])}>
        <svg viewBox="0 0 32 32" width="28" height="28" aria-hidden="true"><path d={WAX} /><circle cx="16" cy="16" r="9.6" /><text x="16" y="20.7" text-anchor="middle">{r}</text></svg>
      </span>
    {/each}
  </span>
{/snippet}

<div class="deeds stack">
  <section class="panel head">
    <div class="tx">
      <h2>Feats<Info><p>Everything you have done since your first day counts, also from before this page was made. Each feat has three seals.</p><p>A seal that is ready waits here for you. Once it is on the page it stays, whatever happens later.</p><p>A feat brings a title. You wear one of them under your name, and others see it when they look at you, in "Here now" and in the party. Titles give no power.</p></Info></h2>
      <p class="you"><strong>{c.name}</strong>{' '}{#if c.title}<span class="ttl">{c.title}</span>{:else}<span class="muted small">wears no title</span>{/if}</p>
    </div>
    {#if feats.list.length}
      <div class="sum"><b>{sealed(feats.list)}</b><span class="muted small">of {feats.list.length * 3} seals</span></div>
      {#if wait}<button class="primary" disabled={game.busy} onclick={sealFeats}>{takeWords(wait)}</button>{/if}
      {#if hot.length}
        <p class="hot small">{wait ? 'Seals wait for:' : 'Seals taken for:'}{' '}{#each hot.slice(0, HOT) as d, i (d.id)}{i ? ' · ' : ''}<button class="link" onclick={() => document.getElementById(`feat-${d.id}`)?.scrollIntoView({ block: 'center' })}>{d.name}</button>{/each}{#if hot.length > HOT}{' '}and {hot.length - HOT} more{/if}</p>
      {/if}
    {/if}
  </section>

  {#if !feats.list.length}
    <LoadLine of="deeds_state" again={loadFeats} />
  {:else}
    <div class="groups">
      {#each groups as { g, rows } (g)}
        <section class="panel grp">
          <h3>{GROUP_LABEL[g]}{' '}<span class="muted small">{sealed(rows)}/{rows.length * 3}</span></h3>
          {#each rows as d (d.id)}
            <div class="feat" id="feat-{d.id}" class:none={!d.got} class:fresh={fresh(d)}>
              {@render seals(d)}
              <div class="mid">
                <div class="nm">{d.name}</div>
                <div class="way"><span class="track" aria-hidden="true"><i style:width="{wayTo(d) * 100}%" class:full={d.got >= 3}></i></span><span class="cnt small">{num(d.n)}{#if d.got < 3}<span class="muted">{' / '}{num(d.steps[d.got])}</span>{/if}</span></div>
                <div class="t2">
                  <span class="t small"><span class="muted">Title:</span>{' '}<span class:ttl={hasTitle(d)} class:muted={!hasTitle(d)}>{d.title}</span>{#if d.at > 1 && !hasTitle(d)}{' '}<span class="muted">(with the third seal)</span>{/if}</span>
                  {#if c.title === d.title}<button class="small worn" disabled={game.busy} title="Take the title off" onclick={() => wearTitle(null)}>Your title</button>
                  {:else if hasTitle(d)}<button class="small" disabled={game.busy} aria-label={__t('Wear the title {0}', [d.title])} onclick={() => wearTitle(d)}>Wear it</button>{/if}
                </div>
              </div>
            </div>
          {/each}
        </section>
      {/each}
    </div>
    {#if !mine}<p class="small muted end">The first title comes with the first seal of nearly every feat.</p>{/if}
  {/if}
</div>

<style>
  .deeds { container-type: inline-size; }
  .head { display: flex; flex-wrap: wrap; align-items: center; gap: var(--s-2) var(--s-4); }
  .head .tx { flex: 1 1 14rem; min-width: 0; }
  h2 { margin: 0; }
  .you { margin: 0.2rem 0 0; overflow-wrap: anywhere; }
  .ttl { color: var(--accent); font-style: italic; }
  .sum { display: flex; align-items: baseline; gap: 0.35rem; white-space: nowrap; }
  .sum b { font-size: var(--fs-6); font-variant-numeric: tabular-nums; }
  .hot { flex-basis: 100%; margin: 0; }
  .grp { container-type: inline-size; }
  .groups { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.75rem; }
  @container (min-width: 640px) { .groups { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
  @container (min-width: 1080px) { .groups { grid-template-columns: repeat(3, minmax(0, 1fr)); } }
  h3 { margin: 0 0 0.2rem; }
  .feat { display: flex; align-items: center; gap: var(--s-3); padding: 0.5rem 0; border-top: 1px solid var(--line); }
  .mid { flex: 1; min-width: 0; }
  .nm { font-size: var(--fs-3); line-height: 1.25; overflow-wrap: anywhere; }
  .way { display: flex; flex-wrap: wrap; align-items: center; gap: 0 var(--s-2); margin: 0.15rem 0; }   /* big numbers in big letters go under the bar */
  .track { flex: 1; min-width: 2rem; height: 6px; border-radius: 999px; background: #00000059; overflow: hidden; }
  .track i { display: block; height: 100%; border-radius: 999px; background: color-mix(in srgb, var(--accent) 80%, #6b4a1c); }
  .track i.full { background: var(--good); }
  .cnt { font-variant-numeric: tabular-nums; }
  .t2 { display: flex; flex-wrap: wrap; align-items: center; gap: var(--s-1) var(--s-2); }
  .t { flex: 1 1 7rem; min-width: 0; overflow-wrap: anywhere; line-height: 1.25; }
  .fresh { margin-inline: calc(-1 * var(--s-2)); padding-inline: var(--s-2); background: var(--chosen); }
  /* room beside the lines: the button of the title stands at the end of the row, over all three of them */
  @container (min-width: 23rem) {
    .feat { display: grid; grid-template: auto auto auto / auto minmax(0, 1fr) auto; gap: 0; }
    .feat .mid, .feat .t2 { display: contents; }
    .feat .seals, .feat button { grid-row: 1 / 4; }
    .feat .seals { grid-column: 1; margin-right: var(--s-3); }
    .feat .nm, .feat .way, .feat .t { grid-column: 2; }
    .feat button { grid-column: 3; margin-left: var(--s-3); }
  }
  .seals { flex: none; display: flex; }
  .seal { --wax: transparent; --rim: var(--line); --ink: var(--muted); display: block; line-height: 0; }
  .seal + .seal { margin-left: -5px; }
  .seal path { fill: var(--wax); stroke: var(--rim); stroke-width: 1.2; }
  .seal circle { fill: none; stroke: #00000040; stroke-width: 1; }
  .seal:not(.has) path { fill: var(--panel); stroke-dasharray: 3 2.4; }
  .seal:not(.has) circle { stroke: none; }
  .seal text { fill: var(--ink); font: 700 13px var(--font-body); }
  .s1.has { --wax: #b5653a; --rim: #6e3517; --ink: #140600; }
  .s2.has { --wax: #b9bfca; --rim: #6b7280; --ink: #15181d; }
  .s3.has { --wax: #e9bf55; --rim: #8a651a; --ink: #241700; }
  .seal.ready { --rim: var(--accent); --ink: var(--accent); }
  .seal.ready path { stroke-dasharray: none; }
  .worn { border-color: var(--good); color: var(--good); }
  .end { margin: 0; }
  @media (max-width: 860px) { .feat button { min-height: var(--h-3); } }
  @media (prefers-reduced-motion: no-preference) {
    .pop { animation: press 0.55s cubic-bezier(0.2, 1.4, 0.4, 1) backwards; }
    .pop:nth-child(2) { animation-delay: 0.12s; } .pop:nth-child(3) { animation-delay: 0.24s; }
    @keyframes press { from { transform: scale(2.1) rotate(-14deg); opacity: 0; } }
  }
</style>
