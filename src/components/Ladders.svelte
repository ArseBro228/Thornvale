<script lang="ts">
  // v0338: the Hall of Names: four ladders of fifty, and your own line at the foot, whatever its place. (Since v0.15.0: the twenty best duellists.)
  import Info from './Info.svelte';
  import OneLine from './OneLine.svelte';
  import ScreenHead from './ScreenHead.svelte';
  import Tabs from './Tabs.svelte';
  import Window from './Window.svelte';
  import { lookAt } from '../lib/herolook.svelte';
  import { dateLocale, plural, trData } from '../lib/i18n/index.svelte';
  import { guildColors } from '../lib/ink';
  import { ladders, showLadder, type LadderKind, type LadderRow } from '../lib/ladders.svelte';
  import { endsIn } from '../lib/news.svelte';
  import { num } from '../lib/num';
  import { sideOf } from '../lib/sides.svelte';
  import { className } from '../lib/types';

  let { onclose }: { onclose: () => void } = $props();
  const kind = $derived(ladders.open ?? 'week');
  const l = $derived(ladders.got[kind]);
  const clock = (at: string) => new Date(at).toLocaleTimeString(dateLocale(), { hour: '2-digit', minute: '2-digit' });
  const crest = (side: string | undefined) => { const s = sideOf(side); return s && { sign: s.crest, name: trData(s.name) }; };
</script>

{#snippet cells(r: LadderRow, place: number | undefined, own = false)}
  {@const c = crest(r.side)}
  <span class="rank" class:first={!!place && place <= 3}>{place ?? '–'}</span>
  <span class="who">
    {#if r.guild_name}
      <span class="nm" style={guildColors(r.color)}><span class="tag">{r.tag}</span> <strong>{r.guild_name}</strong></span>
      <span class="muted small">{#if c}<span title={c.name}>{c.sign}</span>{' '}{/if}{plural(r.x ?? 0, 'member', 'members')} · {plural(r.y ?? 0, 'land', 'lands')}{#if r.stars}{' '}<span class="stars">{'★'.repeat(r.stars)}</span>{/if}</span>
    {:else}
      <strong class="nm">{#if own}You{:else}{r.hero_name}{/if}</strong>
      <span class="muted small">{#if c}<span title={c.name}>{c.sign}</span>{' '}{/if}{className(r.class ?? null)}{#if kind !== 'level'}{' '}{r.level}{/if}{#if kind === 'level'}{' '}<span class="nw">· {r.x}%</span>{/if}</span>
      {#if kind === 'duels'}<span class="muted small">{r.x} won, {r.y} lost</span>{/if}
    {/if}
  </span>
  <strong class="v">{#if kind === 'week'}{plural(r.v ?? 0, 'win', 'wins')}{:else}{num(r.v)}{/if}</strong>
{/snippet}

<Window title="The Hall of Names" {onclose} width={560} z={23} at={kind}>
  {#snippet info()}<Info>The fifty first of every ladder, and your own line at the foot whatever its place. The lists are worked out anew every ten minutes. Tap a hero to see what they wear.</Info>{/snippet}
  {#snippet tabs()}<Tabs label="The Hall of Names" value={kind} onpick={(v) => void showLadder(v as LadderKind)}
    tabs={[{ id: 'week', label: 'This week' }, { id: 'level', label: 'Level' }, { id: 'duels', label: 'Duels' }, { id: 'guilds', label: 'Guilds' }]} />{/snippet}
  {#snippet foot()}
    {#if !l}<span class="small muted">Loading…</span>
    {:else if l.me}<div class="ln own">{@render cells(l.me, l.me.place, true)}</div>
    {:else}<span class="small muted">You are in no guild yet, so there is no line of yours.</span>{/if}
  {/snippet}
  <ScreenHead flat art="scene-pvp-ladder">{#snippet sub()}
    {#if kind === 'week'}Experience won since Monday, counted in wins at your own level: nobody is too small for this list.
    {:else if kind === 'level'}By level, then by the way through it. Past the last level experience goes on counting, for this list and for nothing else.
    {:else if kind === 'duels'}Every hero starts at 1000. A live one-on-one fight moves rating from the loser to the winner: more for beating a stronger duellist, less each time you fight the same hero again within a day. Party fights do not count.
    {:else}Glory comes from sieges and wars won. Stars at 10, 30, 75, 150 and 300 Glory; it fades 10% a month.{/if}
  {/snippet}</ScreenHead>
  {#if !l}
    {#if ladders.no}<OneLine tone="bad" title="Could not load this." sub={ladders.no} role="status">{#snippet act()}<button onclick={() => void showLadder(kind)}>Try again</button>{/snippet}</OneLine>
    {:else}<p class="small muted">Loading…</p>{/if}
  {:else}
    {#if l.last?.length}
      <p class="small last"><span class="muted">Last week:</span> {#each l.last as r, i (i)}<span>{['🥇', '🥈', '🥉'][(r.place ?? i + 1) - 1]} <button class="hname" title="See the hero" onclick={() => lookAt(r.hero_name!)}><strong>{r.hero_name}</strong></button> <span class="muted wins">{plural(r.v ?? 0, 'win', 'wins')}</span></span>{/each}</p>
    {/if}
    {#if !l.rows.length}
      <p>{#if kind === 'week'}Nobody has won a fight this week. The first line is yours.{:else if kind === 'duels'}Nobody has fought a live duel yet. Be the first: challenge a hero under “Here now”.{:else}No guild has won Glory yet.{/if}</p>
    {:else}
      <ol>
        {#each l.rows as r, i (i)}
          <li>
            {#if r.hero_name}<button class="ln" class:own={l.me?.place === i + 1} title="See the hero" onclick={() => lookAt(r.hero_name!)}>{@render cells(r, i + 1)}</button>
            {:else}<div class="ln" class:own={l.me?.place === i + 1}>{@render cells(r, i + 1)}</div>{/if}
          </li>
        {/each}
      </ol>
    {/if}
    {#if l.at}<p class="small muted">As of {clock(l.at)}.{#if l.ends_at}{' '}This week ends in {endsIn(l.ends_at)}.{/if}</p>{/if}
  {/if}
</Window>

<style>
  ol { list-style: none; margin-bottom: 0; padding: 0; }
  li:nth-child(odd) { background: rgb(255 255 255 / 0.03); border-radius: var(--r-2); }
  .ln { display: grid; grid-template-columns: minmax(1.7rem, auto) minmax(4.9rem, 1fr) auto; gap: 0 var(--s-2); align-items: center; width: 100%; min-height: var(--h-3); padding: var(--s-1) var(--s-2); border: 1px solid transparent; border-radius: var(--r-2); background: none; color: inherit; font: inherit; text-align: left; }
  button.ln:hover { background: var(--panel-2); }
  li .ln.own { border-color: var(--accent); }
  .rank { text-align: right; color: var(--muted); font-variant-numeric: tabular-nums; }
  .rank.first { color: var(--accent); font-weight: 700; }
  .who { display: flex; flex-wrap: wrap; align-items: baseline; gap: 0 var(--s-2); min-width: 0; }
  .nm { overflow-wrap: anywhere; }
  .nw { white-space: nowrap; }
  .who .small:has(+ .small) { margin-right: var(--s-2); }
  .v { text-align: right; color: var(--accent); font-variant-numeric: tabular-nums; }
  .tag { padding: 0 var(--s-1); border-radius: var(--r-1); background: var(--gc, var(--accent)); color: var(--gi, #000); font-size: var(--fs-1); font-weight: 700; }
  .stars { color: var(--accent); }
  .last { display: flex; flex-wrap: wrap; gap: var(--s-1) var(--s-3); align-items: baseline; }
  /* A finger needs room: on phones the three names share one line instead of three low ones. */
  @media (pointer: coarse) { .last { gap: 0 var(--s-3); } .last .hname { min-height: var(--h-3); } .last .wins { display: none; } }
</style>
