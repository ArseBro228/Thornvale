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

  const clock = (at: number) => new Date(at).toLocaleTimeString(dateLocale(), { hour: '2-digit', minute: '2-digit' });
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
      <h4>King's Night<Info>For one hour a week the Briar King gets up again after every fall, with health for those who are there, so a few can fell him, too. {night.need} strikes earn you a chest. It holds gold and XP even if he never falls, and every fall adds to it: more gold and XP, and a better chance of a rare piece. From {plural(night.cipher_from, 'fall', 'falls')} on a Guild Cipher is in it. After the hour it opens by itself, wherever you are, and what was in it stands in your journal.</Info></h4>
      {#if phase === 'on'}<strong class="left">{__t('{0} left', [fmtDur(Math.ceil((ends - now) / 60_000) * 60)])}</strong>
      {:else if phase === 'before'}<button class="small" onclick={remember}>Add to calendar</button>{/if}
    </div>
    {#if phase === 'on'}
      <p>{#if night.falls}The King has fallen {plural(night.falls, 'time', 'times')} tonight, and he gets up again.{:else}He will not stay down tonight. Strike him from wherever you are.{/if}</p>
      <div class="mine"><span>{__t('Your strikes: {0} of {1}', [night.hits, night.need])}</span><div class="bar thin"><div class:full={earned} style:width="{Math.min(100, (100 * night.hits) / night.need)}%"></div></div></div>
      <p class="small"><span class={earned ? 'good' : 'muted'}>{earned ? 'Your chest is earned. It holds now:' : 'The chest holds now:'}</span> {chest}</p>
    {:else if phase === 'before'}
      <p><strong>{when}</strong> <span class="muted">{__t('in {0}', [longTime((starts - now) / 1000)])}</span></p>
      <p class="small muted">For one hour the King gets up again after every fall. {night.need} strikes earn you a chest, and every fall fills it.</p>
    {:else}
      <p>The King's Night is over. The chests are on their way.</p>
    {/if}
    {#if past && phase !== 'on'}
      <p class="small last">{#if past.falls}Last time he fell {plural(past.falls, 'time', 'times')}.{:else}Last time he did not fall.{/if}
        {#if past.chest}Your chest: {holds(past.chest, past.chest.item, past.chest.cipher > 0 && __t('a Guild Cipher'))}.{:else if past.hits >= night.need}Your chest is on its way.{/if}</p>
    {/if}
  </section>
{/if}

<style>
  .kn { display: grid; gap: 0.35rem; grid-template-columns: minmax(0, 1fr); padding: 0.6rem 1rem 0.7rem; }
  .kn.on { border-color: color-mix(in srgb, var(--accent) 55%, var(--line)); }
  p, h4 { margin: 0; }
  h4 { font-size: 1.15rem; }
  .hd { display: flex; align-items: center; justify-content: space-between; gap: 0.5rem; min-height: 2rem; }
  .left { color: var(--accent); }
  .mine { display: grid; grid-template-columns: auto minmax(4rem, 1fr); align-items: center; gap: 0.75rem; }
  .mine .bar div { background: var(--accent); }
  .mine .bar .full { background: var(--good); }
  .last { padding-top: 0.35rem; border-top: 1px solid var(--line); }
</style>
