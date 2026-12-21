<script lang="ts">
  import Info from './Info.svelte';
  import ArtSlot from './ArtSlot.svelte';
  // v0.15.7: the board of the fallen, nailed up beside the Bounty Board. Heroes beaten by a monster
  // that one of their quests asked for. Beat that monster within a day and the Watch pays a purse.
  import { onMount } from 'svelte';
  import { fallen, loadFallen } from '../lib/city.svelte';
  import { game, serverNow } from '../lib/game.svelte';

  onMount(() => void loadFallen());
  const ago = (iso: string) => {
    const m = Math.max(0, Math.round((serverNow() - new Date(iso).getTime()) / 60000));
    if (m < 1) return 'just now';
    if (m < 60) return `${m} min ago`;
    if (m < 60 * 24) return `${Math.floor(m / 60)} h ago`;
    return `${Math.floor(m / 1440)} d ago`;
  };
  const the = (n: string) => (/^The |^Old | the |^[A-Z][a-z]+$/.test(n) && !/^[A-Z][a-z]+$/.test(n) ? n : `the ${n}`);
  const open = $derived(fallen.list.filter((f) => f.open && !f.mine));
  let all = $state(false);
  const shown = $derived(all ? fallen.list : fallen.list.slice(0, 8));
</script>

<div class="panel fallen">
<div class="spread">
    <ArtSlot slot="scene-fallen" mode="thumb" />
    <h3 class="grow">☠ Board of the fallen<Info>Heroes beaten by a monster their quest asked for. A Bounty Board contract is lost with the fight and has to be taken again; quests from people keep their progress. <strong>Avenge them:</strong> beat the same monster within a day of the posting and the Watch pays you the purse.</Info></h3>
    <button class="link small" disabled={game.busy} onclick={() => void loadFallen()}>Refresh</button>
  </div>
  {#if fallen.missing}
    <p class="muted small">The board goes up with the next server update.</p>
  {:else if !fallen.loaded}
    <p class="muted small">Reading the board…</p>
  {:else if fallen.list.length === 0}
    <p class="muted small">Nobody has fallen on a quest in the last three days. The board is bare.</p>
  {:else}
    {#if open.length}<p class="small good">{open.length} {open.length === 1 ? 'hero waits' : 'heroes wait'} to be avenged.</p>{/if}
    <ul>
      {#each shown as f (f.id)}
        <li class:done={!!f.avenged_by} class:old={!f.open && !f.avenged_by} class:mine={f.mine}>
          <div class="who">
            <strong>{f.hero}</strong> <span class="muted small">lv {f.level}{f.mine ? ' · you' : ''}</span>
            <span class="muted small when">{ago(f.at)}</span>
          </div>
          <div class="small">
            fell to <strong>{the(f.monster)}</strong> <span class="muted">(lv {f.monster_level})</span>{#if f.place}{' '}in {f.place}{f.land && f.land !== f.place ? `, ${f.land}` : ''}{/if}
          </div>
          <div class="small muted">{f.board ? 'Bounty lost' : 'On the quest'}: {f.quest}</div>
          {#if f.avenged_by}
            <div class="small good">Avenged by {f.avenged_by}{f.avenged_at ? `, ${ago(f.avenged_at)}` : ''}</div>
          {:else if f.open && !f.mine}
            <div class="small purse">Purse for the avenger: {f.purse.toLocaleString()} gold</div>
          {:else if f.open}
            <div class="small muted">Another hero can avenge you for {f.purse.toLocaleString()} gold.</div>
          {:else}
            <div class="small muted">Never avenged.</div>
          {/if}
        </li>
      {/each}
    </ul>
    {#if fallen.list.length > 8}
      <button class="link small" onclick={() => (all = !all)}>{all ? 'Show fewer' : `Show all ${fallen.list.length}`}</button>
    {/if}
  {/if}
</div>

<style>
  .fallen { border-color: color-mix(in srgb, var(--bad) 35%, var(--line)); }
  ul { list-style: none; margin: 0.4rem 0 0; padding: 0; display: grid; gap: 0.4rem; grid-template-columns: repeat(auto-fill, minmax(250px, 1fr)); }
  li { border: 1px solid var(--line); border-left: 3px solid var(--bad); border-radius: 6px; padding: 0.4rem 0.55rem; background: var(--panel-2); display: grid; gap: 0.1rem; }
  li.done { border-left-color: var(--good); opacity: 0.8; }
  li.old { opacity: 0.6; }
  li.mine { box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--accent) 40%, transparent); }
  .who { display: flex; gap: 0.4rem; align-items: baseline; }
  .when { margin-left: auto; }
  .purse { color: var(--accent); }
  .good { color: var(--good); }
</style>
