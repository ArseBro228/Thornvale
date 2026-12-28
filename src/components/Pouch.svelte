<script lang="ts">
  // v0.8.4: the consumables pouch, a window of its own (top bar 🧪, the bag, or key P).
  // Shows everything you carry by group, how full each stack is, and the belt's two quick slots.
  import Window from './Window.svelte';
  import { tabKeys } from '../lib/tabkeys';
  import { store } from '../lib/store';
  import { num } from '../lib/num';
  import Info from './Info.svelte';
  import { onMount } from 'svelte';
  import { equippedSkills, fieldCast, fieldSkill, fieldUse, fieldWait, game, heroHp, liveMana, toast, type FieldResult, serverNow } from '../lib/game.svelte';
  import { wardLeft } from '../lib/clime.svelte';
  import { __t, fmtDur } from '../lib/i18n/index.svelte';
  import type { Skill } from '../lib/types';
  import { city, equipBelt, loadCity, type Consumable } from '../lib/city.svelte';
  import { CONSUMABLE_CATS, type ConsumableCategory } from '../lib/types';
  import { catOf, effectText, isMana, isOther } from '../lib/consumables';
  import { HURT, medicineFor } from '../lib/nextpick';
  import BrewIcon from './BrewIcon.svelte';

  let { onclose }: { onclose: () => void } = $props();

  let now = $state(serverNow());
  onMount(() => {
    void loadCity();
    const t = setInterval(() => (now = serverNow()), 1000);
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
  let cat = $state<ConsumableCategory | 'all'>((store.get('tv-pouch-cat') as ConsumableCategory | 'all') || 'all');
  $effect(() => store.set('tv-pouch-cat', cat));

  const carried = $derived<Consumable[]>(cs ? cs.shop.filter((k) => (cs.pouch[k.id] ?? 0) > 0) : []);
  const countIn = (c: ConsumableCategory) => carried.filter((k) => catOf(k) === c).length;
  const shown = $derived(cat === 'all' ? carried : carried.filter((k) => catOf(k) === cat));
  const qtyOf = (k: Consumable) => cs?.pouch[k.id] ?? 0;
  const total = $derived(carried.reduce((n, k) => n + qtyOf(k), 0));
  const beltHeal = $derived(cs?.shop.find((k) => k.id === cs?.belt) ?? null);
  const beltMana = $derived(cs?.shop.find((k) => k.id === cs?.belt_mana) ?? null);
  // "Tend wounds" opens this window, so a hurt hero finds the medicine for it on the gold button.
  const cure = $derived(inFight || hp.hp >= hp.max * HURT ? undefined : medicineFor(carried.filter((k) => !isMana(k) && !isOther(k)), 1 - hp.hp / hp.max));
  const onBelt = (k: Consumable) => (isMana(k) ? cs?.belt_mana === k.id : cs?.belt === k.id);
  const over = (k: Consumable) => qtyOf(k) > (cs?.pouch_max ?? Infinity);

  async function setBelt(id: string | null, slot: 'heal' | 'mana') {
    await equipBelt(id, slot);
  }
</script>

<Window title="Pouch" {onclose} width={560} steady>
  {#snippet info()}<Info><p>Medicine, potions and other consumables you carry. They take no bag space.</p><p>Outside a fight, Use takes medicine, healing potions and mana potions straight from here, one every 20 seconds. In a fight, the Items panel (key I) uses anything here; B and M use the two belt places, and auto-combat uses them too.</p><p>Your belt decides how many of each you can take into a fight. What is over that stays with you, but you cannot get more of that kind until you are under.</p></Info>{/snippet}

    {#if !cs}
      <p class="muted small">Loading…</p>
    {:else}
      {#if game.me}
        <div class="vitals">
          <span class="v">❤ <b>{num(hp.hp)}</b> <span class="muted">/ {num(hp.max)} HP</span></span>
          <span class="v">💧 <b>{num(mana)}</b> <span class="muted">/ {num(game.me.max_mana ?? 0)} mana</span></span>
          {#if ward > 0}<span class="v good">🛡 {__t('warded for {0}', [fmtDur(ward)])}</span>{/if}
          {#if cure}<button class="primary cure" disabled={game.busy || itemWait > 0} onclick={() => cure && useItem(cure)}>{itemWait > 0 ? __t('{0} ({1} s)', [cure.name, itemWait]) : __t('Use: {0}', [cure.name])}</button>{/if}
        </div>
      {/if}
      <div class="belt">
        {#each [{ k: beltHeal, key: 'B', what: __t('Medicine on the belt') }, { k: beltMana, key: 'M', what: __t('Mana on the belt') }] as b (b.key)}
          <div class="slot" title={b.what}>
            <kbd aria-hidden="true">{b.key}</kbd>
            {#if b.k}<BrewIcon k={b.k} size={28} /><span class="bn"><span class="sr">{b.what}:{" "}</span>{b.k.name} <span class="muted">× {num(qtyOf(b.k))}</span></span>
            {:else}<span class="muted small">{b.what}: {__t('empty')}</span>{/if}
          </div>
        {/each}
      </div>

      <div class="chips" role="tablist" aria-label="Consumable groups" use:tabKeys>
        <button class="chip small" role="tab" class:on={cat === 'all'} aria-selected={cat === 'all'} onclick={() => (cat = 'all')}>All <span class="n">{carried.length}</span></button>
        {#each CONSUMABLE_CATS.filter((x) => countIn(x.id) > 0 || cat === x.id) as g (g.id)}
          <button class="chip small" role="tab" class:on={cat === g.id} aria-selected={cat === g.id} onclick={() => (cat = g.id)}>{__t(g.name)} <span class="n">{countIn(g.id)}</span></button>
        {/each}
      </div>

      {#if carried.length === 0}
        <p class="muted small">Your pouch is empty. The Apothecary of any city sells medicine and potions, and alchemists brew more at the Herb Garden.</p>
      {:else if shown.length === 0}
        <p class="muted small">Nothing of this kind in your pouch.</p>
      {:else}
        <ul class="list">
          {#each shown as k (k.id)}
            <li class:belted={onBelt(k)}>
              <BrewIcon k={k} size={32} />
              <div class="grow">
                <div class="nm"><strong>{k.name}</strong> <span class="qty">× {num(qtyOf(k))}</span></div>
                <div class="small muted">{effectText(k)}</div>
                {#if over(k)}<div class="small bad">{__t('You carry only {0} of them into a fight.', [num(cs.pouch_max)])}</div>{/if}
              </div>
              <div class="act">
                {#if isOther(k)}
                  <span class="muted small">{__t('In a fight: Items (I)')}</span>
                {:else}
                  {#if !inFight}<button class="small use" disabled={game.busy || itemWait > 0} onclick={() => useItem(k)}>{itemWait > 0 ? __t('Use ({0} s)', [itemWait]) : __t('Use')}</button>{/if}
                  {@const on = onBelt(k)}
                  <button class="small bt" class:on aria-pressed={on} disabled={game.busy} title={on ? __t('Take it off the belt') : __t('Put it on the belt')} aria-label={on ? __t('Take {0} off the belt', [k.name]) : __t('Put {0} on the belt', [k.name])}
                    onclick={() => setBelt(on ? null : k.id, isMana(k) ? 'mana' : 'heal')}>{on ? __t('✓ Belt') : __t('Belt')}</button>
                {/if}
              </div>
            </li>
          {/each}
        </ul>
      {/if}
      <p class="small muted belted-by">{cs.belt_item ? __t('Belt: {0}', [cs.belt_item]) : __t('No belt worn')} · {__t('{0} per fight of each kind, {1} of each carried', [cs.belt_per_fight, num(cs.pouch_max)])}</p>

      {#if skills.length && !inFight}
        <section class="fskills">
          <h4 class="sub">{__t('Skills that work here too')}<Info>Equipped support skills that heal, restore mana or raise a shield. Outside a fight a shield becomes a ward against the gloom, and each turn of cooldown lasts 15 seconds.</Info></h4>
          <div class="sks">
            {#each skills as s (s.id)}
              {@const wait = fieldWait(s.id, now)}{@const low = mana < s.mana}
              <button class="small sk" disabled={game.busy || wait > 0 || low} onclick={() => cast(s)}>
                <strong>{s.name}</strong><span class="small">{wait > 0 ? __t('ready in {0} s', [wait]) : low ? __t('needs {0} mana', [s.mana]) : `${skillText(s)}${s.mana ? ` · ${__t('{0} mana', [s.mana])}` : ''}`}</span>
              </button>
            {/each}
          </div>
        </section>
      {/if}
    {/if}
    <!-- v0.21.8: dishes to eat anywhere; v0.30.5: the pot and water everywhere. v0.33.9: in the Cooking & camp window. -->
  {#snippet foot()}
      <button onclick={() => { game.cookTab = 'eat'; game.cookOpen = true; onclose(); }}>{__t('Cook and eat')}</button>
      <button onclick={() => { game.cookTab = 'camp'; game.cookOpen = true; onclose(); }}>{__t('Camp')}</button>
      {#if carried.length}<span class="muted small total">{__t('{0} things in all', [num(total)])}</span>{/if}
  {/snippet}
</Window>

<style>
  .vitals { display: flex; flex-wrap: wrap; align-items: center; gap: 0.2rem 0.9rem; font-variant-numeric: tabular-nums; font-size: var(--fs-3); }
  .cure { margin-left: auto; min-height: var(--h-3); }
  .belt { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(10rem, 100%), 1fr)); gap: 0.4rem; }
  .slot { display: flex; align-items: center; gap: 0.45rem; min-height: 36px; min-width: 0; padding: 0.15rem 0.5rem 0.15rem 0.3rem; border: 1px solid var(--line); border-radius: var(--r-2); background: color-mix(in srgb, var(--accent) 5%, transparent); }
  .bn { min-width: 0; overflow-wrap: anywhere; line-height: 1.2; font-size: var(--fs-2); }
  kbd { flex: none; min-width: 1.5rem; text-align: center; padding: 0.1rem 0.3rem; border: 1px solid var(--line); border-bottom-width: 2px; border-radius: 5px; font-size: var(--fs-1); color: var(--accent); background: var(--bg); }
  .belted-by { margin: 0.5rem 0 0; }   /* under the list: on a small phone with the Biggest text it is three lines */
  .chips { display: flex; flex-wrap: wrap; gap: 0.35rem; }
  .chips .n { color: var(--muted); font-size: max(0.78rem, var(--fs-min)); }
  .list { container-type: inline-size; list-style: none; margin: 0.3rem 0 0; padding: 0; display: grid; grid-template-columns: minmax(0, 1fr); }
  @container (max-width: 18rem) { .list li .act { width: min-content; } }   /* a small phone with the Biggest text: the buttons under each other, the name keeps its room */
  .list li { display: flex; gap: 0.6rem; align-items: center; min-height: 50px; padding: 0.3rem 0; border-bottom: 1px solid var(--line); }
  .list li:last-child { border-bottom: 0; }
  .grow { flex: 1; min-width: 0; line-height: 1.3; overflow-wrap: anywhere; }
  .nm { display: flex; flex-wrap: wrap; align-items: baseline; gap: 0 0.4rem; }
  .qty { white-space: nowrap; font-variant-numeric: tabular-nums; }
  .act { display: flex; gap: 0.3rem; justify-content: flex-end; align-items: center; flex: none; max-width: 48%; }
  .act button { white-space: nowrap; }
  .bt { min-width: 4rem; color: var(--muted); } .bt.on { color: var(--good); border-color: color-mix(in srgb, var(--good) 60%, var(--line)); }
  .act button { min-height: var(--h-2); }
  .good { color: var(--good); } .bad { color: var(--bad-text); }
  .use { min-width: 4rem; }
  .fskills { margin-top: 0.4rem; padding-top: 0.5rem; border-top: 1px solid var(--line); }
  .fskills h4 { margin: 0 0 0.35rem; }
  .sks { display: grid; grid-template-columns: repeat(auto-fill, minmax(12rem, 1fr)); gap: 0.4rem; }
  .sk { display: flex; flex-direction: column; align-items: flex-start; gap: 0.1rem; min-height: var(--h-4); padding: 0.35rem 0.6rem; text-align: left; line-height: 1.25; }
  .sk:disabled { border-style: dashed; }
  .total { margin-left: auto; }
  .sr { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }
  /* Two short words stand side by side, two long ones (Ukrainian) under each other, and the name keeps its room. */
  @media (max-width: 860px) { .act { flex-wrap: wrap; max-width: max(42%, 7.6rem); } .act button, .cure { min-height: var(--h-3); } .act button { padding: 0 0.6rem; min-width: 3.4rem; } .cure { width: 100%; margin: 0; } }
</style>
