<script lang="ts">
  // v0.8.4: the consumables pouch, a window of its own (top bar 🧪, the bag, or key P).
  // Shows everything you carry by group, how full each stack is, and the belt's two quick slots.
  import { onMount } from 'svelte';
  import { equippedSkills, fieldCast, fieldSkill, fieldUse, fieldWait, game, heroHp, liveMana, toast, type FieldResult } from '../lib/game.svelte';
  import { wardLeft } from '../lib/clime.svelte';
  import { __t, fmtDur } from '../lib/i18n/index.svelte';
  import type { Skill } from '../lib/types';
  import { city, equipBelt, loadCity, type Consumable } from '../lib/city.svelte';
  import { CONSUMABLE_CATS, type ConsumableCategory } from '../lib/types';
  import { catOf, conIcon, effectText, isMana, isOther } from '../lib/consumables';
  import { prefs } from '../lib/prefs.svelte';
  import ItemIcon from './ItemIcon.svelte';

  let { onclose }: { onclose: () => void } = $props();

  let now = $state(Date.now());
  onMount(() => {
    void loadCity();
    const t = setInterval(() => (now = Date.now()), 1000);
    return () => clearInterval(t);
  });

  // v0.27.7: medicine, potions and support skills work outside a fight too.
  const inFight = $derived(game.me?.battle?.status === 'active' || game.me?.character.action === 'fight' || game.me?.character.action === 'pvp');
  const hp = $derived(heroHp(now));
  const mana = $derived(liveMana(now));
  const itemWait = $derived(fieldWait('item', now));
  const ward = $derived(wardLeft(now));
  const skills = $derived(equippedSkills().filter(fieldSkill));
  const pc = (v: number | undefined) => Math.round(Number(v ?? 0) * 100);
  function skillText(s: Skill): string {
    const p: string[] = [];
    if (Number(s.heal_pct) > 0) p.push(__t('heals {0}% HP', [pc(s.heal_pct)]));
    if (Number(s.mana_pct) > 0) p.push(__t('restores {0}% mana', [pc(s.mana_pct)]));
    if (Number(s.shield_pct) > 0) p.push(__t('wards off the gloom for {0}', [fmtDur(Math.round(Number(s.shield_pct) * 300))]));
    return p.join(' · ');
  }
  function told(r: FieldResult | null) {
    if (!r) return;
    const p: string[] = [];
    if (r.healed > 0) p.push(__t('+{0} HP', [r.healed.toLocaleString()]));
    if (r.mana_gain > 0) p.push(__t('+{0} mana', [r.mana_gain.toLocaleString()]));
    if ((r.ward_secs ?? 0) > 0) p.push(__t('warded for {0}', [fmtDur(r.ward_secs ?? 0)]));
    toast(`${r.name}: ${p.join(', ')}`);
  }
  async function useItem(k: Consumable) { const r = await fieldUse(k.id); if (r) await loadCity(); told(r); }
  async function cast(s: Skill) { told(await fieldCast(s.id)); }

  const cs = $derived(city.state);
  const inCity = $derived(game.zones.some((z) => z.city && z.id === game.me?.character.location));
  let cat = $state<ConsumableCategory | 'all'>((localStorage.getItem('tv-pouch-cat') as ConsumableCategory | 'all') || 'all');
  $effect(() => localStorage.setItem('tv-pouch-cat', cat));

  const carried = $derived<Consumable[]>(cs ? cs.shop.filter((k) => (cs.pouch[k.id] ?? 0) > 0) : []);
  const countIn = (c: ConsumableCategory) => carried.filter((k) => catOf(k) === c).length;
  const shown = $derived(cat === 'all' ? carried : carried.filter((k) => catOf(k) === cat));
  const qtyOf = (k: Consumable) => cs?.pouch[k.id] ?? 0;
  const total = $derived(carried.reduce((n, k) => n + qtyOf(k), 0));
  const beltHeal = $derived(cs?.shop.find((k) => k.id === cs?.belt) ?? null);
  const beltMana = $derived(cs?.shop.find((k) => k.id === cs?.belt_mana) ?? null);
  const onBelt = (k: Consumable) => (isMana(k) ? cs?.belt_mana === k.id : cs?.belt === k.id);
  const fill = (k: Consumable) => Math.min(1, qtyOf(k) / Math.max(1, cs?.pouch_max ?? 1));
  const over = (k: Consumable) => qtyOf(k) > (cs?.pouch_max ?? Infinity);

  async function setBelt(id: string | null, slot: 'heal' | 'mana') {
    await equipBelt(id, slot);
  }
</script>

<div class="backdrop" role="presentation" onclick={onclose}>
  <div class="panel modal stack" role="dialog" aria-label="Consumables" tabindex="-1" onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && onclose()}>
    <div class="spread">
      <h2>🧪 Consumables</h2>
      <button class="x" onclick={onclose} aria-label="Close">✕</button>
    </div>

    {#if !cs}
      <p class="muted small">Loading…</p>
    {:else}
      <section class="belt">
        <div class="slot">
          <span class="muted small">Belt · medicine (B)</span>
          {#if beltHeal}
            <div class="row"><ItemIcon kind={conIcon(beltHeal)[0]} tint={conIcon(beltHeal)[1]} size={30} /><strong>{beltHeal.name}</strong> <span class="muted">× {qtyOf(beltHeal)}</span></div>
          {:else}
            <div class="muted small">Empty</div>
          {/if}
        </div>
        <div class="slot">
          <span class="muted small">Belt · mana (M)</span>
          {#if beltMana}
            <div class="row"><ItemIcon kind={conIcon(beltMana)[0]} tint={conIcon(beltMana)[1]} size={30} /><strong>{beltMana.name}</strong> <span class="muted">× {qtyOf(beltMana)}</span></div>
          {:else}
            <div class="muted small">Empty</div>
          {/if}
        </div>
      </section>
      <p class="small">
        {#if cs.belt_item}Belt: <strong>{cs.belt_item}</strong>{:else}No belt worn{/if} · {cs.belt_per_fight} per fight from each pool · carries {cs.pouch_max.toLocaleString()} of each
      </p>

      {#if game.me}
        <p class="small vitals"><span>❤ {hp.hp.toLocaleString()} / {hp.max.toLocaleString()} HP</span> <span>💧 {mana.toLocaleString()} / {(game.me.max_mana ?? 0).toLocaleString()} mana</span>{#if ward > 0} <span class="good">🛡 warded for {fmtDur(ward)}</span>{/if}</p>
      {/if}
      {#if skills.length && !inFight}
        <section class="stack fskills">
          <strong>Skills outside a fight</strong>
          <ul class="list">
            {#each skills as s (s.id)}
              {@const wait = fieldWait(s.id, now)}
              <li>
                <div class="grow">
                  <div class="spread nowrap"><strong>{s.name}</strong><span class="qty muted">{s.mana} mana</span></div>
                  <div class="small">{skillText(s)}</div>
                </div>
                <div class="act">
                  <button class="small use" disabled={game.busy || wait > 0 || mana < s.mana} onclick={() => cast(s)}>{wait > 0 ? __t('Use ({0} s)', [wait]) : __t('Use')}</button>
                </div>
              </li>
            {/each}
          </ul>
          <p class="muted small">Equipped support skills that heal, restore mana or raise a shield. Outside a fight a shield becomes a ward against the gloom, and each turn of cooldown lasts 15 seconds.</p>
        </section>
      {/if}

      <div class="chips" role="tablist" aria-label="Consumable groups">
        <button role="tab" class:on={cat === 'all'} aria-selected={cat === 'all'} onclick={() => (cat = 'all')}>All <span class="n">{carried.length}</span></button>
        {#each CONSUMABLE_CATS as g (g.id)}
          <button role="tab" class:on={cat === g.id} aria-selected={cat === g.id} onclick={() => (cat = g.id)}>{g.name} <span class="n">{countIn(g.id)}</span></button>
        {/each}
      </div>

      {#if carried.length === 0}
        <p class="muted small tuck">Your pouch is empty. The Apothecary in Hearthmoor (or in a guild city) sells medicine and potions, and alchemists brew more at the Herb Garden.</p>
      {:else if shown.length === 0}
        <p class="muted small">Nothing of this kind in your pouch.</p>
      {:else}
        <ul class="list">
          {#each shown as k (k.id)}
            <li class:belted={onBelt(k)}>
              <ItemIcon kind={conIcon(k)[0]} tint={conIcon(k)[1]} size={34} />
              <div class="grow">
                <div class="spread nowrap">
                  <strong>{k.name}</strong>
                  <span class:bad={over(k)} class="qty">× {qtyOf(k).toLocaleString()}</span>
                </div>
                <div class="small">{effectText(k)}</div>
                <div class="gauge" title="{qtyOf(k)} / {cs.pouch_max}"><span style="width:{fill(k) * 100}%" class:bad={over(k)}></span></div>
                {#if prefs.flavor && k.flavor}<div class="muted small"><em>{k.flavor}</em></div>{/if}
              </div>
              <div class="act">
                {#if !isOther(k) && !inFight}
                  <button class="small use" disabled={game.busy || itemWait > 0} onclick={() => useItem(k)}>{itemWait > 0 ? __t('Use ({0} s)', [itemWait]) : __t('Use')}</button>
                {/if}
                {#if isOther(k)}
                  <span class="muted small">Items panel</span>
                {:else if onBelt(k)}
                  <span class="good small">On belt</span>
                  <button class="small" disabled={game.busy} onclick={() => setBelt(null, isMana(k) ? 'mana' : 'heal')}>Take off</button>
                {:else}
                  <button class="small" disabled={game.busy} onclick={() => setBelt(k.id, isMana(k) ? 'mana' : 'heal')}>Put on belt</button>
                {/if}
              </div>
            </li>
          {/each}
        </ul>
        <p class="muted small">{total.toLocaleString()} items in all. They take no bag space.</p>
      {/if}
      <p class="muted small tuck">
        Outside a fight, Use takes medicine, healing potions and mana potions straight from here, one every 20 seconds.
        In a fight, the Items panel (key I) uses anything here; B and M use the belt's two quick slots, and auto-combat uses them too.
        Red counts are over what your belt carries: you keep them, but can't get more of that kind until you are under.
      </p>
    {/if}
    <!-- v0.21.8: dishes to eat anywhere; v0.30.5: the pot and water everywhere. v0.33.9: in the Cooking & camp window. -->
    <div class="row cookrow">
      <button class="primary" onclick={() => { game.cookTab = 'cook'; game.cookOpen = true; onclose(); }}>🍲 Cook and eat</button>
      <button onclick={() => { game.cookTab = 'camp'; game.cookOpen = true; onclose(); }}>⛺ Camp</button>
      <span class="muted small">The pot, the Larder and your camp are in the Cooking &amp; camp window (🍲 in the top bar, key K).</span>
    </div>
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 25; padding: 1rem; }
  .modal { max-width: 520px; width: 100%; max-height: 88vh; overflow: auto; }
  h2 { margin: 0; }
  .x { min-width: 38px; }
  .cookrow { flex-wrap: wrap; gap: 0.4rem; align-items: center; }
  .belt { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.5rem; }
  .slot { border: 1px solid var(--line); border-radius: 10px; padding: 0.45rem 0.6rem; display: grid; gap: 0.3rem; min-height: 4rem;
    background: color-mix(in srgb, var(--accent) 5%, transparent); }
  .slot .row { gap: 0.45rem; align-items: center; flex-wrap: nowrap; min-width: 0; }
  .slot strong { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .chips { display: flex; flex-wrap: wrap; gap: 0.35rem; }
  .chips button { min-height: 30px; padding: 0 0.6rem; font-size: 0.85rem; border-radius: 999px; }
  .chips button.on { background: var(--accent); color: var(--bg, #111); border-color: var(--accent); font-weight: 600; }
  .chips .n { opacity: 0.7; font-size: max(0.78rem, var(--fs-min)); }
  .list { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.4rem; }
  .list li { display: flex; gap: 0.6rem; align-items: flex-start; padding: 0.5rem; border: 1px solid var(--line); border-radius: 10px; }
  .list li.belted { border-color: color-mix(in srgb, var(--good, #8cc06a) 55%, var(--line)); }
  .grow { flex: 1; min-width: 0; }
  .nowrap { flex-wrap: nowrap; gap: 0.5rem; }
  .qty { white-space: nowrap; font-variant-numeric: tabular-nums; }
  .act { display: grid; gap: 0.25rem; justify-items: end; flex: none; }
  .gauge { height: 4px; border-radius: 2px; background: var(--line); margin: 0.3rem 0 0.1rem; overflow: hidden; }
  .gauge span { display: block; height: 100%; background: color-mix(in srgb, var(--accent) 75%, transparent); }
  .gauge span.bad { background: var(--bad); }
  .qty.bad { color: var(--bad); }
  .good { color: var(--good, #8cc06a); }
  .vitals { display: flex; flex-wrap: wrap; gap: 0.25rem 0.9rem; margin: 0; font-variant-numeric: tabular-nums; }
  .fskills { gap: 0.4rem; }
  .use { min-width: 4.5rem; }
  @media (max-width: 420px) { .belt { grid-template-columns: 1fr; } .list li { flex-wrap: wrap; } .act { width: 100%; grid-auto-flow: column; justify-content: end; align-items: center; } }
</style>
