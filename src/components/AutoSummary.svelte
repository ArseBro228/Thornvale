<script lang="ts">
  import { fmtDur } from '../lib/i18n/index.svelte';
  import { game } from '../lib/game.svelte';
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
  /** Same item + rarity + fate grouped, best first. */
  const items = $derived.by(() => {
    const m = new Map<string, { id: string; slot: string; name: string; rarity: string | null; salvaged: boolean; n: number }>();
    for (const it of s.items) {
      const k = `${it.name}|${it.rarity}|${it.salvaged}`;
      const g = m.get(k);
      if (g) g.n++;
      else m.set(k, { id: it.id, slot: it.slot, name: it.name, rarity: it.rarity, salvaged: it.salvaged, n: 1 });
    }
    return [...m.values()].sort((a, b) => (RANK[b.rarity ?? ''] ?? 0) - (RANK[a.rarity ?? ''] ?? 0) || Number(a.salvaged) - Number(b.salvaged) || b.n - a.n);
  });
  const byRarity = $derived.by(() => {
    const n: Record<string, number> = {};
    for (const it of s.items) n[it.rarity ?? 'trash'] = (n[it.rarity ?? 'trash'] ?? 0) + 1;
    return Object.entries(n).sort((a, b) => (RANK[b[0]] ?? 0) - (RANK[a[0]] ?? 0));
  });
  const kept = $derived(s.items.filter((i) => !i.salvaged).length);
  const res = $derived(
    Object.entries(s.res ?? {})
      .map(([id, n]) => ({ id, n, name: game.resources[id]?.name ?? id, tier: game.resources[id]?.tier ?? 0 }))
      .sort((a, b) => b.tier - a.tier || b.n - a.n),
  );
  const reason = $derived(
    s.end_reason === 'defeat' ? 'Stopped after a defeat' : s.end_reason === 'switched' ? 'Switched to another monster' : s.end_reason === 'stopped' ? 'Stopped' : 'Still running',
  );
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

    <h3>Materials <span class="muted small">into the Resource Bag</span></h3>
    {#if res.length}
      <ul class="chips">{#each res as r (r.id)}<li><span>{r.name}</span> <b>×{r.n}</b></li>{/each}</ul>
    {:else}<p class="small muted">No materials.</p>{/if}

    <h3>Items <span class="muted small">{s.items.length} dropped{#if s.items.length !== kept} · {s.items.length - kept} auto-dismantled{/if}</span></h3>
    {#if byRarity.length}<p class="small">{#each byRarity as [r, n], i (r)}{i ? ' · ' : ''}<span class={r}>{n} {rarityName(r)}</span>{/each}</p>{/if}
    {#if items.length}
      <ul class="list">
        {#each items as it (it.name + it.rarity + it.salvaged)}
          <li class:salv={it.salvaged}>
            <ItemIcon kind={glyph(it.id, it.slot, it.name)} rarity={it.rarity ?? 'trash'} size={24} />
            <span class={it.rarity ?? ''}>{it.name}</span>
            {#if it.rarity}<span class="muted small">{rarityName(it.rarity)}</span>{/if}
            {#if it.salvaged}<span class="tag small">dismantled</span>{/if}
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
  .stats { display: grid; grid-template-columns: repeat(3, 1fr); gap: 0.4rem; }
  .stats div { background: rgba(255, 255, 255, 0.04); border: 1px solid var(--line); border-radius: 8px; padding: 0.4rem 0.5rem; display: flex; flex-direction: column; }
  .stats b { font-size: 1.15rem; } .stats span { font-size: 0.75rem; color: var(--muted); }
  .gold { color: var(--accent); }
  .list { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.2rem; }
  .list li { display: flex; gap: 0.5rem; align-items: center; padding: 0.25rem 0.4rem; border-bottom: 1px solid rgba(255, 255, 255, 0.05); }
  .list li.salv > span:first-child { opacity: 0.65; }
  .list .n { margin-left: auto; font-variant-numeric: tabular-nums; }
  .tag { border: 1px solid var(--line); border-radius: 999px; padding: 0 0.4rem; color: var(--muted); }
  .chips { list-style: none; margin: 0; padding: 0; display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .chips li { border: 1px solid var(--line); border-radius: 999px; padding: 0.1rem 0.55rem; font-size: 0.82rem; }
  .end { justify-content: flex-end; }
</style>
