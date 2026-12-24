<script lang="ts">
  import { holdFocus } from '../lib/modal';
  import Info from './Info.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { game, setAutoStyle, startAuto, equippedSkills } from '../lib/game.svelte';
  import { autoKills, DEFAULT_AUTO_STYLE, OFFLINE_HOURS, type AutoStyle, type Monster } from '../lib/types';

  let { monster, onclose }: { monster: Monster; onclose: () => void } = $props();

  const me = $derived(game.me!);
  const rec = $derived(me.records[monster.id]);
  const kills = $derived(rec?.kills ?? 0);
  const needKills = $derived(autoKills(monster, game.zones));
  const unlocked = $derived(kills >= needKills);
  const skillNames = $derived(equippedSkills().map((s) => __t(s.name)).join(', '));

  // Local copy of the style; saved on the server only when the player presses a button.
  let style = $state<AutoStyle>({ ...DEFAULT_AUTO_STYLE });
  $effect.pre(() => {
    style = { ...DEFAULT_AUTO_STYLE, ...(game.me?.records[monster.id]?.auto_style ?? {}) };
  });

  async function save(start: boolean) {
    await setAutoStyle(monster.id, style);
    if (start) await startAuto(monster.id);
    onclose();
  }
</script>

<div class="backdrop" role="presentation" onclick={onclose}>
  <div
    class="panel modal stack"
    role="dialog"
    aria-label="Auto-combat for {monster.name}"
    tabindex="-1" {@attach holdFocus}
    onclick={(e) => e.stopPropagation()}
    onkeydown={(e) => e.key === 'Escape' && onclose()}
  >
    <div class="spread">
      <h2>Auto-combat: {monster.name}<Info><p>Your hero fights this monster on repeat with the rules below, one fight per search ({game.zones.find((z) => z.id === monster.zone_id)?.hunt_seconds}s, plus rest). Each monster keeps its own settings.</p><p>Order each turn: flee, then use your belt medicine (as many per fight as your belt allows), then a mana potion if skills are on and mana is under 30%, then the best ready skill, otherwise attack. Auto-combat keeps running while you are away, for up to {OFFLINE_HOURS} hours, and rare monsters may ambush you on the way.</p></Info></h2>
      <button onclick={onclose} aria-label="Close">✕</button>
    </div>
    {#if !unlocked}
      <p class="small">
        Kill the {monster.name} {needKills} times to unlock auto-combat for it ({kills} so far; helpers and packmates of
        its kind count too). You can set up the style now.
      </p>
    {/if}

    <label class="check">
      <input type="checkbox" bind:checked={style.skill} />
      Use equipped skills when they are ready and there is mana ({skillNames || 'none equipped'})
    </label>
    <label>
      <span class="spread"><span>Bandage when HP is below</span><strong>{style.heal_below ? `${style.heal_below}%` : 'never'}</strong></span>
      <input type="range" min="0" max="90" step="5" bind:value={style.heal_below} />
    </label>
    <label>
      <span class="spread"><span>Flee when HP is below</span><strong>{style.flee_below ? `${style.flee_below}%` : 'never'}</strong></span>
      <input type="range" min="0" max="90" step="5" bind:value={style.flee_below} />
    </label>
    <label>
      <span class="spread"><span>Rest between fights until HP is at least</span><strong>{style.rest_at}%</strong></span>
      <input type="range" min="10" max="100" step="5" bind:value={style.rest_at} />
    </label>
    <label class="check">
      <input type="checkbox" bind:checked={style.keep_going} />
      Keep going after a defeat (you lose 10% of your gold each time)
    </label>

    <div class="row">
      <button class="primary" disabled={game.busy || !unlocked || !!me.character.action} onclick={() => save(true)}>
        Save and start
      </button>
      <button disabled={game.busy} onclick={() => save(false)}>Save</button>
    </div>
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.6); display: flex; align-items: center; justify-content: center; padding: 1rem; z-index: 24; }
  .modal { max-width: 440px; width: 100%; max-height: 88vh; overflow: auto; }
  label { display: block; font-size: 0.92rem; }
  label input[type='range'] { width: 100%; }
  .check { display: flex; gap: 0.5rem; align-items: center; }
  .check input { min-height: 0; width: 18px; height: 18px; }
</style>
