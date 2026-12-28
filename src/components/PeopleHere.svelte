<script lang="ts">
  // v0.22.15: the People tab of a place: everyone who stands there, what they have for you, and Talk.
  // In a town, Talk walks you over to their building while the conversation starts.
  import { game } from '../lib/game.svelte';
  import { city, dialogue, standsAt, walkTo } from '../lib/city.svelte';
  import { heard, loadHeard, openTopics, type Townsperson } from '../lib/townsfolk.svelte';
  import { STORY } from '../lib/storyline';
  import { __t, plural, trData } from '../lib/i18n/index.svelte';

  let { people, compact = false }: { people: Townsperson[]; compact?: boolean } = $props();

  const c = $derived(game.me!.character);
  $effect.pre(() => {
    void c.id;
    loadHeard();
  });
  const mySpot = $derived(standsAt());

  function marks(p: Townsperson) {
    const qs = (city.state?.quests ?? []).filter((q) => (p.gives ?? []).includes(q.npc));
    const ready = qs.filter((q) => q.status === 'ready').length;
    const offer = qs.filter((q) => !q.status && q.min_level <= c.level).length;
    const story = qs.some((q) => q.id in STORY && (q.status === 'ready' || (!q.status && q.min_level <= c.level)));
    const fresh = openTopics(p, c.level).filter((t) => !heard(p, t)).length;
    return { ready, offer, story, fresh };
  }
  const placeOf = (p: Townsperson) =>
    p.spot ? trData(city.spots.find((s) => s.id === p.spot)?.name ?? '') : trData(game.zones.find((z) => z.id === p.zone)?.name ?? '');
  const reach = (p: Townsperson) =>
    p.spot ? city.spots.some((s) => s.id === p.spot && s.city === c.location) : c.location === p.zone && c.action !== 'travel';

  function talk(p: Townsperson) {
    const s = p.spot ? city.spots.find((x) => x.id === p.spot) : undefined;
    if (s && s.city === c.location && mySpot !== s.id && !c.action && !game.busy) void walkTo(s);
    dialogue.with = p.id;
  }
  const farId = $props.id();
  /** v0.43.0: nobody can be spoken to from here: said once over the list, not in a tooltip of every button. */
  const far = $derived(people.length > 0 && !people.some(reach));
  /** The city of a building, or the place out in the land. */
  const townOf = (p: Townsperson) => { const s = p.spot ? city.spots.find((x) => x.id === p.spot) : undefined; return s ? trData(game.zones.find((z) => z.id === s.city)?.name ?? '') : placeOf(p); };
  const hue = (id: string) => [...id].reduce((a, ch) => (a * 31 + ch.charCodeAt(0)) % 360, 7);
</script>

<div class="people" class:compact>
  {#if !people.length}
    <p class="muted small">Nobody here to talk to.</p>
  {:else if far}
    <p class="muted small" id={farId}>{__t('Go to {0} first.', [townOf(people[0])])}</p>
  {/if}
  {#each people as p (p.id)}
    {@const m = marks(p)}
    {@const ok = reach(p)}
    <div class="person" class:has={m.ready || m.offer}>
      <div class="face" style="--h:{hue(p.id)}" aria-hidden="true">{p.icon}
        {#if m.ready}<span class="badge ready" title="A quest to hand in">?</span>{:else if m.offer}<span class="badge new" title="Has work for you">!</span>{/if}
      </div>
      <div class="info">
        <div><strong>{p.name}</strong> <span class="muted small">· {p.role}</span></div>
        {#if !compact}<div class="muted small"><em>{p.look}</em></div>{/if}
        <div class="small chips">
          {#if p.spot && mySpot !== p.spot}<span class="muted">📍 {placeOf(p)}</span>{/if}
          {#if m.ready}<span class="good">✔ {m.ready} to hand in</span>{/if}
          {#if m.offer}<span class="gold">❗ {plural(m.offer, 'quest', 'quests')}{#if m.story}{' '}🌱{/if}</span>{/if}
          {#if m.fresh}<span>💬 {m.fresh} new to ask</span>{/if}
        </div>
      </div>
      <button class:primary={m.ready || m.offer} disabled={!ok} onclick={() => talk(p)} title={ok ? '' : `Go to ${placeOf(p)} first`} aria-describedby={far ? farId : undefined}>Talk</button>
    </div>
  {/each}
</div>

<style>
  .people { display: grid; gap: 0.15rem; }
  .person { display: grid; grid-template-columns: auto minmax(0, 1fr) auto; gap: 0.65rem; align-items: center; padding: 0.5rem 0.2rem; border-top: 1px solid var(--line); }
  .person:first-child { border-top: none; }
  .person.has .face { border-color: var(--accent); }
  .face { position: relative; width: 44px; height: 44px; border-radius: 50%; display: grid; place-items: center; font-size: 1.35rem;
    background: radial-gradient(circle at 35% 30%, hsl(var(--h) 35% 32%), hsl(var(--h) 30% 13%)); border: 2px solid var(--line); }
  .compact .face { width: 36px; height: 36px; font-size: 1.1rem; }
  .badge { position: absolute; top: -4px; right: -4px; width: 18px; height: 18px; border-radius: 50%; font-size: max(0.72rem, var(--fs-min)); font-weight: 800; display: grid; place-items: center; }
  .badge.new { background: var(--accent); color: #1a1408; }
  .badge.ready { background: var(--good); color: #10200a; }
  .info { min-width: 0; overflow-wrap: anywhere; }
  .chips { display: flex; flex-wrap: wrap; gap: 0.15rem 0.6rem; margin-top: 0.1rem; }
</style>
