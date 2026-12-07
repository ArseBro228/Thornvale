<script lang="ts">
  import { chooseSubclass, game, learnPerk, resetPerks } from '../lib/game.svelte';
  import { CLASSES, TIER_RULES, describeEffect, type Perk } from '../lib/types';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const options = $derived(game.subclasses.filter((s) => s.class === c.class));
  const mine = $derived(game.subclasses.find((s) => s.id === c.subclass));
  const tree = $derived(game.perks.filter((p) => p.subclass_id === c.subclass));
  const spent = $derived(Object.values(me.perks).reduce((a, b) => a + b, 0));
  const tiers = [1, 2, 3, 4];
  // Every subclass tree, for browsing before you pick.
  let preview = $state<string | null>(null);

  function rank(p: Perk) {
    return me.perks[p.id] ?? 0;
  }
  function tierLocked(t: number) {
    const r = TIER_RULES[t];
    return c.level < r.level || spent < r.points;
  }
  function canLearn(p: Perk) {
    return !tierLocked(p.tier) && me.perk_points > 0 && rank(p) < p.max_rank;
  }
</script>

<div class="stack">
  {#if c.level < 5}
    <div class="panel stack">
      <h2>Paths and perks</h2>
      <p>
        At <strong>level 5</strong> you choose one of three paths for your {CLASSES[c.class].name}. Each path has its own
        perk tree, and you get <strong>1 perk point every 2 levels</strong> from then on.
      </p>
      <p class="muted small">You are level {c.level}. Here is what's waiting for you:</p>
    </div>
  {:else if !mine}
    <div class="panel stack">
      <h2>Choose your path</h2>
      <p class="small">
        This choice shapes your hero. You can change it later, but resetting costs {c.level * 25} gold
        (25 per level).
      </p>
    </div>
  {:else}
    <div class="panel stack">
      <div class="spread">
        <h2>{mine.name}</h2>
        <span class="muted small">{CLASSES[c.class].name} path</span>
      </div>
      <p class="muted small">{mine.description}</p>
      <div class="spread">
        <span class:good={me.perk_points > 0}>{me.perk_points} perk point{me.perk_points === 1 ? '' : 's'} to spend · {spent} spent</span>
        <button class="small" disabled={game.busy} onclick={resetPerks}>Reset ({c.level * 25}g)</button>
      </div>
    </div>
  {/if}

  {#if !mine}
    {#each options as s (s.id)}
      <div class="panel stack">
        <div class="spread">
          <h2>{s.name}</h2>
          <button class="link small" onclick={() => (preview = preview === s.id ? null : s.id)}>
            {preview === s.id ? 'Hide perks' : 'See perks'}
          </button>
        </div>
        <p class="muted small">{s.description}</p>
        {#if preview === s.id}
          <ul class="preview">
            {#each game.perks.filter((p) => p.subclass_id === s.id) as p (p.id)}
              <li><span class="tier">T{p.tier}</span> <strong>{p.name}</strong>: {describeEffect(p.effect, p.per_rank)}{p.max_rank > 1 ? ` per rank (max ${p.max_rank})` : ''}</li>
            {/each}
          </ul>
        {/if}
        {#if c.level >= 5}
          <button class="primary" disabled={game.busy} onclick={() => chooseSubclass(s.id)}>Follow the {s.name} path</button>
        {/if}
      </div>
    {/each}
  {:else}
    {#each tiers as t (t)}
      {@const locked = tierLocked(t)}
      <div class="panel" class:locked>
        <div class="spread">
          <h3>Tier {t}{t === 4 ? ' · Capstone' : ''}</h3>
          <span class="muted small">
            {locked ? `Needs level ${TIER_RULES[t].level}${TIER_RULES[t].points ? ` and ${TIER_RULES[t].points} points spent` : ''}` : 'Unlocked'}
          </span>
        </div>
        <div class="perks">
          {#each tree.filter((p) => p.tier === t) as p (p.id)}
            {@const r = rank(p)}
            <div class="perk" class:owned={r > 0} class:maxed={r === p.max_rank}>
              <div class="spread">
                <strong>{p.name}</strong>
                <span class="small">{r}/{p.max_rank}</span>
              </div>
              <p class="small">{describeEffect(p.effect, p.per_rank)}{p.max_rank > 1 ? ' per rank' : ''}</p>
              {#if r > 0 && p.max_rank > 1}<p class="small good">Now: {describeEffect(p.effect, p.per_rank * r)}</p>{/if}
              {#if p.flavor}<p class="small muted"><em>{p.flavor}</em></p>{/if}
              <button disabled={!canLearn(p) || game.busy} onclick={() => learnPerk(p.id)}>
                {r === p.max_rank ? 'Maxed' : r > 0 ? 'Rank up' : 'Learn'}
              </button>
            </div>
          {/each}
        </div>
      </div>
    {/each}
  {/if}
</div>

<style>
  .locked { opacity: 0.6; }
  .perks { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 0.6rem; margin-top: 0.5rem; }
  .perk { background: var(--panel-2); border: 1px solid var(--line); border-radius: 10px; padding: 0.7rem; display: flex; flex-direction: column; }
  .perk p { margin: 0.25rem 0; }
  .perk button { margin-top: auto; }
  .perk.owned { border-color: #6d5a2c; }
  .perk.maxed { border-color: var(--accent); }
  .preview { padding-left: 1.1rem; margin: 0; font-size: 0.9rem; }
  .preview li { margin: 0.2rem 0; }
  .tier { color: var(--accent); font-size: 0.8rem; }
</style>
