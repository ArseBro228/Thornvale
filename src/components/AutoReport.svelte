<script lang="ts">
  // v0.40.0: what one Auto-Battle run brought in (the inside of AutoSummary.svelte, which also shows the news of the time away).
  // 0333: four numbers, then the finds that beat what you wear, each a tap away from "Compare"; everything else is one line that unfolds.
  import { __t } from '../lib/i18n/index.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { openSalvage } from '../lib/autosalv.svelte';
  import { rarityName, type InventoryEntry, type Slot } from '../lib/types';
  import { closeSummary, type AutoSession } from '../lib/auto.svelte';
  import { fateOf, groundLeft, rank, type Fate, type Found } from '../lib/autofinds';
  import { lazy } from '../lib/lazy';
  import { num } from '../lib/num';
  import Fold from './Fold.svelte';
  import ItemIcon from './ItemIcon.svelte';
  const CompareCard = lazy('CompareCard');

  let { s, best }: { s: AutoSession; /** the finds that beat what is worn (betterFinds) */ best: { it: Found; piece: InventoryEntry }[] } = $props();
  const WHY: Record<string, string> = {
    'auto-dismantle is off': 'auto-dismantle is off', 'no rules': 'you have no dismantle rules', 'no rule matched': 'no rule matched',
    rarity: 'kept by rarity', enchanted: 'Thornblessed or enchanted', tempered: __t('tempered'), hearted: 'has a heart', better: 'may be better than worn', 'empty slot': 'fills an empty slot',
    'bonus lines': 'kept by bonus count', 'bonus kind': 'has a bonus you keep', spikes: 'has Spikes', 'cannot be dismantled': "can't be dismantled",
  };
  /** Same item, rarity and reason on one line, best first. */
  type Row = { id: string; slot: string; name: string; rarity: string | null; why: string; n: number };
  function rows(fate: Fate): Row[] {
    const m = new Map<string, Row>(), first = new Set(best.map((b) => b.it));
    for (const it of s.items) {
      if (fateOf(it) !== fate || first.has(it)) continue;
      const why = fate === 'dismantled' ? (it.rule ?? '') : fate === 'kept' ? (it.why ? (WHY[it.why] ?? it.why) : '') : '', k = `${it.name}|${it.rarity}|${why}`, g = m.get(k);
      if (g) g.n++; else m.set(k, { id: it.id, slot: it.slot, name: it.name, rarity: it.rarity, why, n: 1 });
    }
    return [...m.values()].sort((a, b) => rank(b.rarity) - rank(a.rarity) || b.n - a.n);
  }
  const kept = $derived(rows('kept')), left = $derived(rows('left')), gone = $derived(rows('dismantled'));
  const sum = (r: Row[]) => r.reduce((n, x) => n + x.n, 0);
  /** One reason shared by every kept item that says the rules never ran. */
  const offHint = $derived.by(() => {
    const w = new Set(s.items.filter((i) => fateOf(i) === 'kept').map((i) => i.why ?? ''));
    return w.size === 1 && (w.has('auto-dismantle is off') || w.has('no rules')) ? [...w][0] : '';
  });
  const res = $derived(
    Object.entries(s.res ?? {})
      .map(([id, n]) => ({ id, n, name: game.resources[id]?.name ?? id, tier: game.resources[id]?.tier ?? 0 }))
      .sort((a, b) => b.tier - a.tier || b.n - a.n),
  );
  const REASON: Record<string, string> = {
    defeat: 'Stopped after a defeat', switched: 'Switched to another monster', stopped: 'Stopped', dark: 'Stopped by the dark: your camp fire could not keep up',
    left: 'You left the group', alone: 'Too few members left', offline: 'Nobody came back for 12 hours',
  };
  const reason = $derived(s.end_reason ? (REASON[s.end_reason] ?? 'Stopped') : 'Still running');
  const mins = $derived(groundLeft(s.ended_at, serverNow()));
  /** The run was where the hero still stands: the Ground tab of the place has them. */
  const near = $derived(game.monsters.find((m) => m.id === s.monster_id)?.zone_id === game.me?.character.location);
  const show = () => { game.wantTab = 'adventure'; game.mapHere = 1; closeSummary(); };
  let look = $state<{ id: number; at: { right: number; top: number } } | null>(null);
  function compare(ev: MouseEvent, id: number) { const r = (ev.currentTarget as HTMLElement).getBoundingClientRect(); look = look?.id === id ? null : { id, at: { right: r.right, top: r.top } }; }
</script>

{#snippet list(items: Row[], kind: Fate)}
  <ul class="list {kind}">
    {#each items as it}
      <li>
        <ItemIcon of={game.itemBrief[it.id] ?? { id: it.id, slot: it.slot as Slot, name: it.name }} rarity={it.rarity ?? 'trash'} size={26} />
        <span class="nm"><span class={it.rarity ?? ''}>{it.name}</span><span class="muted small">{it.rarity ? rarityName(it.rarity) : ''}{it.why && !(kind === 'kept' && offHint) ? ` · ${it.why}` : ''}</span></span>
        {#if it.n > 1}<span class="n">×{num(it.n)}</span>{/if}
      </li>
    {/each}
  </ul>
{/snippet}

<p class="small muted lead">vs <strong>{s.monster_name}</strong> · {reason}{#if s.lost}{' · '}{__t('{0} lost', [num(s.lost)])}{/if}{#if s.ambushes}{' · '}<span class="nb">{__t('ambushes: {0}', [num(s.ambushes)])}</span>{/if}</p>

<div class="stats">
  <div><b>{__t('{0} of {1}', [num(s.won), num(s.fights)])}</b><span>fights won</span></div>
  <div><b>+{num(s.xp)}</b><span>XP</span></div>
  <div><b class="gold">+{num(s.gold)}</b><span>gold{#if s.gold_lost}{' '}(−{num(s.gold_lost)} lost){/if}</span></div>
  <div><b>{num(s.items.length)}</b><span>finds</span></div>
</div>
{#if s.est}
  {#if s.group_run}<p class="small muted est">Nobody of your group was there to see {s.est.toLocaleString()} of these fights, so they were worked out from the group's latest real fights, with the same chances for loot and materials.</p>
  {:else}<p class="small muted est">{s.est.toLocaleString()} of these fights happened while you were away and were worked out from your hero's latest real fights, with the same chances for loot and materials.</p>{/if}
{/if}

{#if best.length}
  <section class="best">
    <h3><span class="up" aria-hidden="true">▲</span> Better than what you wear <span class="muted small">{best.length}</span></h3>
    <ul class="list">
      {#each best as { it, piece } (piece.id)}
        <li>
          <ItemIcon e={piece} size={30} />
          <span class="nm"><strong class={it.rarity ?? ''}>{piece.name || it.name}</strong><span class="muted small">{it.rarity ? rarityName(it.rarity) : ''}{it.why === 'empty slot' ? ` · ${__t('fills an empty slot')}` : ''}</span></span>
          <button class="bagrow cmp" aria-haspopup="dialog" onclick={(ev) => compare(ev, piece.id)}>Compare</button>
        </li>
      {/each}
    </ul>
  </section>
{/if}

{#if left.length}
  <div class="ground small">
    <span>⤓ {mins > 0 ? __t('Your bag was full. On the ground where you fought: {0}, for {1} more min at most', [num(sum(left)), mins]) : __t('Your bag was full. Left on the ground, and gone by now: {0}', [num(sum(left))])}</span>
    {#if mins > 0 && near}<button class="small" onclick={show}>Show</button>{/if}
  </div>
  <Fold id="auto-left" plain title={__t('Left behind')} note={num(sum(left))}>{@render list(left, 'left')}</Fold>
{/if}
{#if kept.length}
  <Fold id="auto-kept" plain title={best.length ? __t('More in your bag') : __t('In your bag')} note={num(sum(kept))}>
    {#if offHint}<p class="small hint">Nothing was dismantled because {offHint === 'no rules' ? 'you have no dismantle rules yet' : 'auto-dismantle is switched off'}. <button class="link small" onclick={openSalvage}>Set up auto-dismantle</button></p>{/if}
    {@render list(kept, 'kept')}
  </Fold>
{/if}
{#if gone.length}<Fold id="auto-gone" plain title={__t('Dismantled')} note={num(sum(gone))}>{@render list(gone, 'dismantled')}</Fold>{/if}
{#if res.length}
  <Fold id="auto-res" plain start={!best.length} title={__t('Materials')} note={num(res.reduce((n, r) => n + r.n, 0))}>
    <ul class="chips">{#each res as r (r.id)}<li><span>{r.name}</span> <b>×{num(r.n)}</b></li>{/each}</ul>
  </Fold>
{/if}
{#if !s.items.length && !res.length}<p class="small muted">No items dropped.</p>{/if}

{#if look}<CompareCard id={look.id} at={look.at} onclose={() => (look = null)} />{/if}

<style>
  h3 { margin: 0 0 0.2rem; font-size: 0.95rem; }
  .lead { margin: 0; }
  .stats { display: grid; grid-template-columns: 1.3fr 1.2fr 1.2fr 0.8fr; gap: 0.4rem; }
  .stats div { background: rgba(255, 255, 255, 0.04); border: 1px solid var(--line); border-radius: 8px; padding: 0.4rem 0.5rem; display: flex; flex-direction: column; min-width: 0; }
  .stats b { font-size: 1.05rem; font-variant-numeric: tabular-nums; } .stats span { font-size: max(0.75rem, var(--fs-min)); color: var(--muted); }
  .stats b, .nb { white-space: nowrap; }
  .gold { color: var(--accent); }
  .best { padding: 0.55rem 0.6rem 0.3rem; border-radius: 10px; border: 1px solid color-mix(in srgb, var(--good) 55%, var(--line)); background: color-mix(in srgb, var(--good) 7%, transparent); }
  .up { color: var(--good); }
  .list { list-style: none; margin: 0; padding: 0; }
  .list li { display: flex; gap: 0.55rem; align-items: center; padding: 0.3rem 0; border-bottom: 1px solid rgba(255, 255, 255, 0.05); }
  .list li:last-child { border-bottom: 0; }
  .list:is(.dismantled, .left) :global(.tile) { filter: grayscale(0.6); }
  .nm { flex: 1; display: flex; flex-direction: column; min-width: 0; line-height: 1.2; overflow-wrap: anywhere; }
  .n { flex: none; font-variant-numeric: tabular-nums; }
  .cmp { flex: none; min-height: var(--h-2, 2.5rem); }
  @media (max-width: 480px) {
    .stats { grid-template-columns: 1.15fr 1fr; }
    .stats b { font-size: 1rem; }
    .best { padding-inline: 0.5rem; }
    .best h3 { letter-spacing: 0.02em; }
    .best .list li { gap: 0.45rem; }
    .cmp { padding-inline: 0.55rem; font-size: 0.9rem; }
  }
  .ground { display: flex; align-items: center; gap: 0.6rem; padding: 0.45rem 0.6rem; border-radius: 8px; border: 1px solid color-mix(in srgb, var(--accent) 40%, var(--line)); }
  .ground > span { flex: 1; min-width: 0; }
  .hint { color: #e0a35a; margin: 0; }
  .chips { list-style: none; margin: 0; padding: 0; display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .chips li { border: 1px solid var(--line); border-radius: 999px; padding: 0.1rem 0.55rem; font-size: 0.82rem; }
</style>
