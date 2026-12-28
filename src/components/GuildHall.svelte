<script lang="ts">
  // v0.33.4: Guild Hall upgrades, bought with stars (never spent), gold and materials.
  import { __t, plural, trData } from '../lib/i18n/index.svelte';
  import { onMount } from 'svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game } from '../lib/game.svelte';
  import { buyUpgrade, hall, loadHall, type HallUpgrade } from '../lib/guildhall.svelte';
  import { starText } from '../lib/guildwar.svelte';
  import { num } from '../lib/num';

  let open = $state(false);
  onMount(() => void loadHall());
  // Re-read when the hero moves, so the buy buttons follow them into a capital's hall.
  $effect(() => {
    void game.me?.character.city_spot;
    void loadHall();
  });

  const d = $derived(hall.data);
  const leader = $derived(d?.rank === 'leader');
  const tiers = $derived([1, 2, 3, 4, 5].map((t) => ({ t, ups: (d?.upgrades ?? []).filter((u) => u.tier === t) })));
  const short = (m: { qty: number; store: number; bag: number }) => m.store + m.bag < m.qty;
  const canBuy = (u: HallUpgrade) =>
    !!d && leader && !!d.hall && !u.owned && d.stars >= u.tier && (d.treasury ?? 0) >= u.gold && !u.mats.some(short);

  async function buy(u: HallUpgrade) {
    const mats = u.mats.map((m) => `${m.qty} ${m.name ?? m.id}`).join(', ');
    if (!await confirm(`Buy the ${u.name} for ${num(u.gold)} gold from the treasury${mats ? __t(' and {0}', [mats]) : ''}?`)) return;
    await buyUpgrade(u);
  }
</script>

{#if d && d.guild}
  <div class="panel stack">
    <button class="link small" aria-expanded={open} onclick={() => (open = !open)}>
      {open ? 'Hide the Guild Hall upgrades' : 'Guild Hall upgrades'}
      {#if d.stars}<span class="stars">{starText(d.stars)}</span>{/if}
    </button>
    {#if open}
      <p class="small muted">
        Each guild star opens one row of upgrades. Stars are never spent: an upgrade costs gold from the treasury and materials,
        taken from the guild storehouse first, then from your bag. If Glory fades and the guild loses stars, upgrades
        above its stars switch off until it earns them back.
      </p>
      {#if d.hall}
        <p class="small good">You are at the Guild Hall of {d.hall}.{#if !leader}{' '}Only the guild leader can buy upgrades.{/if}</p>
      {:else}
        <p class="small muted">Upgrades are bought by the leader at the Guild Hall of a capital: {d.capitals.map((x) => trData(x)).join(', ')}.</p>
      {/if}
      {#each tiers as { t, ups } (t)}
        <div class="tier" class:locked={d.stars < t}>
          <div class="small"><strong>{'★'.repeat(t)}</strong> <span class="muted">{d.stars >= t ? 'open' : __t('needs {0}', [plural(t, 'star', 'stars')])}</span></div>
          {#each ups as u (u.id)}
            <div class="item small">
              <div class="grow">
                <strong>{u.name}</strong>
                {#if u.owned}<span class={u.on ? 'good' : 'warn'}> · {u.on ? 'active' : 'switched off (not enough stars)'}</span>{/if}
                <div class="muted">{u.blurb}</div>
                {#if !u.owned}
                  <div class="muted">
                    <span class:bad={(d.treasury ?? 0) < u.gold}>{num(u.gold)} gold</span>{#each u.mats as m (m.id)}{' '}· <span class:bad={short(m)}>{m.qty} {m.name ?? m.id} ({m.store + m.bag})</span>{/each}
                  </div>
                {/if}
              </div>
              {#if !u.owned && leader && d.hall && d.stars >= t}
                <button class="small" disabled={game.busy || !canBuy(u)} aria-label={__t('Buy: {0}', [u.name])} onclick={() => buy(u)}>Buy</button>
              {/if}
            </div>
          {/each}
        </div>
      {/each}
    {/if}
  </div>
{/if}

<style>
  .tier { border-top: 1px solid var(--line); padding-top: 0.35rem; }
  .tier.locked strong { color: var(--muted); }
  .bad { color: var(--bad-text); }
  button.small { min-height: var(--h-2); }
  @media (pointer: coarse) { button.small { min-height: var(--h-3); } }
  .stars { color: #e8c25a; }
</style>
