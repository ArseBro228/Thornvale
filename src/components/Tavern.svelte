<script lang="ts">
  import ArtIcon from './ArtIcon.svelte';
  import LoadLine from './LoadLine.svelte';
  import Info from './Info.svelte';
  import { confirm } from '../lib/ask.svelte';
  // v0.8.1: the tavern (Hearthmoor's Thorn & Tankard, or one a guild built in its city).
  import { onMount } from 'svelte';
  import { plural } from '../lib/i18n/index.svelte';
  import { game } from '../lib/game.svelte';
  import { hireRecruit, loadTavern, rerollBoard, tavern, type Recruit } from '../lib/tavern.svelte';
  import CompanionRoster from './CompanionRoster.svelte';
  import { ROLE_NAMES, share } from '../lib/tavern.svelte';
  import { CLASSES, elWord, rarityName, type ClassId } from '../lib/types';
  import { __t } from '../lib/i18n/index.svelte';
  import { knows } from '../lib/secrets.svelte';

  onMount(() => void loadTavern());

  const c = $derived(game.me!.character);
  // v0.22.27: a companion below your level fights at (its level + 5) / (your level + 5) of its strength (tavern_state's factor).
  const recruitFactor = (lvl: number) => Math.min(1, (lvl + 5) / (c.level + 5));
  const st = $derived(tavern.state);
  const full = $derived(!!st && st.mine.length >= st.roster_max);

  // v0.35.7: a stray of a class that is on no list.
  const clsName = (k: string) => (knows(k) ? CLASSES[k as ClassId]?.name ?? k : __t('Stray'));
  const nextAt = $derived(st ? new Date(st.board_next).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }) : '');
  const mats = $derived(Object.entries(st?.mats ?? {}).filter(([, q]) => q > 0));

  async function doHire(r: Recruit) {
    if (await confirm(`Hire ${r.name} (${rarityName(r.rarity)} ${clsName(r.cls)}) for ${r.cost.toLocaleString()} gold? They join at level ${r.level}.`, { yes: 'Hire' })) void hireRecruit(r);
  }
  async function doReroll() {
    if (st && await confirm(`Call new recruits for ${st.reroll_cost.toLocaleString()} gold?`)) void rerollBoard();
  }
</script>

<div class="panel stack">
  {#if !st}
    <LoadLine of="tavern_state" again={loadTavern} />
  {:else}
    <p class="small">
      You have <strong>{st.mine.length}/{st.roster_max}</strong> companions, and <strong>{st.active_max}</strong> can fight beside
      you{c.level < 25 ? ' (2 from level 25)' : ''}.<Info><em>"Looking for steel? Half the people in here are for hire, and the other half owe me money."</em> Companions fight beside you as their own units: their own health, a strike every turn after yours, and the monster sometimes goes for them instead of you. One that falls sits out the rest of the fight and is back for the next one. A companion is as strong as a share of your own stats. Each has a class, a rarity and a tree of its own: rarity sets how high it can level (Common 20 up to Mythical 70) and how big its tree is. Companions learn from the fights they win with you, or train here for gold.</Info>
    </p>
    <CompanionRoster atTavern />
    {#if mats.length}
      <p class="small">Oath materials: {#each mats as [id, q], i}{i ? ', ' : ''}{tavern.data?.mats[id] ?? id} × {q}{/each}</p>
    {/if}
    <div class="spread board-head">
      <h4>Looking for work</h4>
      <span class="small muted">New faces at {nextAt} · <button class="link small" disabled={game.busy || c.gold < st.reroll_cost} onclick={doReroll}>Call others now ({st.reroll_cost.toLocaleString()}g)</button></span>
    </div>
    <div class="mercs">
      {#each st.board as r (r.slot)}
        {@const f = recruitFactor(r.level)}
        <div class="merc {r.rarity}" class:taken={r.taken}>
          <div class="spread">
            <strong class="who"><ArtIcon art={`companion-${r.merc_id}`} size={44} round><span aria-hidden="true">{r.icon}</span></ArtIcon> {r.name}</strong>
            <span class="small"><span class="rar">{rarityName(r.rarity)}</span></span>
          </div>
          <span class="muted small">{clsName(r.cls)} · {ROLE_NAMES[r.role]}{r.dmg_type !== 'physical' ? ` · ${elWord(r.dmg_type)}` : ''} · up to level {r.cap}</span>
          <p class="small muted"><em>{r.blurb}</em></p>
          <p class="small">
            {share(r.hp_share, r.mult * f)}% of your HP · {share(r.atk_share, r.mult * f)}% of your attack · {share(r.def_share, r.mult * f)}% of your armor{r.heal_pct > 0 ? ` · heals you ${share(r.heal_pct, f)}% HP a turn` : ''}{r.taunt ? " · draws the monster's blows" : ''}
          </p>
          {#if f < 1 && !r.taken}<p class="small bad">Joins {plural(c.level - r.level, 'level', 'levels')} below you, so at {Math.round(f * 100)}% strength{r.cap < c.level ? ` until it ascends past level ${r.cap}` : ''}.</p>{/if}
          <div class="spread">
            <span class="small muted">{r.taken ? 'Hired' : `Joins at level ${r.level}`}</span>
            {#if !r.taken}<button disabled={game.busy || full || c.gold < r.cost} onclick={() => doHire(r)}>Hire {r.cost.toLocaleString()}g</button>{/if}
          </div>
        </div>
      {/each}
    </div>
    {#if full}<p class="small muted">Your roster is full. Part ways with someone to hire another.</p>{/if}
  {/if}
</div>

<style>
  .who { display: flex; align-items: center; gap: 0.4rem; }
  .mercs { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(260px, 100%), 1fr)); gap: 0.5rem; }
  .merc { border: 1px solid var(--line); border-radius: 10px; padding: 0.6rem 0.7rem; display: grid; gap: 0.3rem; }
  .merc p { margin: 0; }
  .merc.taken { opacity: 0.5; }
  .merc.common { --rc: var(--common); } .merc.uncommon { --rc: var(--uncommon); } .merc.rare { --rc: var(--rare); }
  .merc.epic { --rc: var(--epic); } .merc.legendary { --rc: var(--legendary); } .merc.mythical { --rc: var(--mythical); }
  .merc { border-color: color-mix(in srgb, var(--rc, var(--line)) 55%, var(--line)); }
  .rar { color: var(--rc); font-weight: 600; }
  .board-head { flex-wrap: wrap; gap: 0.3rem; align-items: baseline; }
  h4 { margin: 0.3rem 0 0; }
</style>
