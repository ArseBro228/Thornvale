<script lang="ts">
  import ArtSlot from './ArtSlot.svelte';
  import Info from './Info.svelte';
  // v0.21.5: story keepsakes. Each story quest of Hearthmoor Isle (and the Steward's last first-days quest) gives one.
  // They never enter the bag, so they cannot be traded, sold, mailed or dropped. Using one is for good.
  import { game, useRelic } from '../lib/game.svelte';
  import { toast } from '../lib/game.svelte';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import type { Relic } from '../lib/types';

  const list = $derived(game.me?.relics ?? []);
  const unused = $derived(list.filter((r) => !r.used_at));
  const used = $derived(list.filter((r) => r.used_at));

  const gives = (r: Relic) =>
    r.kind === 'perk'
      ? __t('+{0} {1}', [r.amount, __t.w(r.amount, 'Thornweb point', 'Thornweb points')])
      : __t('+{0} {1}', [r.amount, __t.w(r.amount, 'attribute point', 'attribute points')]);

  async function use(r: Relic) {
    const res = await useRelic(r.id);
    if (res) toast(`${trData(r.name)}: ${gives(r)}`, 'ok');
  }
</script>

{#if list.length}
  <div class="panel stack keep">
    <ArtSlot slot="scene-keepsakes" />
    <div class="spread">
      <h3>Keepsakes<Info>Gifts from the story. They stay with you: they cannot be traded, sold, mailed or dropped. Each can be used once, for good.</Info></h3>
      <span class="muted small">{used.length}/{list.length} used</span>
    </div>
    {#each unused as r (r.id)}
      <div class="relic">
        <span class="ico" aria-hidden="true">{r.icon}</span>
        <div class="grow">
          <strong>{trData(r.name)}</strong> <span class="good small">{gives(r)}</span>
          <div class="muted small"><em>{trData(r.flavor)}</em></div>
        </div>
        <button class="primary" disabled={game.busy} onclick={() => use(r)}>Use</button>
      </div>
    {/each}
    {#if used.length}
      <details>
        <summary class="muted small">Used ({used.length})</summary>
        {#each used as r (r.id)}
          <div class="relic done">
            <span class="ico" aria-hidden="true">{r.icon}</span>
            <div class="grow"><span>{trData(r.name)}</span> <span class="muted small">{gives(r)}</span></div>
          </div>
        {/each}
      </details>
    {/if}
  </div>
{/if}

<style>
  .relic { display: flex; gap: 0.6rem; align-items: center; padding: 0.4rem 0; border-top: 1px solid var(--line); }
  .relic.done { opacity: 0.65; }
  .ico { font-size: 1.5rem; width: 2rem; text-align: center; }
  .grow { flex: 1; min-width: 0; }
  summary { cursor: pointer; }
</style>
