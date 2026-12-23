<script lang="ts">
  import { fmtDur } from '../lib/i18n/index.svelte';
  import { game } from '../lib/game.svelte';
  import { openSalvage } from '../lib/autosalv.svelte';
  import { rarityName } from '../lib/types';
  import { autoS, closeSummary } from '../lib/auto.svelte';
  import { itemGlyph } from '../lib/icons';
  import ItemIcon from './ItemIcon.svelte';
  /** v0.13.1: the icon of a dropped item, from its template. */
  const glyph = (id: string, slot: string, name: string) => itemGlyph(game.itemBrief[id] ?? { slot, name }, game.weaponTypes);

  const s = $derived(autoS.showing!);
  const live = $derived(!s.ended_at);
  const secs = $derived(Math.max(0, Math.round(((s.ended_at ? new Date(s.ended_at).getTime() : Date.now()) - new Date(s.started_at).getTime()) / 1000)));
  const RANK: Record<string, number> = { mythical: 7, legendary: 6, epic: 5, rare: 4, uncommon: 3, common: 2, trash: 1 };
  type Fate = 'kept' | 'dismantled' | 'left';
  const fateOf = (it: { fate?: Fate; salvaged: boolean }): Fate => it.fate ?? (it.salvaged ? 'dismantled' : 'kept');
  const WHY: Record<string, string> = {
    'auto-dismantle is off': 'auto-dismantle is off', 'no rules': 'you have no dismantle rules', 'no rule matched': 'no rule matched',
    rarity: 'kept by rarity', enchanted: 'Thornblessed or enchanted', tempered: 'tempered', hearted: 'has a heart', better: 'better than worn', 'empty slot': 'fills an empty slot',
    'bonus lines': 'kept by bonus count', 'bonus kind': 'has a bonus you keep', spikes: 'has Spikes', 'cannot be dismantled': "can't be dismantled",
  };
  /** Same item + rarity + fate grouped, best first; kept things first, then left behind, then dismantled. */
  const FORDER: Record<Fate, number> = { kept: 0, left: 1, dismantled: 2 };
  const items = $derived.by(() => {
    const m = new Map<string, { id: string; slot: string; name: string; rarity: string | null; fate: Fate; why: string; n: number }>();
    for (const it of s.items) {
      const fate = fateOf(it);
      const why = fate === 'dismantled' ? (it.rule ?? '') : fate === 'kept' ? (it.why ? (WHY[it.why] ?? it.why) : '') : '';
      const k = `${it.name}|${it.rarity}|${fate}|${why}`;
      const g = m.get(k);
      if (g) g.n++;
      else m.set(k, { id: it.id, slot: it.slot, name: it.name, rarity: it.rarity, fate, why, n: 1 });
    }
    return [...m.values()].sort((a, b) => FORDER[a.fate] - FORDER[b.fate] || (RANK[b.rarity ?? ''] ?? 0) - (RANK[a.rarity ?? ''] ?? 0) || b.n - a.n);
  });
  const nFate = $derived.by(() => {
    const n: Record<Fate, number> = { kept: 0, dismantled: 0, left: 0 };
    for (const it of s.items) n[fateOf(it)]++;
    return n;
  });
  /** One reason shared by every kept item that says the rules never ran. */
  const offHint = $derived.by(() => {
    const w = new Set(s.items.filter((i) => fateOf(i) === 'kept').map((i) => i.why ?? ''));
    return w.size === 1 && (w.has('auto-dismantle is off') || w.has('no rules')) ? [...w][0] : '';
  });
  let show = $state<'all' | Fate>('all');
  const byRarity = $derived.by(() => {
    const n: Record<string, number> = {};
    for (const it of s.items) n[it.rarity ?? 'trash'] = (n[it.rarity ?? 'trash'] ?? 0) + 1;
    return Object.entries(n).sort((a, b) => (RANK[b[0]] ?? 0) - (RANK[a[0]] ?? 0));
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
  const winPct = $derived(s.fights ? Math.round((100 * s.won) / s.fights) : 0);
</script>

<div class="backdrop" role="presentation" onclick={closeSummary}>
  <div class="panel sum stack" role="dialog" aria-label="Auto-Battle summary" tabindex="-1" onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && closeSummary()}>
    <div class="spread">
      <h2>⟳ Auto-Battle {live ? 'so far' : 'summary'}</h2>
      <button class="link" onclick={closeSummary} aria-label="Close">✕</button>
    </div>
    <p class="small muted">vs <strong>{s.monster_name}</strong> · {fmtDur(secs)} · {reason}</p>

    <div class="stats">
      <div><b>{s.fights}</b><span>fights</span></div>
      <div><b class="good">{s.won}</b><span>won ({winPct}%)</span></div>
      <div><b class:bad={s.lost > 0}>{s.lost}</b><span>lost</span></div>
      <div><b>{s.xp.toLocaleString()}</b><span>XP</span></div>
      <div><b class="gold">+{s.gold.toLocaleString()}</b><span>gold{#if s.gold_lost} (−{s.gold_lost.toLocaleString()} lost){/if}</span></div>
      {#if s.ambushes}<div><b>{s.ambushes}</b><span>ambushes</span></div>{/if}
    </div>
    {#if s.est}
      <p class="small muted est">{s.est.toLocaleString()} of these fights happened while you were away and were worked out from your hero's latest real fights, with the same chances for loot and materials.</p>
    {/if}

    <h3>Materials <span class="muted small">into the Resource Bag</span></h3>
    {#if res.length}
      <ul class="chips">{#each res as r (r.id)}<li><span>{r.name}</span> <b>×{r.n}</b></li>{/each}</ul>
    {:else}<p class="small muted">No materials.</p>{/if}

    <h3>Items <span class="muted small">{s.items.length} dropped</span></h3>
    {#if byRarity.length}<p class="small">{#each byRarity as [r, n], i (r)}{i ? ' · ' : ''}<span class={r}>{n} {rarityName(r)}</span>{/each}</p>{/if}
    {#if s.items.length}
      <div class="fates">
        <button class="fchip" class:on={show === 'all'} onclick={() => (show = 'all')}>All {s.items.length}</button>
        <button class="fchip keep" class:on={show === 'kept'} onclick={() => (show = 'kept')}>🎒 In your bag {nFate.kept}</button>
        <button class="fchip dis" class:on={show === 'dismantled'} onclick={() => (show = 'dismantled')}>🔨 Dismantled {nFate.dismantled}</button>
        {#if nFate.left}<button class="fchip left" class:on={show === 'left'} onclick={() => (show = 'left')}>✕ Left behind {nFate.left}</button>{/if}
      </div>
      {#if offHint}<p class="small hint">Nothing was dismantled because {offHint === 'no rules' ? 'you have no dismantle rules yet' : 'auto-dismantle is switched off'}. <button class="link small" onclick={openSalvage}>Set up auto-dismantle</button></p>{/if}
      {#if nFate.left}<p class="small hint">Your bag was full, so {nFate.left} item{nFate.left === 1 ? '' : 's'} that no rule dismantles stayed on the ground where you fought. They lie there for 30 minutes: open the Ground tab of that place to pick them up.</p>{/if}
    {/if}
    {#if items.length}
      <ul class="list">
        {#each items.filter((x) => show === 'all' || x.fate === show) as it (it.name + it.rarity + it.fate + it.why)}
          <li class={it.fate}>
            <span class="ic"><ItemIcon kind={glyph(it.id, it.slot, it.name)} rarity={it.rarity ?? 'trash'} size={26} />{#if it.fate === 'dismantled'}<span class="hm" title="Dismantled">🔨</span>{/if}</span>
            <span class="nm">
              <span class="{it.rarity ?? ''} name">{it.name}</span>
              <span class="muted small">{it.rarity ? rarityName(it.rarity) : ''}{it.fate === 'kept' && it.why && !offHint ? ` · ${it.why}` : ''}</span>
            </span>
            {#if it.fate === 'dismantled'}<span class="tag dis small" title={it.why ? `Rule: ${it.why}` : ''}>🔨 Dismantled{it.why ? ` · ${it.why}` : ''}</span>
            {:else if it.fate === 'left'}<span class="tag left small">⤓ On the ground</span>{/if}
            <span class="n">×{it.n}</span>
          </li>
        {/each}
      </ul>
    {:else}<p class="small muted">No items dropped.</p>{/if}

    <div class="row end"><button class="primary" onclick={closeSummary}>{live ? 'Back to the map' : 'Done'}</button></div>
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.55); z-index: 60; display: flex; align-items: center; justify-content: center; padding: 1rem; }
  .sum { width: min(520px, 100%); max-height: 88vh; overflow-y: auto; margin: 0; }
  h2 { margin: 0; font-size: 1.2rem; } h3 { margin: 0.4rem 0 0; font-size: 0.95rem; }
  .stats { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.4rem; }
  .stats div { background: rgba(255, 255, 255, 0.04); border: 1px solid var(--line); border-radius: 8px; padding: 0.4rem 0.5rem; display: flex; flex-direction: column; }
  .stats b { font-size: 1.15rem; } .stats span { font-size: max(0.75rem, var(--fs-min)); color: var(--muted); }
  .gold { color: var(--accent); }
  .list { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.2rem; }
  .list li { display: flex; gap: 0.5rem; align-items: center; padding: 0.25rem 0.4rem; border-bottom: 1px solid rgba(255, 255, 255, 0.05); }
  .list li.dismantled { background: rgba(224, 163, 90, 0.06); }
  .list li.dismantled .name, .list li.left .name { text-decoration: line-through; text-decoration-color: rgba(255, 255, 255, 0.35); opacity: 0.7; }
  .list li.dismantled :global(.tile), .list li.left :global(.tile) { opacity: 0.5; filter: grayscale(0.6); }
  .ic { position: relative; display: inline-flex; flex: none; }
  .hm { position: absolute; right: -5px; bottom: -5px; font-size: max(0.72rem, var(--fs-min)); line-height: 1; }
  .nm { display: flex; flex-direction: column; min-width: 0; line-height: 1.2; }
  .tag.dis { border-color: rgba(224, 163, 90, 0.6); color: #e0a35a; white-space: nowrap; }
  .tag.left { border-color: rgba(200, 90, 90, 0.6); color: #d98080; white-space: nowrap; }
  .fates { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .fchip { border-radius: 999px; padding: 0.1rem 0.6rem; font-size: 0.8rem; }
  .fchip.on { border-color: var(--accent); color: var(--accent); }
  .hint { color: #e0a35a; margin: 0; }
  .list .n { margin-left: auto; font-variant-numeric: tabular-nums; }
  .tag { border: 1px solid var(--line); border-radius: 999px; padding: 0 0.4rem; color: var(--muted); }
  .chips { list-style: none; margin: 0; padding: 0; display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .chips li { border: 1px solid var(--line); border-radius: 999px; padding: 0.1rem 0.55rem; font-size: 0.82rem; }
  .end { justify-content: flex-end; }
</style>
