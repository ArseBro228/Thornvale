<script lang="ts">
  // The King's Night, on top of the Boss page: when it comes and what it is, during the hour how far this hero and everybody are, afterwards how it
  // went. The night itself is the server's (migration 0327); `now` is its clock.
  import Info from './Info.svelte';
  import { weeklyEvent } from '../lib/calendar';
  import { toast } from '../lib/game.svelte';
  import { longTime } from '../lib/homes.svelte';
  import { __t, dateLocale, fmtDur, plural } from '../lib/i18n/index.svelte';
  import { loadKing, type KingNight, type KingPast } from '../lib/king.svelte';
  import { num } from '../lib/num';

  let { night, past, now }: { night: KingNight | null; past: KingPast | null; now: number } = $props();
  const starts = $derived(night ? Date.parse(night.starts_at) : 0), ends = $derived(night ? Date.parse(night.ends_at) : 0);
  const phase = $derived(!night ? 'none' : now < starts ? 'before' : now < ends ? 'on' : 'over');
  // At its beginning and at its end the page asks at once, not with the next heartbeat.
  let was = '';
  $effect(() => { if (was && was !== phase) void loadKing(); was = phase; });

  const clock = (at: number) => new Date(at).toLocaleTimeString(dateLocale(), { hour: 'numeric', minute: '2-digit' });
  const day = (at: number) => { const s = new Date(at).toLocaleDateString(dateLocale(), { weekday: 'long' }); return s.charAt(0).toLocaleUpperCase() + s.slice(1); };
  const when = $derived(__t('{0}, {1} to {2}', [day(starts), clock(starts), clock(ends)]));
  const holds = (x: { gold: number; xp: number }, ...more: (string | false | null)[]) => [__t('{0} gold', [num(x.gold)]), __t('{0} XP', [num(x.xp)]), ...more].filter(Boolean).join(' · ');
  const chest = $derived(night ? holds(night, night.piece > 0 && __t('a rare piece: {0}%', [Math.round(night.piece * 100)]), night.cipher && __t('a Guild Cipher')) : '');
  const earned = $derived(!!night && night.hits >= night.need);

  /** A calendar file made on the device; it comes again every week. */
  function remember() {
    const text = weeklyEvent({ uid: 'kings-night@thornvale', starts: new Date(starts), ends: new Date(ends), title: __t("Thornvale: the King's Night"),
      about: __t('The Briar King does not stay down for one hour. Strike him ten times and carry a chest home.'), url: location.origin + import.meta.env.BASE_URL, warn: 15 });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([text], { type: 'text/calendar' }));
    a.download = 'kings-night.ics';
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 60_000);
    toast("Open the file, and your calendar reminds you of every King's Night.");
  }
</script>

{#if night}
  <section class="panel kn" class:on={phase === 'on'}>
    <div class="hd">
      <h4>King's Night<Info>For one hour a week the Briar King gets up again after every fall. His health is measured by the heroes who strike him, so a few can fell him, too. {night.need} strikes earn you a chest. It holds gold and XP even if he never falls, and every fall adds to it: more gold and XP, and a better chance of a rare piece. From {plural(night.cipher_from, 'fall', 'falls')} on a Guild Cipher is in it. After the hour it opens by itself, wherever you are, and your journal says what was in it.</Info></h4>
      <div class="mid">
        {#if phase === 'before'}<strong>{when}</strong> <span class="muted nb">{__t('begins in {0}', [longTime((starts - now) / 1000)])}</span>
        {:else if phase === 'on'}<span class="nb">{__t('Your strikes: {0} of {1}', [night.hits, night.need])}</span><div class="bar thin"><div class:full={earned} style:width="{Math.min(100, (100 * night.hits) / night.need)}%"></div></div>
        {:else}This night is over. The chests are on their way.{/if}
      </div>
      {#if phase === 'on'}<strong class="left">{__t('{0} left', [fmtDur(Math.ceil((ends - now) / 60_000) * 60)])}</strong>
      {:else if phase === 'before'}<button class="small" onclick={remember}>Add to calendar</button>{/if}
    </div>
    {#if phase === 'on'}
      <p class="small">{#if night.falls}<span class="muted">The King has fallen {plural(night.falls, 'time', 'times')} tonight.</span>{' '}{/if}<span class={earned ? 'good' : 'muted'}>{earned ? 'Your chest is earned. It holds now:' : 'The chest holds now:'}</span> {chest}</p>
    {:else if past?.hits}
      <p class="small"><span>{#if past.falls}Last time he fell {plural(past.falls, 'time', 'times')}.{:else}Last time he did not fall.{/if}</span>
        {#if past.chest}<span>Your chest: {holds(past.chest, past.chest.item, past.chest.cipher > 0 && __t('a Guild Cipher'))}.</span>{:else if past.hits >= night.need}<span>Your chest is on its way.</span>{/if}</p>
    {:else}
      <p class="small muted"><span>He gets up again after every fall. Strike him {plural(night.need, 'time', 'times')} and carry a chest home.</span> {#if past?.falls}<span>Last time he fell {plural(past.falls, 'time', 'times')}.</span>{/if}</p>
    {/if}
  </section>
{/if}

<style>
  .kn { display: grid; gap: var(--s-1); grid-template-columns: minmax(0, 1fr); padding: var(--s-2) var(--s-4) var(--s-3); }
  .kn.on { border-color: color-mix(in srgb, var(--accent) 55%, var(--line)); }
  p, h4 { margin: 0; }
  h4 { font-size: var(--fs-5); }
  .hd { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: var(--s-1) var(--s-4); min-height: var(--h-2); }
  .left { color: var(--accent); }
  .nb { white-space: nowrap; }
  .mid { order: 1; flex: 1 1 100%; }
  .on .mid { display: flex; align-items: center; gap: var(--s-3); }
  .mid .bar { flex: 1; }
  .mid .bar div { background: var(--accent); }
  .mid .bar .full { background: var(--good); }
  /* On a PC all of it is one line, so that the button to strike him stays on the screen. */
  @container (min-width: 700px) { .mid { order: 0; flex: 1; } }
</style>
