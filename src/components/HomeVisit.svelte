<script lang="ts">
  // v0.37.3: the other houses of a city: friends and guild, the finest ones, and one of them from the inside: rooms, trophies, the Guest room, the guest book.
  import { onMount } from 'svelte';
  import GuestBook from './GuestBook.svelte';
  import HouseArt from './HouseArt.svelte';
  import Info from './Info.svelte';
  import PlaceIcon from './PlaceIcon.svelte';
  import Why from './Why.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { heldBy } from '../lib/held';
  import { __t, fmtDur, plural } from '../lib/i18n/index.svelte';
  import { guestSleep, loadStreet, lookAt, pct, rested, restText, signBook, type HomesState, type Street, type StreetHouse, type Visit } from '../lib/homes.svelte';
  import { CLASSES, type ClassId } from '../lib/types';

  let { st }: { st: HomesState } = $props();
  const me = $derived(game.me!);
  let street = $state.raw<Street | null>(null);
  let visit = $state.raw<Visit | null>(null);
  let opening = $state<number | null>(null);
  onMount(() => { void loadStreet().then((s) => (street = s)); });

  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 1000); return () => clearInterval(t); });
  const rest = $derived(rested(now));

  async function open(id: number) {
    opening = id;
    visit = await lookAt(id);
    opening = null;
    line = visit?.book.find((b) => b.mine)?.body ?? '';
    if (!visit) street = await loadStreet();   // the door was closed meanwhile
  }
  const again = async () => { if (visit) visit = await lookAt(visit.id); };
  async function back() { visit = null; street = await loadStreet(); }

  let line = $state('');
  const old = $derived(visit?.book.find((b) => b.mine) ?? null);
  async function sign() {
    if (!visit || !line.trim()) return;
    await signBook(visit.id, line);
    await again();
  }
  async function sleep() {
    if (!visit) return;
    await guestSleep(visit.id);
    await again();
  }
  const roomName = (k: string) => st.rooms.find((r) => r.kind === k)?.name ?? k;
  const sizeName = (n: number) => st.sizes[n - 1]?.name ?? '';
</script>

{#snippet row(h: StreetHouse, place: number | null)}
  <button class="house" class:mine={h.mine} disabled={opening !== null} onclick={() => void open(h.id)}>
    {#if place}<span class="place">{place}</span>{/if}
    <HouseArt size={h.size} width={52} />
    <span class="who"><strong>{h.owner}</strong><span class="small muted">{sizeName(h.size)}</span></span>
    <span class="fine" title="How fine the house is">✦ {h.renown}</span>
  </button>
{/snippet}

{#if visit}
  <div class="panel stack">
    <div class="row"><button class="small" onclick={() => void back()}>← Back to the street</button></div>
    <div class="deed">
      <HouseArt size={visit.size} width={120} near />
      <div class="dtext">
        <strong class="big">{visit.mine ? __t('Your house, as guests see it') : __t('The house of {0}', [visit.owner.name])}</strong>
        <span class="small">{sizeName(visit.size)} <span class="fine" title="How fine the house is">✦ {visit.renown}</span></span>
        {#if !visit.mine}<span class="small muted">{__t('Lv {0}', [visit.owner.level])}{visit.owner.class ? ` ${CLASSES[visit.owner.class as ClassId]?.name ?? ''}` : ''}{visit.owner.guild ? ` · ${visit.owner.guild}` : ''}</span>{/if}
      </div>
    </div>
    {#if visit.rooms.length}
      <div class="rooms">{#each visit.rooms as r (r.kind)}<span class="room small"><PlaceIcon name={r.kind} size={24} /><span>{roomName(r.kind)} <span class="muted">{__t('level {0}', [r.level])}</span></span></span>{/each}</div>
    {:else}<p class="small muted note">One room, a bed and a chest. Nothing else yet.</p>{/if}
    {#if visit.trophies.length}
      <div class="small"><strong>On the wall</strong>: {visit.trophies.map((t) => `${t.name} (${__t('Lv {0}', [t.level])})`).join(', ')}</div>
    {/if}
    {#if visit.guests && !visit.mine}
      {@const g = visit.guests}
      <div class="row bed">
        <Why text={!g.mine && g.taken >= g.beds ? __t('Every bed is taken today.') : heldBy()}>{#snippet children(by)}<button class:primary={rest.secs <= 0} disabled={game.busy || !!me.character.action || (!g.mine && g.taken >= g.beds)} aria-describedby={by} onclick={sleep}>🛏 Sleep in the Guest room</button>{/snippet}</Why>
        <span class="small">{#if rest.secs > 0}<span class="good">Rested: {restText(rest)}, {fmtDur(Math.ceil(rest.secs / 60) * 60)} left</span>
          {:else}Full health and mana, then +{pct(g.rest)} XP for {st.rested_hours} hours.{/if}<Info>There is room for {plural(g.beds, 'guest bed', 'guest beds')}, and each is made once a day. If you are still better rested from your own bed, that stays.</Info></span>
      </div>
    {/if}
  </div>
  <div class="panel stack">
    <h3>📖 Guest book<Info>Every guest has one line in it. If you write again, the new line takes the place of the old one. The owner can take lines out.</Info></h3>
    {#if !visit.mine}
      <form class="row sign" onsubmit={(e) => { e.preventDefault(); void sign(); }}>
        <input bind:value={line} maxlength="140" placeholder="Write a line for {visit.owner.name}" aria-label="Your line in the guest book" />
        <button type="submit" disabled={game.busy || !line.trim() || line.trim() === old?.body}>{old ? __t('Change') : __t('Write')}</button>
      </form>
    {/if}
    {#if visit.book.length}<GuestBook lines={visit.book} owner={visit.mine} onchange={again} />
    {:else}<p class="small muted note">Nobody has written anything yet.</p>{/if}
  </div>
{:else if !street}
  <div class="panel"><p class="muted small">You walk along the doors…</p></div>
{:else}
  {#if street.close.length}
    <div class="panel stack">
      <h3>Friends and guild</h3>
      <div class="list">{#each street.close as h (h.id)}{@render row(h, null)}{/each}</div>
    </div>
  {/if}
  <div class="panel stack">
    <h3>The finest houses<Info><p>✦ says how fine a house is. It counts 10 for each size, 5 for each level of a room, 1 for each trophy on the wall, 2 for each guest who wrote in the book (up to 50) and 1 for each guest who slept there in the last 30 days (up to 30).</p><p>Only houses with a door that is open to you are in this list.</p></Info></h3>
    {#if street.finest.length}
      <div class="list">{#each street.finest as h, i (h.id)}{@render row(h, i + 1)}{/each}</div>
    {:else}<p class="small muted note">No door is open to you here yet.</p>{/if}
    <p class="small muted note">{plural(street.all, 'house', 'houses')} in this city.</p>
  </div>
{/if}

<style>
  .note { margin: 0; }
  .list { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 19rem), 1fr)); border: 1px solid var(--line); border-radius: 8px; overflow: hidden; }
  .house { display: flex; align-items: center; gap: 0.6rem; width: 100%; padding: 0.35rem 0.6rem; text-align: left; background: none; border: 0; border-bottom: 1px solid var(--line); border-radius: 0; min-width: 0; }
  .house:last-child { border-bottom: none; }
  .house:hover:not(:disabled) { background: var(--panel-2); }
  .house.mine strong { color: var(--good); }
  .place { width: 1.5rem; text-align: center; color: var(--muted); font-variant-numeric: tabular-nums; }
  .who { flex: 1; min-width: 0; display: flex; flex-direction: column; overflow-wrap: anywhere; }
  .fine { color: var(--accent); white-space: nowrap; font-variant-numeric: tabular-nums; }
  .deed { display: flex; gap: 1rem; align-items: center; }
  .dtext { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 0.15rem; }
  .big { font-size: 1.15rem; overflow-wrap: anywhere; }
  .rooms { display: flex; flex-wrap: wrap; gap: 0.35rem 1rem; }
  .room { display: inline-flex; align-items: center; gap: 0.4rem; }
  .bed { align-items: center; gap: 0.6rem; }
  .bed > span { flex: 1; min-width: 12rem; }
  .sign input { flex: 1; min-width: 0; }
</style>
