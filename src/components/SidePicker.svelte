<script lang="ts">
  import { confirm as askConfirm } from '../lib/ask.svelte';
  // v0.20.0: choose a kingdom or the neutral Free City of Ashcross. Shown once to every hero after the race
  // picker; the Hero tab opens it again (mode 'change') to change sides for gold.
  import { onMount } from 'svelte';
  import { game, ISLE_REGIONS, onIsle } from '../lib/game.svelte';
  import { sides, loadSides, openSides, chooseSide, changeSide, sideChangeCost, sideName, capitalId, type Side } from '../lib/sides.svelte';
  import { guild } from '../lib/guild.svelte';
  import { kingdom, loadKingdom } from '../lib/kingdom.svelte';
  import { loadRaces, raceName } from '../lib/races.svelte';
  import { fmtDur, plural, trData, __t } from '../lib/i18n/index.svelte';
  import { myQuests, TRAINERS, type Quest } from '../lib/city.svelte';
  import { artUrl } from '../lib/art';
  import { num } from '../lib/num';
  import { screen } from '../lib/screen.svelte';
  import { supabase } from '../lib/supabase';
  import { POST_LEVEL } from '../lib/types';
  import ArtSlot from './ArtSlot.svelte';
  import Chooser from './Chooser.svelte';
  import SaveCard from './SaveCard.svelte';

  let { mode = 'first', onclose }: { mode?: 'first' | 'change'; onclose?: () => void } = $props();

  const me = $derived(game.me?.character);
  let pick = $state<string | null>(null);
  const chosen = $derived(sides.list.find((s) => s.id === pick) ?? null);
  // v0.33.6: heroes of a fallen kingdom choose again once for free; player kingdoms take 15 heroes per land.
  const free = $derived(!!kingdom.data?.exile);
  const cost = $derived(free && mode === 'change' ? 0 : sideChangeCost(me?.level ?? 1));
  const crownOf = (s: Side) => (s.kind === 'crown' ? kingdom.data?.kingdoms.find((k) => k.id === s.id) ?? null : null);
  const full = (s: Side) => { const k = crownOf(s); return !!k && (k.citizens ?? 0) >= (k.citizens_max ?? Infinity); };
  const borderFee = $derived(game.me?.border_fee ?? Math.max(600, 100 * (me?.level ?? 1)));

  /** Where the people are: heroes of each side who were here in the last two weeks, and its guilds with somebody of them in it. Asked once, when this opens; an older server has no answer. */
  let people = $state.raw<Record<string, { heroes: number; guilds: number; open: number }> | null>(null);
  const folk = (id: string) => people && (people[id] ?? { heroes: 0, guilds: 0, open: 0 });
  const heroesSay = (n: number) => (n ? plural(n, 'hero was here in the last two weeks', 'heroes were here in the last two weeks') : __t('Nobody was here in the last two weeks'));
  const guildsSay = (f: { guilds: number; open: number }) => (f.open ? plural(f.open, 'guild takes newcomers', 'guilds take newcomers') : f.guilds ? plural(f.guilds, 'guild you can ask to join', 'guilds you can ask to join') : __t('no guild yet'));

  onMount(() => {
    void loadSides().then(() => {
      // On a PC the side of the hero's own people is open at first; on a phone the names come first.
      if (mode === 'first' && !pick && !screen.phone) pick = openSides().find((s) => s.home_race && s.home_race === me?.race)?.id ?? null;
      return loadKingdom();
    });
    void loadRaces();
    void supabase.rpc('sides_people').then(({ data, error }) => { if (!error && data) people = data as typeof people; });
  });

  const rows = $derived(openSides().map((s) => {
    const f = folk(s.id), mine = me?.side === s.id;
    return {
      id: s.id, name: trData(s.name), color: s.color, art: artUrl(`crest-${s.id}`), sign: s.crest,
      line: full(s) ? __t('Full: it takes more heroes when it holds more lands.') : s.kind === 'crown' ? __t('A kingdom of players') : trData(s.suits),
      tag: mine ? __t('your side') : s.home_race && s.home_race === me?.race ? __t('your people') : undefined,
      count: f && { n: num(f.heroes), say: heroesSay(f.heroes) },
      off: (mode === 'change' && mine) || full(s),
    };
  }));

  /** v0.40.0: what the ship does with the quests of the isle: the finished ones are paid, the others stay behind. */
  function goodbye(): string {
    const isle = myQuests().filter((q) => q.id !== 'story_banner' && !(q.npc in TRAINERS) && q.npc !== 'steward' && (q.npc !== 'board' || isleDeed(q)));
    const names = (list: Quest[]) => list.map((q) => q.title).join(', ');
    const paid = names(isle.filter((q) => q.status === 'ready' && q.npc !== 'board')), left = names(isle.filter((q) => q.status === 'active'));
    return (paid ? ' ' + __t('Your finished quests are paid as you leave: {0}.', [paid]) : '') + (left ? ' ' + __t('These stay behind unfinished: {0}.', [left]) : '');
  }
  const isleDeed = (q: Quest) => ISLE_REGIONS.has((q.kind === 'land' ? q.target : game.zones.find((z) => z.id === (q.kind === 'zone' ? q.target : game.monsters.find((m) => m.id === q.target)?.zone_id))?.region) ?? '');
  /** Minutes of road, one way, over the whole story of the steward: on the post as far as it goes, then on foot (tests/db/work_close_by.test.mjs counts them on the map). */
  const STORY_ROAD: Record<string, number> = { sunreach: 560, duskmere: 753, kaldmark: 543, sylvarran: 802, valdremar: 652, varnholt: 787, ashcross: 0 };

  /** v0.45.4 (Arsen): Ashcross is said to be what it is, on its card and again before the ship sails. */
  const peril = $derived(mode === 'first' && chosen?.kind === 'neutral' ? __t("Very dangerous for new heroes. Beyond the city's own hunting ground, every land around Ashcross is level 35 to 40, and anyone may attack you outside the walls. Choose a kingdom if this is your first hero.") : '');

  const sails = $derived(mode === 'first' && onIsle());
  const sub = $derived(mode === 'first' ? __t('Your home, your guild and your enemies follow from this choice.') : __t('You belong to {0}. A guild of another side is left behind.', [sideName(me?.side)]));
  const note = $derived((sails ? __t('No ship comes back to the isle.') + ' ' : '')
    + (mode === 'first' ? __t('You can change sides later: at your level for {0} gold, once in 7 days.', [num(cost)])
      : free ? __t('Your kingdom has fallen, so this change is free. It works only in a city, and the next one waits 7 days.')
      : __t('Changing sides costs {0} gold (500 per level). It works only in a city, and the next one waits 7 days.', [num(cost)])));
  const yes = $derived.by(() => {
    if (!chosen) return __t('Choose a side');
    const name = trData(chosen.name);
    if (mode === 'change') return free ? __t('Join {0} for free', [name]) : __t('Join {0} for {1} gold', [name, num(cost)]);
    if (chosen.kind === 'neutral') return sails ? __t('Sail to {0}', [name]) : __t('Stay free in {0}', [name]);
    return sails ? __t('Swear to {0} and sail', [name]) : __t('Swear to {0}', [name]);
  });

  async function confirm() {
    if (!chosen) return;
    if (mode === 'first') {
      if ((onIsle() || peril) && !await askConfirm((peril ? '⚠ ' + peril + ' ' : '') + (onIsle() ? __t('Sail for {0}? You cannot come back to Hearthmoor Isle.', [trData(chosen.capital)]) + goodbye() : ''), { yes: onIsle() ? 'Set sail' : 'Stay free', danger: true })) return;
      await chooseSide(chosen.id);
      if (game.me?.character.side) onclose?.();
    } else {
      const g = guild.mine?.guild, leaves = g && !g.independent && g.side !== chosen.id;
      if (!await askConfirm(__t('Change from {0} to {1}?', [sideName(me?.side), trData(chosen.name)]) + ' ' + note + (leaves ? ' ' + __t('You also leave your guild {0}.', [g.name]) : ''), { yes: 'Change sides', danger: true })) return;
      await changeSide(chosen.id);
      if (game.me?.character.side === chosen.id) onclose?.();
    }
  }
</script>

<Chooser kind="side" title={mode === 'first' ? __t('Choose your side') : __t('Change sides')} {sub} {rows} bind:pick {yes} {note} busy={game.busy} onyes={confirm} {onclose}>
  {#snippet intro()}
    <ArtSlot slot="side-picker" />
    <p>Six kingdoms fight over the ruins of the Empire of Vael, and the Free City of Ashcross stands between them, bound to no crown. Swear to a kingdom for its protection and its perks, or stay free in Ashcross.</p>
    {#if !sides.loaded}<p class="muted">Loading…</p>{/if}
  {/snippet}
  {#snippet detail()}
    {#if chosen}
      {@const k = crownOf(chosen)}
      {@const f = folk(chosen.id)}
      {@const city = artUrl(`city-${capitalId(chosen)}`)}
      <div class="top" class:wide={!!city} class:bare={!city}>
        {#if city}<img src={city} alt="" width="1200" height="677" decoding="async" />{/if}
        <div class="say">
          <h3>{trData(chosen.name)}</h3>
          <p>{chosen.kind === 'crown' ? __t('A kingdom of players: it lives as long as its guilds hold their lands. If it falls, its heroes choose a new side once for free.') : trData(chosen.blurb)}</p>
        </div>
        {#if peril}<p class="peril" role="note">⚠ {peril}</p>{/if}
        <dl class="pm">
          <dt>Gives</dt><dd class="gives">{trData(chosen.advantage)}</dd>
          <dt>Costs</dt><dd class="costs">{trData(chosen.drawback)}</dd>
        </dl>
      </div>
      <dl class="facts">
        {#if f}<dt>People</dt><dd>{heroesSay(f.heroes)} · {guildsSay(f)}</dd>{/if}
        {#if k}<dt>Ruled by</dt><dd>{k.guild_name} [{k.tag}] · heroes {k.citizens}/{k.citizens_max}{#if k.level}{' '}· its capital's land is level {k.level}{/if}</dd>{/if}
        {#if chosen.suits}<dt>Good for</dt><dd>{trData(chosen.suits)}</dd>{/if}
        <dt>Capital</dt><dd>{trData(chosen.capital)}{#if chosen.dir && chosen.kind !== 'crown'}<span class="muted">{' '}· {trData(chosen.dir)}</span>{/if}{#if chosen.home_race}<span class="muted">{' '}· home of the {raceName(chosen.home_race)}</span>{/if}</dd>
        {#if mode === 'first' && chosen.id in STORY_ROAD}
          <dt>The way of the story</dt><dd>{STORY_ROAD[chosen.id] ? __t("About {0} of road for all of the steward's tasks together. Up to level {1} the crown's post carries you for free.", [fmtDur(STORY_ROAD[chosen.id] * 60), POST_LEVEL]) : __t("The steward's tasks all lie close to the city.")}</dd>
        {/if}
        {#if mode === 'first'}<dt>Lands of other crowns</dt><dd>{__t('A border writ of {0} gold at your level opens them for 24 hours.', [num(borderFee)])}</dd>{/if}
      </dl>
      {#if chosen.kind !== 'crown'}<p class="lore">{trData(chosen.lore)}</p>{/if}
      {#if chosen.later}<p class="small muted">{trData(chosen.later)}</p>{/if}
      {#if sails}<div class="save"><SaveCard sail /></div>{/if}
    {/if}
  {/snippet}
</Chooser>

<style>
  .peril { grid-column: 1 / -1; margin: 0; padding: 0.55rem 0.75rem; border: 1px solid var(--bad); border-left-width: 4px; border-radius: 6px; background: color-mix(in srgb, var(--bad) 14%, transparent); color: var(--ink); font-weight: 600; }
  .save:empty { display: none; }
  .save :global(button.primary) { background: none; color: var(--accent); }   /* the gold one is the foot's */
</style>
