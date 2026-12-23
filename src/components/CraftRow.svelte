<script lang="ts">
  // v0.36.5: Craftsmen's Row: six workshops for rent. The open one is the same bench as the city's, without a fee and with the bonuses of its grade.
  import { onMount } from 'svelte';
  import Info from './Info.svelte';
  import Metal from './Metal.svelte';
  import PlaceIcon from './PlaceIcon.svelte';
  import Workshop from './Workshop.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { homes, improveShop, loadHomes, longTime, pct, rentShop, secsTo, SHOP_KINDS, SHOP_ORDER } from '../lib/homes.svelte';
  import type { Station } from '../lib/types';

  onMount(() => { void loadHomes(); });
  const me = $derived(game.me!);
  const st = $derived(homes.state?.city === me.character.location ? homes.state : null);
  const gold = $derived(me.character.gold);
  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 1000); return () => clearInterval(t); });

  const saved = localStorage.getItem('tv-rent-shop') as Station | null;
  let picked = $state<Station | null>(saved && SHOP_ORDER.includes(saved) ? saved : null);
  function pick(s: Station) { picked = s; localStorage.setItem('tv-rent-shop', s); }
  const shopOf = (s: Station) => st?.shops.find((x) => x.station === s) ?? null;
  /** The one you last looked at, else one you rent, else the first. */
  const cur = $derived<Station>(picked ?? st?.shops.find((x) => x.open)?.station ?? st?.shops[0]?.station ?? SHOP_ORDER[0]);
  const shop = $derived(shopOf(cur));
  const left = $derived(shop ? secsTo(shop.paid_until, now) : 0);
  const open = $derived(left > 0);
  const grade = $derived(st ? st.grades[(shop?.grade ?? 1) - 1] : null);
  const next = $derived(st && shop ? (st.grades[shop.grade] ?? null) : null);
  const have = (id: string) => (me.resources?.[id] ?? 0) + (st?.home?.goods[id] ?? 0);
  const upGold = $derived((next?.gold ?? 0) + (open ? (shop?.up_rent ?? 0) : 0));
  const canUp = $derived(!!next && open && gold >= upGold && Object.entries(next.mats).every(([id, n]) => have(id) >= n));
  // A job that was begun while the rent was paid goes on after it: the bench stays on the screen until it is done.
  const working = $derived(me.character.action === 'craft' && !!me.character.craft_job?.shop);
  const busy = $derived(game.busy || !!me.character.action);
  async function improve() {
    if (next && (await confirm(__t('Pay {0} gold and the materials for a better workshop? From now on the rent is {1} gold a day.', [upGold.toLocaleString(), next.rent.toLocaleString()])))) void improveShop(cur);
  }
  async function pay(days: 1 | 7 | 30) {
    const cost = days === 1 ? grade!.rent : days === 7 ? grade!.week : grade!.month;
    if (cost >= 1000 && !(await confirm(__t('Pay {0} gold of rent?', [cost.toLocaleString()])))) return;
    void rentShop(cur, days);
  }
</script>

<div class="row-of stack">
{#if !st || !grade}
  <div class="panel"><p class="muted small">Jory looks for the rent book…</p></div>
{:else}
  <div class="panel stack">
    <h3>Workshops for rent<Info><p>Pay the rent and the bench is yours: nobody asks a fee for the work, however much you make. The city's own workshops stay as they are.</p><p>If the rent runs out, the workshop closes, but it keeps its grade. Pay again and it opens as you left it. Work that has begun is finished.</p><p>A house in the same city halves the rent. A week costs six days, a month twenty-four.</p></Info></h3>
    <p class="story">“Six doors, six benches, no questions. Pay on time and we will be friends.”</p>
    <div class="shops" role="tablist" aria-label="Workshops for rent">
      {#each SHOP_ORDER as s (s)}
        {@const x = shopOf(s)}
        {@const l = x ? secsTo(x.paid_until, now) : 0}
        <button role="tab" class="shop" class:on={cur === s} class:lit={l > 0} aria-selected={cur === s} onclick={() => pick(s)}>
          <PlaceIcon name={SHOP_KINDS[s].icon} size={26} />
          <span class="st"><strong>{SHOP_KINDS[s].short}</strong>
            <span class="small {l > 0 ? 'good' : x ? 'bad' : 'muted'}">{l > 0 ? __t('{0} left', [longTime(l)]) : x ? 'closed: rent not paid' : 'for rent'}</span></span>
        </button>
      {/each}
    </div>
    <div class="deal stack">
      <div class="spread">
        <span><strong class="big">{SHOP_KINDS[cur].name}</strong> <span class="muted small">{shop ? grade.name : SHOP_KINDS[cur].makes}</span></span>
        {#if shop}<span class="pips" title="Grade {shop.grade} of {st.grades.length}" aria-label="Grade {shop.grade} of {st.grades.length}">{#each st.grades as g (g.grade)}<i class:f={g.grade <= shop.grade}></i>{/each}</span>{/if}
      </div>
      <div class="facts small">
        <span>Fee for the work: <strong class="good">none</strong></span>
        <span>Patterns up to <Metal t={grade.tier} /></span>
        <span>Quality bonus <strong>+{pct(grade.quality)}</strong></span>
        <span>Work {pct(grade.speed)} faster</span>
      </div>
      <div class="row pay">
        <button class:primary={!open} disabled={busy || gold < grade.rent} onclick={() => pay(1)}>1 day · {grade.rent.toLocaleString()}g</button>
        <button disabled={busy || gold < grade.week} onclick={() => pay(7)}>7 days · {grade.week.toLocaleString()}g</button>
        <button disabled={busy || gold < grade.month} onclick={() => pay(30)}>30 days · {grade.month.toLocaleString()}g</button>
        <span class="small {open ? 'good' : 'muted'}">{open ? __t('Paid for {0}', [longTime(left)]) : shop ? 'The door is locked until you pay.' : ''}</span>
      </div>
      <p class="small muted note">{st.half ? 'Half the rent: you have a house in this city.' : 'With a house in this city you would pay half the rent.'}</p>
      {#if next}
        <div class="next stack">
          <div class="facts small"><strong>{next.name}</strong><span>Patterns up to <Metal t={next.tier} /></span><span>Quality bonus <strong>+{pct(next.quality)}</strong></span><span>Work {pct(next.speed)} faster</span><span>Rent {next.rent.toLocaleString()} gold a day</span></div>
          <div class="cost small">
            <span class:bad={gold < upGold} class:good={gold >= upGold}>{upGold.toLocaleString()} gold</span>
            {#each Object.entries(next.mats) as [id, n] (id)}<span class:bad={have(id) < n} class:good={have(id) >= n}>{n} × {game.resources[id]?.name ?? id} <span class="muted">({have(id).toLocaleString()})</span></span>{/each}
            <Info>You pay this once. {open && shop!.up_rent ? `It includes ${shop!.up_rent.toLocaleString()} gold: the higher rent for the days you have already paid.` : 'The rent must be paid to improve a workshop.'} Materials are taken from your Resource Bag first, then from the chest of your house here.</Info>
            <button disabled={busy || !canUp} onclick={improve}>Improve</button>
          </div>
        </div>
      {/if}
    </div>
  </div>
  {#if open || working}
    <Workshop npc={null} station={cur} />
  {/if}
  {#if st.elsewhere.length}
    <div class="panel">
      <h3>Your workshops in other cities</h3>
      {#each st.elsewhere as x (`${x.city}:${x.station}`)}
        <div class="line small"><span class="grow">{game.zones.find((z) => z.id === x.city)?.name ?? x.city} · {SHOP_KINDS[x.station].name} <span class="muted">{st.grades[x.grade - 1]?.name}</span></span><span class={secsTo(x.paid_until, now) > 0 ? 'good' : 'bad'}>{secsTo(x.paid_until, now) > 0 ? __t('{0} left', [longTime(secsTo(x.paid_until, now))]) : 'closed: rent not paid'}</span></div>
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
  .facts, .cost { display: flex; flex-wrap: wrap; gap: 0.25rem 1rem; align-items: center; }
  .pay { align-items: center; gap: 0.45rem; flex-wrap: wrap; }
  .note { margin: 0.3rem 0 0; }
  .next { --gap: 0.35rem; padding-top: 0.55rem; border-top: 1px dashed var(--line); }
  .line { display: flex; gap: 0.6rem; padding: 0.35rem 0; border-bottom: 1px solid var(--line); }
  .line:last-child { border-bottom: none; }
  .grow { flex: 1; min-width: 0; }
  @container (max-width: 30rem) { .shops { grid-template-columns: 1fr 1fr; } .shop { gap: 0.4rem; padding: 0.45rem; } }
</style>
