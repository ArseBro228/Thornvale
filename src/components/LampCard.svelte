<script lang="ts">
  // v0.38.6: the lamp of a land on the Sunless Coast. It is always night there; wood in the lamp makes day for everybody in the land.
  import { onMount } from 'svelte';
  import { LAMP_LOG_SECS, LAMP_MAX_H, lampFeed, logsHeld, sky } from '../lib/clime.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { __t, fmtDur } from '../lib/i18n/index.svelte';
  import Info from './Info.svelte';

  let now = $state(serverNow());
  onMount(() => { const t = setInterval(() => (now = serverNow()), 1000); return () => clearInterval(t); });
  const lamp = $derived(sky()?.lamp ?? null);
  const left = $derived(lamp?.until ? Math.max(0, Math.ceil((Date.parse(lamp.until) - now) / 1000)) : 0);
  const lit = $derived(left > 0);
  const logs = $derived(logsHeld());
  /** Logs that still fit. */
  const room = $derived(Math.floor((LAMP_MAX_H * 3600 - left) / LAMP_LOG_SECS));
  const hour = Math.round(3600 / LAMP_LOG_SECS);
  const steps = $derived([hour, hour * 4, room].filter((n, i) => n > 0 && (i === 2 ? n !== hour && n !== hour * 4 : n < room)));
  const busy = $derived(game.busy || !!game.me?.battle || game.me?.character?.action === 'travel');
  const hours = (n: number) => fmtDur(n * LAMP_LOG_SECS);
</script>

{#if lamp}
  <div class="stack lamp" class:lit>
    <div class="spread">
      <strong><span class="ic" aria-hidden="true">🏮</span> {lit ? __t('The lamp of this land burns') : __t('The lamp of this land is out')}
        <Info label={__t('What the lamp does')}>
          <p>{__t('There is no sun on the Sunless Coast: it is night at any hour. Every land has one lamp on a tall post. While wood burns in it, it is day in the whole land, for everybody.')}</p>
          <p>{__t('By lamplight the dark takes nothing and fewer beasts come at you. In the dark, fights are worth more XP and every beast leaves about half as much again in hides, ore, wood and herbs.')}</p>
          <p>{__t('Any wood from the Resource Bag will do. One log burns for {0} minutes, and a lamp holds light for {1} hours.', [Math.round(LAMP_LOG_SECS / 60), LAMP_MAX_H])}</p>
        </Info></strong>
      {#if lit}<span class="small good">{fmtDur(left)}</span>{/if}
    </div>
    <div class="bar" role="progressbar" aria-valuemin="0" aria-valuemax={LAMP_MAX_H} aria-valuenow={Math.round(left / 3600)} aria-label={__t('Light left in the lamp')}><i style:width="{Math.min(100, (left / (LAMP_MAX_H * 3600)) * 100)}%"></i></div>
    <p class="small muted">{#if lit}{lamp.by ? __t('Fed last by {0}. It is day here: the dark takes nothing.', [lamp.by]) : __t('It is day here: the dark takes nothing.')}
      {:else}{__t('It is night here. The dark takes HP outside the villages, but the beasts leave about half as much again.')}{/if}</p>
    {#if room > 0}
      <div class="row">
        {#each steps as n, i (n)}<button class:primary={i === 0 && !lit} disabled={busy || logs < n} onclick={() => lampFeed(n)}>{lit ? '🪵' : '🔥'} {n === room ? __t('Full: +{0}', [hours(n)]) : `+${hours(n)}`} · {__t('{0} logs', [n])}</button>{/each}
      </div>
      <p class="small muted">{__t('You carry {0} logs.', [logs.toLocaleString()])}</p>
    {:else}<p class="small muted">{__t('The lamp is full of wood.')}</p>{/if}
  </div>
{/if}

<style>
  .lamp { gap: 0.45rem; padding: 0.6rem 0.7rem; border: 1px solid #3c4266; border-radius: 10px; background: linear-gradient(180deg, rgba(38, 42, 78, 0.35), rgba(16, 18, 38, 0.25)); }
  .lamp.lit { border-color: #a8803a; background: linear-gradient(180deg, rgba(214, 160, 66, 0.2), rgba(120, 78, 24, 0.12)); }
  .ic { display: inline-block; filter: grayscale(1) brightness(0.8); }
  .lit .ic { filter: none; }
  .bar { height: 0.45rem; border-radius: 4px; overflow: hidden; background: rgba(0, 0, 0, 0.4); }
  .bar i { display: block; height: 100%; background: linear-gradient(90deg, #b06a24, #f0c260); transition: width 0.4s; }
  p { margin: 0.1rem 0 0; }
</style>
