<script lang="ts">
  // v0.12.6: a monster's card on the unified map: stats, your record and what it can drop, with chances
  // worked out from the same loot tables the server rolls on.
  import { game } from '../lib/game.svelte';
  import { supabase } from '../lib/supabase';
  import { monsterIcon } from '../lib/areas';
  import { DMG_INFO, rarityName, resistList, SLOT_LABEL, type Monster } from '../lib/types';

  let { monster, onclose, onfight, onauto }: { monster: Monster; onclose: () => void; onfight?: () => void; onauto?: () => void } = $props();

  const me = $derived(game.me!);
  const rec = $derived(me.records[monster.id]);
  const zone = $derived(game.zones.find((z) => z.id === monster.zone_id));
  type Drop = { id: string; pct: number };
  let drops = $state<Drop[] | null>(null);
  const lootPct = $derived(Number(me.perk_effects?.loot_pct ?? 0));

  $effect(() => {
    const m = monster;
    drops = null;
    void (async () => {
      if (m.kind === 'boss') {
        const { data } = await supabase.from('monster_loot').select('item_id').eq('monster_id', m.id);
        const l = (data ?? []) as { item_id: string }[];
        drops = l.map((x) => ({ id: x.item_id, pct: 100 / Math.max(1, l.length) }));
      } else {
        const { data } = await supabase.from('zone_loot').select('item_id, chance').eq('zone_id', m.zone_id);
        // Each item rolls its own chance (x3 for monsters that ambush), then one of the hits drops.
        const mul = (m.kind === 'aggressive' ? 3 : 1) * (1 + lootPct);
        drops = ((data ?? []) as { item_id: string; chance: number }[])
          .map((x) => ({ id: x.item_id, pct: Math.min(90, Number(x.chance) * mul * 100) }))
          .sort((a, b) => b.pct - a.pct);
      }
    })();
  });
  const pct = (p: number) => (p >= 10 ? Math.round(p) : p >= 1 ? p.toFixed(1) : p.toFixed(2)) + '%';
  const item = (id: string) => game.itemBrief[id];
</script>

<div class="backdrop" role="presentation" onclick={onclose}>
  <div class="panel modal stack" role="dialog" aria-label="{monster.name}" tabindex="-1" onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && onclose()}>
    <div class="head">
      <span class="av">{monsterIcon(monster)}</span>
      <div class="grow">
        <h2>{monster.name} <span class="muted lv">lv {monster.level}</span>
          {#if monster.kind === 'boss'}<span class="tag boss">boss</span>{:else if monster.kind === 'aggressive'}<span class="tag ag">ambusher</span>{/if}</h2>
        <div class="small muted">{zone?.name}{monster.flavor ? ` · ${monster.flavor}` : ''}</div>
      </div>
      <button onclick={onclose} aria-label="Close">✕</button>
    </div>
    <div class="stats">
      <div>HP<b>{monster.hp.toLocaleString()}</b></div>
      <div>Attack<b>{monster.atk.toLocaleString()}</b></div>
      <div>Your record<b>{rec?.kills ?? 0} – {rec?.deaths ?? 0}</b></div>
      <div>Best hit<b>{rec?.best_hit ?? '—'}</b></div>
    </div>
    {#if monster.dmg_type || resistList(monster.resist).length}
      <div class="chips">
        {#if monster.dmg_type}<span class="chip" style="color:{DMG_INFO[monster.dmg_type].color}">{DMG_INFO[monster.dmg_type].icon} deals {DMG_INFO[monster.dmg_type].name.toLowerCase()}</span>{/if}
        {#each resistList(monster.resist) as r (r.type)}
          <span class="chip {r.v < 0 ? 'wk' : 'rs'}">{DMG_INFO[r.type].icon} {r.v < 0 ? 'weak to' : 'resists'} {DMG_INFO[r.type].name.toLowerCase()} {Math.round(Math.abs(r.v) * 100)}%</span>
        {/each}
      </div>
    {/if}
    <table>
      <thead><tr><th>Possible drops</th><th>Base rarity</th><th class="n">Chance</th></tr></thead>
      <tbody>
        <tr><td>🪙 Gold and XP</td><td class="muted">—</td><td class="n">every win</td></tr>
        {#if drops === null}
          <tr><td colspan="3" class="muted small">Looking it up…</td></tr>
        {:else}
          {#each drops as d (d.id)}
            {@const it = item(d.id)}
            <tr>
              <td>{it?.name ?? d.id} <span class="muted small">{it ? (SLOT_LABEL[it.slot] ?? it.slot) : ''}</span></td>
              <td class={it?.rarity ?? ''}>{rarityName(it?.rarity)}</td>
              <td class="n"><span class="pct" style="width:{Math.max(3, Math.min(60, d.pct * 2))}px"></span>{pct(d.pct)}</td>
            </tr>
          {/each}
        {/if}
      </tbody>
    </table>
    <p class="small muted">
      {#if monster.kind === 'boss'}A boss always drops one of these.
      {:else}Each item has its own chance{monster.kind === 'aggressive' ? ' (ambushers drop three times as often)' : ''}{lootPct ? `, plus your +${Math.round(lootPct * 100)}% from skills` : ''}; at most one item drops per win. Rarity and stats are rolled when it drops.{/if}
    </p>
    {#if onfight || onauto}
      <div class="row">
        {#if onfight}<button class="primary grow" onclick={onfight}>⚔ {monster.kind === 'boss' ? 'Challenge' : 'Fight'}</button>{/if}
        {#if onauto}<button class="grow" onclick={onauto}>⟳ Auto-Battle</button>{/if}
      </div>
    {/if}
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 30; padding: 1rem; }
  .modal { width: min(640px, 100%); max-height: 90dvh; overflow-y: auto; }
  .head { display: flex; gap: 0.7rem; align-items: center; }
  .head h2 { margin: 0; }
  .lv { font-size: 0.9rem; font-weight: 400; }
  .av { width: 48px; height: 48px; border-radius: 10px; background: #141210; border: 1px solid var(--line); display: grid; place-items: center; font-size: 26px; flex: none; }
  .grow { flex: 1; }
  .tag { font-size: 0.7rem; padding: 1px 7px; border-radius: 999px; border: 1px solid; margin-left: 6px; font-weight: 400; vertical-align: middle; }
  .tag.ag { color: #f0a090; border-color: #7a3d31; }
  .tag.boss { color: #e8973a; border-color: #8a5a20; }
  .stats { display: grid; grid-template-columns: repeat(4, 1fr); gap: 6px; }
  .stats div { background: #141210; border: 1px solid var(--line); border-radius: 8px; padding: 6px 8px; font-size: 0.75rem; color: var(--muted); }
  .stats b { display: block; font-size: 1rem; color: var(--text); }
  @media (max-width: 500px) { .stats { grid-template-columns: repeat(2, 1fr); } }
  .chips { display: flex; flex-wrap: wrap; gap: 6px; }
  .chip { border: 1px solid var(--line); border-radius: 999px; padding: 2px 9px; font-size: 0.75rem; background: #221e18; }
  .chip.wk { color: #f0a090; border-color: #7a3d31; }
  .chip.rs { color: #a8d890; border-color: #4b6b3c; }
  table { width: 100%; border-collapse: collapse; font-size: 0.9rem; }
  td, th { padding: 5px 6px; border-bottom: 1px solid #2e2922; text-align: left; }
  th { font-size: 0.7rem; color: var(--muted); letter-spacing: 0.08em; font-weight: 400; text-transform: uppercase; }
  .n { text-align: right; white-space: nowrap; font-variant-numeric: tabular-nums; }
  .pct { display: inline-block; height: 6px; border-radius: 3px; background: var(--accent); vertical-align: middle; margin-right: 6px; }
</style>
