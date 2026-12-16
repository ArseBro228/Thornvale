<script lang="ts">
  // v0.27.1: the sky: the world clock, night and day, the season, the weather over your head, and how far the
  // hearth-light reaches. Opened from the sky chip in the top bar.
  import { onMount } from 'svelte';
  import { game, heroHp, serverNow } from '../lib/game.svelte';
  import { fmtDur, trData } from '../lib/i18n/index.svelte';
  import { climeData, fxLines, gloomBite, gloomWords, loadAlmanac, nightSpan, seasonOf, SEASONS, sky, WEATHER, weatherOf, worldClock } from '../lib/clime.svelte';

  let view = $state<'now' | 'year' | 'weather' | 'dark'>('now');
  let now = $state(serverNow());
  onMount(() => {
    void loadAlmanac();
    const t = setInterval(() => (now = serverNow()), 1000);
    return () => clearInterval(t);
  });
  const c = $derived(sky());
  const al = $derived(climeData.almanac);
  const left = (iso: string | null | undefined) => (iso ? Math.max(0, Math.ceil((new Date(iso).getTime() - now) / 1000)) : 0);
  const season = $derived(seasonOf(c?.season));
  const weather = $derived(weatherOf(c?.weather));
  const maxHp = $derived(heroHp().max);
  const bite = $derived(gloomBite(maxHp));
  const seasonFx = $derived(al?.seasons.find((s) => s.id === c?.season)?.fx ?? null);
  const weatherFx = $derived(al?.weather.find((w) => w.id === c?.weather)?.fx ?? null);
  const landName = $derived(trData(game.regions.find((r) => r.id === c?.region)?.name ?? ''));
  const pctOf = (v: number | undefined) => Math.round((v ?? 0) * 1000) / 10;
  // The gloom table: what one to nine lands beyond a barrier cost, by day and at night.
  const tune = $derived(al?.tune ?? null);
  const rows = $derived.by(() => {
    if (!tune) return [];
    const exp = Number(tune.gloom_exp), dt = Number(tune.gloom_day_tick), nt = Number(tune.gloom_night_tick), dr = Number(tune.gloom_day_regen);
    return [1, 2, 3, 5, 7, 9].map((g) => ({
      g,
      day: Math.round(dt * Math.pow(g, exp) * 1000) / 10,
      night: Math.round(nt * Math.pow(g, exp) * 1000) / 10,
      heal: Math.round(100 / (1 + dr * g)),
    }));
  });
  function close() { climeData.open = false; }
</script>

<div class="backdrop" role="presentation" onclick={close}>
  <div class="panel stack modal" role="dialog" aria-label="The sky" tabindex="-1" onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && close()}>
    <div class="spread"><h2>{c?.night ? '🌙' : '☀'} The sky</h2><button class="x" onclick={close} aria-label="Close">✕</button></div>
    <div class="tabs small">
      <button class:on={view === 'now'} onclick={() => (view = 'now')}>Now</button>
      <button class:on={view === 'dark'} onclick={() => (view = 'dark')}>Hearths and the dark</button>
      <button class:on={view === 'year'} onclick={() => (view = 'year')}>The year</button>
      <button class:on={view === 'weather'} onclick={() => (view = 'weather')}>Weather</button>
    </div>
    {#if !c}
      <p class="muted small">The sky is quiet.</p>
    {:else if view === 'now'}
      <div class="card" class:night={c.night}>
        <span class="big" aria-hidden="true">{c.night ? '🌙' : '☀'}</span>
        <div class="grow">
          <div class="spread"><strong>{c.night ? 'Night' : 'Day'}</strong><span class="small muted">World time {worldClock(now)}</span></div>
          <div class="small">{#if c.night}Dawn in {fmtDur(left(c.until))}.{:else}Dusk in {fmtDur(left(c.until))}.{/if}{" "}Tonight: dusk {c.dusk}, dawn {c.dawn}.</div>
          <div class="small muted">{#if c.night}Until dawn every monster outside a hearth place hunts on its own: ambushes on arrival, on the road, while gathering and on Auto-Battle, and a hero standing idle is found. Fights won out there pay more XP.{:else}By day only the aggressive monsters ambush. At dusk that changes.{/if}</div>
        </div>
      </div>
      <div class="card">
        <span class="big" aria-hidden="true">{season.icon}</span>
        <div class="grow">
          <div class="spread"><strong>{season.name()}</strong><span class="small muted">day {c.season_day} of 7 · {fmtDur(left(c.season_ends))} left</span></div>
          <div class="small">{#each fxLines(seasonFx) as l, i (i)}<span class="eff" class:bad={!l.good}>{l.text}</span>{/each}</div>
          <div class="small muted">{season.blurb()}</div>
        </div>
      </div>
      <div class="card">
        <span class="big" aria-hidden="true">{weather.icon}</span>
        <div class="grow">
          <div class="spread"><strong>{weather.name()}</strong><span class="small muted">{landName}{#if c.weather_until}{" "}· may turn in {fmtDur(left(c.weather_until))}{/if}</span></div>
          <div class="small">{#each fxLines(weatherFx) as l, i (i)}<span class="eff" class:bad={!l.good}>{l.text}</span>{/each}</div>
          <div class="small muted">{c.underground ? 'No weather reaches underground.' : weather.blurb()}</div>
        </div>
      </div>
      <div class="card" class:danger={bite > 0}>
        <span class="big" aria-hidden="true">{c.safe ? '🔥' : (c.gloom ?? 0) > 0 ? '🌑' : '🕯'}</span>
        <div class="grow">
          <strong>{c.safe ? 'By the hearth' : (c.gloom ?? 0) > 0 ? 'In the gloom' : 'In the hearth-light'}</strong>
          <div class="small">{gloomWords(c)}</div>
          {#if (c.gloom ?? 0) > 0}
            <div class="small"><span class="eff bad">−{bite.toLocaleString()} HP every 5 s ({pctOf(c.tick)}% of your HP)</span>
              <span class="eff" class:bad={(c.regen ?? 1) < 1}>{(c.regen ?? 1) <= 0 ? 'no natural healing' : `natural healing at ${Math.round((c.regen ?? 1) * 100)}%`}</span></div>
            {#if c.camp}<div class="small muted">Your fire (a camp fire on Auto-Battle and while gathering, a torch on the road) halves the damage and keeps some healing going.</div>{/if}
            <div class="small muted">A hero who drops to 0 HP out here is carried to the nearest hearth and loses a little gold (none if it happens while you are away). Villages keep a hearth-stone: rest there.</div>
          {/if}
        </div>
      </div>
    {:else if view === 'dark'}
      <p class="small">Every city keeps a Great Hearth, lit from the old hearth-fire. Its light makes a barrier the dark cannot cross: it covers the city's own land, and a capital's reaches one land further. Hearthmoor's covers its whole isle. Villages and guild settlements keep a hearth-stone with one ember: the place itself is safe.</p>
      <p class="small">Beyond the barriers lies the gloom. Out there your wounds close slowly by day and not at all at night, and the dark takes a share of your HP every 5 seconds. The farther from a barrier, the more it takes. Weather and season change it too.</p>
      {#if rows.length}
        <table class="small">
          <thead><tr><th>Lands beyond a barrier</th><th>By day, every 5 s</th><th>At night, every 5 s</th><th>Healing by day</th></tr></thead>
          <tbody>
            {#each rows as r (r.g)}
              <tr class:me={r.g === (c.land_gloom ?? 0)}><td>{r.g}</td><td>−{r.day}% HP</td><td>−{r.night}% HP</td><td>{r.heal}%</td></tr>
            {/each}
          </tbody>
        </table>
        <p class="small muted">At night there is no natural healing beyond a barrier. On Auto-Battle, while gathering and on the road you keep a fire: the dark takes half as much, and you heal at {Math.round(Number(tune?.gloom_camp_regen ?? 0.35) * 100)}% of the usual speed at least. If even that cannot keep up, Auto-Battle stops.</p>
      {/if}
      <p class="small">Night: from dusk to dawn every ordinary monster outside a hearth place turns aggressive: they ambush about {Number(tune?.night_ambush ?? 2.5)}× as often, come to the noise of a fight more often, and find a hero who stands idle in the wild. A fight won at night out there pays +{Math.round(Number(tune?.night_xp ?? 0.15) * 100)}% XP, and {Math.round(Number(tune?.night_xp_gloom ?? 0.02) * 100)}% more for every land beyond the barrier. Dungeons are underground: no night and no weather there.</p>
      <p class="small muted">The map shows how far each land lies beyond a barrier, and which hearth is nearest.</p>
    {:else if view === 'year'}
      <p class="small tuck">A year is 28 days: four seasons of a week each, turning at midnight on Monday, world time. The night is longest in the middle of Winter and shortest in the middle of Summer, and changes a little every day.</p>
      {#each SEASONS as s (s.id)}
        {@const days = al?.days.filter((d) => d.season === s.id) ?? []}
        {@const fx = al?.seasons.find((x) => x.id === s.id)?.fx}
        <div class="card" class:here={s.id === c.season}>
          <span class="big" aria-hidden="true">{s.icon}</span>
          <div class="grow">
            <div class="spread"><strong>{s.name()}</strong>{#if s.id === c.season}<span class="small muted">now · day {c.season_day} of 7</span>{/if}</div>
            <div class="small">{#each fxLines(fx) as l, i (i)}<span class="eff" class:bad={!l.good}>{l.text}</span>{/each}</div>
            {#if days.length}<div class="small">Night: {nightSpan(days[0].hours)} on the first day, {nightSpan(days[3].hours)} mid-season, {nightSpan(days[6].hours)} on the last.</div>{/if}
            <div class="small muted">{s.blurb()}</div>
          </div>
        </div>
      {/each}
    {:else}
      <p class="small tuck">The weather is the same for everyone in a land and its neighbours. It may turn about every 3 hours; a spell of one weather seldom lasts longer than half a day. What can come depends on the land and the season: no snow in the desert, blizzards on the ice, and nothing at all underground.</p>
      {#each Object.entries(WEATHER) as [id, w] (id)}
        {@const fx = al?.weather.find((x) => x.id === id)?.fx}
        <div class="card" class:here={id === c.weather}>
          <span class="big" aria-hidden="true">{w.icon}</span>
          <div class="grow">
            <div class="spread"><strong>{w.name()}</strong>{#if id === c.weather}<span class="small muted">over you now</span>{/if}</div>
            <div class="small">{#each fxLines(fx) as l, i (i)}<span class="eff" class:bad={!l.good}>{l.text}</span>{/each}</div>
            <div class="small muted">{w.blurb()}</div>
          </div>
        </div>
      {/each}
    {/if}
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 25; padding: 1rem; }
  .modal { max-width: 620px; width: 100%; max-height: 88vh; overflow: auto; }
  .x { background: transparent; border: none; font-size: 1.1rem; }
  h2 { margin: 0; }
  .tabs { display: flex; gap: 0.25rem; flex-wrap: wrap; }
  .tabs button { white-space: nowrap; }
  .tabs button.on { border-color: var(--gold, #c9a14a); }
  .card { display: flex; gap: 0.6rem; align-items: flex-start; padding: 0.5rem 0.55rem; border-radius: 10px; background: rgba(255, 255, 255, 0.03); border: 1px solid transparent; }
  .card.night { background: rgba(90, 110, 190, 0.12); }
  .card.danger { border-color: color-mix(in srgb, var(--bad) 55%, var(--line)); }
  .card.here { border-color: rgba(201, 162, 39, 0.55); }
  .big { font-size: 1.5rem; line-height: 1.2; flex: none; width: 2rem; text-align: center; }
  .grow { flex: 1; min-width: 0; display: grid; gap: 0.15rem; overflow-wrap: anywhere; }
  .eff { display: inline-block; margin-right: 0.5rem; color: #8fc27a; }
  .eff.bad { color: #e0906a; }
  table { width: 100%; border-collapse: collapse; }
  th, td { text-align: left; padding: 0.2rem 0.4rem; border-bottom: 1px solid rgba(255, 255, 255, 0.06); }
  th { color: var(--muted); font-weight: 500; }
  tr.me td { color: var(--accent); }
</style>
