<script lang="ts">
  import ArtIcon from './ArtIcon.svelte';
  import OneLine from './OneLine.svelte';
  import ScreenHead from './ScreenHead.svelte';
  import Why from './Why.svelte';
  import { confirm } from '../lib/ask.svelte';
  // v0.8.1: your hired companions. Call to your side / send back anywhere; train only at a tavern.
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { ascend, dismiss, loadTavern, nextRarity, ROLE_NAMES, setActive, share, tavern, trainCompanion, type Companion } from '../lib/tavern.svelte';
  import { CLASSES, rarityName, type ClassId } from '../lib/types';
  import { __t, fmtDur } from '../lib/i18n/index.svelte';
  import { goTo, nearestSpot, secondsTo } from '../lib/nextstep.svelte';
  import { knows } from '../lib/secrets.svelte';
  import CompanionTree from './CompanionTree.svelte';

  let { atTavern = false }: { atTavern?: boolean } = $props();
  onMount(() => {
    if (!tavern.state) void loadTavern();
  });
  const c = $derived(game.me!.character);
  const st = $derived(tavern.state);
  const activeCount = $derived(st?.mine.filter((m) => m.active).length ?? 0);
  const inFight = $derived(Boolean(game.me?.battle));
  /** The nearest tavern, for a hero nobody follows yet. */
  const inn = $derived.by(() => {
    const s = st && !st.mine.length ? nearestSpot((x) => x.kind === 'tavern') : undefined;
    const to = s && { zone: s.city, spot: s.id };
    return to && { to, secs: secondsTo(to) };
  });

  let openTree = $state<number | null>(null);
  // v0.35.7: a stray of a class that is on no list.
  const clsName = (c: string) => (knows(c) ? CLASSES[c as ClassId]?.name ?? c : __t('Stray'));
  const matName = (id: string) => tavern.data?.mats[id] ?? id;
  function ascCost(m: Companion) {
    const nx = nextRarity(m.rarity);
    if (!nx) return null;
    const mats = Object.entries(nx.asc_mats ?? {}).map(([id, q]) => ({ id, q, have: st?.mats[id] ?? 0 }));
    return { nx, gold: nx.asc_gold ?? 0, mats, ok: c.gold >= (nx.asc_gold ?? 0) && mats.every((x) => x.have >= x.q) };
  }
  async function doAscend(m: Companion) {
    const a = ascCost(m);
    if (a && await confirm(`Ascend ${m.name} to ${rarityName(a.nx.id)}? Costs ${a.gold.toLocaleString()} gold and ${a.mats.map((x) => `${x.q} × ${matName(x.id)}`).join(', ')}.`)) void ascend(m);
  }

  async function doDismiss(m: Companion) {
    if (await confirm(`Part ways with ${m.name}? Hiring them again costs the full price.`, { yes: 'Part ways', danger: true })) void dismiss(m);
  }
</script>

{#if st}
  {#if !atTavern}<ScreenHead art="scene-companions" flat>{#snippet sub()}{__t('{0} of {1} at your side', [activeCount, st.active_max])}{/snippet}</ScreenHead>{/if}
  {#if st.mine.length === 0}
    {#if atTavern}<p class="muted small">No one follows you yet.</p>
    {:else}<OneLine whole title="No companions." sub="Hire one in the tavern of any city.">{#snippet act()}{#if inn}<button onclick={() => { goTo(inn.to); game.wantTab = 'adventure'; }}>Go to the tavern{#if inn.secs}{' '}· {fmtDur(Math.max(60, Math.round(inn.secs / 60) * 60))}{/if}</button>{/if}{/snippet}</OneLine>{/if}
  {:else}
    <div class="roster">
      {#each st.mine as m (m.id)}
        <div class="comp" class:on={m.active}>
          <div class="spread">
            <strong class="who"><ArtIcon art={`companion-${m.merc_id}`} size={44} round><span aria-hidden="true">{m.icon}</span></ArtIcon> {m.name}</strong>
            <span class="small"><span class={m.rarity}>{rarityName(m.rarity)}</span> <span class="muted">{clsName(m.cls)} · {ROLE_NAMES[m.role]}</span></span>
          </div>
          <div class="xp small">
            <span>Lv {m.level}<span class="muted">/{m.cap}</span></span>
            {#if m.level < m.cap && m.level < c.level}
              <span class="bar" title="{m.xp.toLocaleString()} / {m.xp_next.toLocaleString()} XP"><i style="width: {Math.min(100, (m.xp / Math.max(1, m.xp_next)) * 100)}%"></i></span>
            {:else}
              <span class="muted">{m.level >= m.cap ? (nextRarity(m.rarity) ? 'top of its rarity: ascend to grow' : 'at its peak') : 'level with you'}</span>
            {/if}
          </div>
          <p class="small">
            {share(m.hp_share, m.factor)}% HP · {share(m.atk_share, m.factor)}% attack · {share(m.def_share, m.factor)}% armor{m.heal_pct > 0 ? ` · heals ${share(m.heal_pct, m.factor)}%` : ''}{m.taunt ? ' · guardian' : ''}
            <span class="muted">· {m.wins} wins</span>
          </p>
          {#if m.factor < 1}<p class="small bad">Behind you by {c.level - m.level} level{c.level - m.level === 1 ? '' : 's'}: at {Math.round(m.factor * 100)}% strength.</p>{/if}
          <div class="row">
            {#if m.active}
              <button disabled={game.busy || inFight} onclick={() => setActive(m, false)}>Send back</button>
            {:else}
              <Why text={activeCount >= st.active_max ? __t('All {0} places are taken: send one back first.', [st.active_max]) : null}>
                {#snippet children(by)}<button disabled={game.busy || inFight || activeCount >= st.active_max} aria-describedby={by} onclick={() => setActive(m, true)}>Call to your side</button>{/snippet}
              </Why>
            {/if}
            <button onclick={() => (openTree = openTree === m.id ? null : m.id)} aria-expanded={openTree === m.id}>
              Tree{m.points > 0 ? ` (${m.points} points)` : ''}
            </button>
            {#if atTavern && m.level < m.train_to}
              <button disabled={game.busy || c.gold < m.train_cost} onclick={() => trainCompanion(m)}>Train to Lv {m.train_to} ({m.train_cost.toLocaleString()}g)</button>
            {/if}
            {#if atTavern && m.level >= m.cap && ascCost(m)}
              {@const a = ascCost(m)!}
              <button class="asc" disabled={game.busy || inFight || !a.ok} onclick={() => doAscend(m)}
                title={`${a.gold.toLocaleString()} gold, ${a.mats.map((x) => `${x.q} × ${matName(x.id)} (you have ${x.have})`).join(', ')}`}>
                Ascend to <span class={a.nx.id}>{rarityName(a.nx.id)}</span>
              </button>
            {/if}
            <button class="link small" disabled={game.busy || inFight} onclick={() => doDismiss(m)}>Part ways</button>
          </div>
          {#if atTavern && m.level >= m.cap && ascCost(m)}
            {@const a = ascCost(m)!}
            <p class="small muted">Ascension: {a.gold.toLocaleString()} gold, {#each a.mats as x, i}{i ? ', ' : ''}<span class:bad={x.have < x.q}>{x.q} × {matName(x.id)} ({x.have})</span>{/each}. Oath materials drop only in dungeons.</p>
          {/if}
          {#if openTree === m.id}<CompanionTree comp={m} {atTavern} />{/if}
        </div>
      {/each}
    </div>
  {/if}
{/if}

<style>
  .who { display: flex; align-items: center; gap: 0.4rem; }
  .roster { display: grid; gap: 0.5rem; }
  .comp { border: 1px solid var(--line); border-radius: 10px; padding: 0.55rem 0.7rem; display: grid; gap: 0.3rem; }
  .comp.on { border-color: rgba(122, 176, 98, 0.6); background: rgba(122, 176, 98, 0.06); }
  .comp p { margin: 0; }
  .row { display: flex; gap: 0.4rem; flex-wrap: wrap; align-items: center; }
  .xp { display: flex; gap: 0.5rem; align-items: center; }
  .xp > span:first-child { white-space: nowrap; flex: none; }   /* v0.22.27: "Lv 20/20" stays on one line on phones */
  .bar { flex: 1; max-width: 220px; height: 6px; border-radius: 3px; background: var(--line); overflow: hidden; }
  .bar i { display: block; height: 100%; background: var(--accent); }
  .common { color: var(--common); } .uncommon { color: var(--uncommon); } .rare { color: var(--rare); }
  .epic { color: var(--epic); } .legendary { color: var(--legendary); } .mythical { color: var(--mythical); }
</style>
