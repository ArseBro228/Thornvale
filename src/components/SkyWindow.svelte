<script lang="ts">
  import { CAMP_INFO, CAMP_KINDS, type CampKind } from '../lib/types';
  import ArtSlot from './ArtSlot.svelte';
  // v0.27.1: the sky: the world clock, night and day, the season, the weather over your head, and how far the
  // hearth-light reaches. Opened from the sky chip in the top bar.
  import { onMount } from 'svelte';
  import { game, heroHp, serverNow } from '../lib/game.svelte';
  import { __t, fmtDur, trData } from '../lib/i18n/index.svelte';
  import { CAMP_LOG_MIN, CAMP_MAX_H, CAMP_WOOD, campFeed, campLeave, campMake, campOpen, campPack, campUnpack, camps, campSit, campStrike, loadCampsHere, logsHeld, OPEN_TO, type MyCamp, climeData, fxLines, gloomBite, gloomWords, loadAlmanac, nightSpan, seasonOf, SEASONS, sky, WEATHER, weatherOf, worldClock } from '../lib/clime.svelte';

  let view = $state<'now' | 'year' | 'weather' | 'dark'>('now');
  let now = $state(serverNow());
  onMount(() => {
    void loadAlmanac();
    void loadCampsHere();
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
  // The gloom table: what the dark takes at night, by the gloom of the land (v0.27.2: nothing by day).
  const tune = $derived(al?.tune ?? null);
  const rows = $derived.by(() => {
    if (!tune) return [];
    const exp = Number(tune.gloom_exp), nt = Number(tune.gloom_night_tick);
    return [1, 2, 3, 5, 7, 10].map((g) => ({
      g,
      night: Math.round(nt * Math.pow(g, exp) * 1000) / 10,
    }));
  });
  function close() { climeData.open = false; }
  // v0.32.2: the hero's camp.
  const camp = $derived(c?.my_camp ?? null);
  const logs = $derived(logsHeld());
  /** Logs that would stack the fire to the most hours. */
  const others = $derived(camps.here.filter((k) => !k.mine && k.lit));
  // v0.32.6: the Camp kit.
  const kit = $derived(c?.camp_kit ?? []);
  const kitKinds = $derived(CAMP_KINDS.filter((k) => kit.some((x) => x.kind === k)));
  const gearHere = $derived(Object.entries(c?.camp_gear ?? {}).filter(([k]) => k in CAMP_INFO) as [CampKind, number][]);
  const toFull = $derived(camp ? Math.max(0, Math.floor((CAMP_MAX_H * 3600 - (camp.lit ? left(camp.lit_until) : 0)) / (CAMP_LOG_MIN * 60))) : 0);
</script>

<div class="backdrop" role="presentation" onclick={close}>
  <div class="panel stack modal" role="dialog" aria-label="The sky" tabindex="-1" onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && close()}>
    <ArtSlot slot={c?.night ? 'scene-sky-night' : 'scene-sky-day'} />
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
        <span class="big" aria-hidden="true">{c.safe ? '🔥' : (c.tick ?? 0) > 0 ? '🌑' : '🕯'}</span>
        <div class="grow">
          <strong>{c.safe ? 'By the hearth' : (c.tick ?? 0) > 0 ? 'In the gloom' : c.underground ? 'Underground' : 'Beyond the walls'}</strong>
          <div class="small">{gloomWords(c)}</div>
          {#if (c.tick ?? 0) > 0}
            <div class="small"><span class="eff bad">−{bite.toLocaleString()} HP every 5 s ({pctOf(c.tick)}% of your HP)</span>
              <span class="eff" class:bad={(c.regen ?? 1) < 1}>{(c.regen ?? 1) <= 0 ? 'no natural healing' : `natural healing at ${Math.round((c.regen ?? 1) * 100)}%`}</span></div>
            {#if c.pitched && c.sit_camp}<div class="small muted">{c.sit_camp.owner}'s camp fire holds the dark to a quarter and keeps you healing.</div>
            {:else if c.pitched}<div class="small muted">Your camp's fire holds the dark to a quarter and keeps you healing.</div>
            {:else if c.camp && c.fire_heals === false}<div class="small muted">Your fire halves the damage while you gather, but it does not heal. Open the Pouch to use medicine or a healing skill.</div>
            {:else if c.camp}<div class="small muted">Your fire (a camp fire on Auto-Battle, a torch on the road) halves the damage and keeps some healing going.</div>
            {:else}<div class="small muted">Open the Pouch to use medicine, potions or a healing or shield skill outside a fight.</div>{/if}
            <div class="small muted">A hero who drops to 0 HP out here is carried to the nearest hearth and loses a little gold (none if it happens while you are away). Villages keep a hearth-stone: rest there.</div>
          {/if}
        </div>
      </div>
      {#if c.wild || camp}
        <div class="card">
          <span class="big" aria-hidden="true">⛺</span>
          <div class="grow">
            {#if camp}
              <strong>{camp.here ? 'Your camp' : `Your camp at ${trData(camp.zone_name)}`}</strong>
              <div class="small">{camp.lit ? `The fire burns for ${fmtDur(left(camp.lit_until))} more.` : 'The fire is out. Feed it to light it again.'}</div>
              {#if camp.here && camp.lit}<div class="small muted">While you stay here the night takes a quarter instead of half, you heal at 75% of the usual speed at least (gathering and crafting too), and the dark finds you three times less often.</div>
              {:else if !camp.here}<div class="small muted">A camp only helps while you are there.</div>{/if}
              {#if camp.guests}<div class="small">{camp.guests === 1 ? '1 guest sits at your fire.' : `${camp.guests} guests sit at your fire.`} <span>You learn a little Cooking for every hour they spend there.</span></div>{/if}
              <div class="row small camprow">
                {#if camp.here}
                  <button disabled={game.busy || logs < 1 || toFull < 1} onclick={() => campFeed(Math.min(5, logs))}>Add 5 logs (+1 h)</button>
                  <button disabled={game.busy || logs < 1 || toFull < 1} onclick={() => campFeed(Math.min(toFull, logs))}>Stack to {CAMP_MAX_H} h</button>
                {:else if c.wild}
                  <button disabled={game.busy || logs < CAMP_WOOD} onclick={() => campMake()}>Make camp here instead</button>
                {/if}
                <button disabled={game.busy} onclick={() => campStrike()}>Strike camp</button>
                <select class="small" aria-label="Who may sit at your fire" value={camp.open_to}
                  onchange={(e) => campOpen((e.currentTarget as HTMLSelectElement).value as MyCamp['open_to'])}>
                  {#each Object.entries(OPEN_TO) as [k, f] (k)}<option value={k}>{f()}</option>{/each}
                </select>
                <span class="muted">{logs.toLocaleString()} logs in your bag</span>
              </div>
            {:else}
              <strong>No camp</strong>
              <div class="small muted">Make camp here with {CAMP_WOOD} logs of firewood ({CAMP_WOOD * CAMP_LOG_MIN / 60} hours of fire, {CAMP_LOG_MIN} minutes a log, up to {CAMP_MAX_H} hours). While you stay by it, the night takes a quarter instead of half and you heal at 75% of the usual speed at least. Any log will do; Grocers sell Birch Logs.</div>
              <div class="row small camprow">
                <button class="primary" disabled={game.busy || logs < CAMP_WOOD} onclick={() => campMake()}>Make camp</button>
                <span class="muted">{logs.toLocaleString()} logs in your bag</span>
              </div>
            {/if}
          </div>
        </div>
      {/if}
      {#if c.wild || camp || kit.length}
        <div class="card">
          <span class="big" aria-hidden="true">🎒</span>
          <div class="grow">
            <strong>Camp kit</strong>
            {#if gearHere.length}
              <div class="small">Gear at this fire: {gearHere.map(([k, t]) => `${CAMP_INFO[k].icon} ${CAMP_INFO[k].name}${k === 'hearth' ? '' : ` ${__t('tier {0}', [t])}`}`).join(' · ')}</div>
            {/if}
            {#if kit.length}
              <div class="small muted">One piece of each kind goes in the kit. Packed gear leaves your bag and works at your own camp, for every guest at your fire too.</div>
              {#each kitKinds as k (k)}
                {@const packed = kit.find((x) => x.kind === k && x.packed)}
                {@const spare = kit.filter((x) => x.kind === k && !x.packed).slice(0, 3)}
                <div class="row small camprow">
                  <span class="grow">{CAMP_INFO[k].icon} {#if packed}<strong>{trData(packed.name)}</strong>: {CAMP_INFO[k].does(packed.tier)}{:else}<span class="muted">{CAMP_INFO[k].name}: not packed</span>{/if}</span>
                  {#if packed}<button class="small" disabled={game.busy} onclick={() => campUnpack(packed.id)}>Take out</button>{/if}
                  {#each spare as x (x.id)}<button class="small" disabled={game.busy} onclick={() => campPack(x.id)}>{packed ? __t('Swap for {0}', [trData(x.name)]) : __t('Pack {0}', [trData(x.name)])}</button>{/each}
                </div>
              {/each}
            {:else}
              <div class="small muted">No camp gear yet. A bedroll heals faster, a tent keeps the weather off, a spit, cauldron or clay oven cooks like a Kitchen, ward stakes keep the dark away, and a Hearth-Stone stops the gloom at your fire. The Toolmaker sells tier 1 of each; the General Workshop makes tiers 1 to 10 (bedrolls by Tailoring, tents by Leatherworking, spits, cauldrons and ovens by Smithing, ward stakes by Woodworking). Hearth-Stones are found only in the last chest of a dungeon.</div>
            {/if}
          </div>
        </div>
      {/if}
      {#if others.length}
        <div class="card">
          <span class="big" aria-hidden="true">🔥</span>
          <div class="grow">
            <strong>Other fires here</strong>
            {#each others as k (k.id)}
              <div class="row small camprow">
                <span class="grow">{k.owner}'s camp · {fmtDur(left(k.lit_until))} of fire{k.guests ? ` · ${k.guests} sitting` : ''}</span>
                {#if k.sitting}<span class="good">You sit here</span><button class="small" disabled={game.busy} onclick={() => campLeave()}>Get up</button>
                {:else if k.may_sit}<button class="small" disabled={game.busy} onclick={() => campSit(k.id)}>Sit at the fire</button>
                {:else}<span class="muted">{k.open_to === 'me' ? 'kept to the owner' : 'for their party, guild and friends'}</span>{/if}
              </div>
            {/each}
            <div class="small muted">Sitting at a burning camp gives you its night rules while you stay in this place. Walking off gets you up.</div>
          </div>
        </div>
      {/if}
    {:else if view === 'dark'}
      <p class="small">Every city keeps a Great Hearth, lit from the old hearth-fire. Its light makes a barrier the dark cannot cross, and the barrier ends at the city walls. Villages and guild settlements keep a hearth-stone with one ember: the place itself is safe. Everywhere else is the gloom.</p>
      <p class="small">By day the sun holds the gloom down: it takes nothing and you heal as usual. At night, outside a hearth place, your wounds do not close and the dark takes a share of your HP every 5 seconds. It is weakest in the land around a city (gloom 1) and grows with every land farther out. Weather and season change it too. Heroes below level 3 are spared.</p>
      {#if rows.length}
        <table class="small">
          <thead><tr><th>Gloom of the land</th><th>At night, every 5 s</th></tr></thead>
          <tbody>
            {#each rows as r (r.g)}
              <tr class:me={r.g === (c.land_gloom ?? 0)}><td>{r.g}</td><td>−{r.night}% HP</td></tr>
            {/each}
          </tbody>
        </table>
        <p class="small muted">On Auto-Battle and on the road you keep a fire at night: the dark takes half as much, and you heal at {Math.round(Number(tune?.gloom_camp_regen ?? 0.35) * 100)}% of the usual speed. If even that cannot keep up, Auto-Battle stops. While gathering in the wild the fire halves the damage but does not heal. A town's own works and a guild's works are hearth places. From the Pouch you can use medicine, potions and healing or shield skills outside a fight; a shield wards off the gloom for a while.</p>
      {/if}
      <p class="small">Night: from dusk to dawn every ordinary monster outside a hearth place turns aggressive: they ambush about {Number(tune?.night_ambush ?? 2.5)}× as often, come to the noise of a fight more often, and find a hero who stands idle in the wild. A fight won at night out there pays +{Math.round(Number(tune?.night_xp ?? 0.15) * 100)}% XP, and {Math.round(Number(tune?.night_xp_gloom ?? 0.02) * 100)}% more for every step of gloom. Dungeons are underground: no night, no gloom and no weather there.</p>
      <p class="small muted">The map shows the gloom of each land and which hearth is nearest.</p>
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
  .camprow { flex-wrap: wrap; align-items: center; gap: 0.35rem; margin-top: 0.3rem; }
</style>
