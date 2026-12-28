<script lang="ts">
  // v0.43.0: the members of a guild, one line each: name, level, class, rank, when they were here last (a day, never an hour). What a leader or an officer
  // may do with somebody stands behind ⋯. In a narrow box a member takes two lines, and the name is as high as a finger.
  import { confirm } from '../lib/ask.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { kickMember, RANK_NAMES, setRank, type Guild, type GuildMember, type GuildRank } from '../lib/guild.svelte';
  import { lookAt } from '../lib/herolook.svelte';
  import { __t, U } from '../lib/i18n/index.svelte';
  import { daysSince } from '../lib/lastseen';
  import { sideName, sideOf } from '../lib/sides.svelte';
  import { className, type ClassId } from '../lib/types';

  let { g, members, rank }: { g: Guild; members: GuildMember[]; rank: GuildRank } = $props();
  const me = $derived(game.me!.character.id);
  const online = $derived(new Set(game.online));
  const canKick = (m: GuildMember) => m.id !== me && m.rank !== 'leader' && (rank === 'leader' || (rank === 'officer' && m.rank === 'member'));
  const may = (m: GuildMember) => (rank === 'leader' && m.id !== me) || canKick(m);
  const some = $derived(members.some(may));
  function last(m: GuildMember): string {
    if (online.has(m.name) || m.id === me) return __t('now');
    const d = daysSince(m.seen_at, serverNow());
    return d === null ? '—' : d === 0 ? __t('today') : d === 1 ? __t('yesterday') : U(d, 'd');
  }
  /** Whose buttons are open. */
  let manage = $state<string | null>(null);
</script>

<section class="panel mem">
  <h3>Members <span class="muted">{members.length}</span></h3>
  <ul class:some>
    <li class="hd" aria-hidden="true"><span>Name</span><span>Level</span><span>Class</span><span>Rank</span><span>Last here</span>{#if some}<span></span>{/if}</li>
    {#each members as m (m.id)}
      {@const here = online.has(m.name) || m.id === me}
      <li class:here>
        <span class="who"><button class="hname" title={m.name} onclick={() => lookAt(m.name)}>{m.name}</button>{#if m.id === me}<span class="muted small">(you)</span>{/if}{#if m.side && m.side !== g.side}<span class="small" title={sideName(m.side)}>{sideOf(m.side)?.crest ?? ''}</span>{/if}</span>
        <span class="lv">{m.level}</span><span class="cl" title={className(m.class as ClassId | null)}>{className(m.class as ClassId | null)}</span><span class="rk">{RANK_NAMES[m.rank]}</span>
        <span class="two small muted">level {m.level} {className(m.class as ClassId | null)} · {RANK_NAMES[m.rank]}</span>
        <span class="ls" class:good={here}>{last(m)}</span>
        {#if may(m)}<button class="dots" aria-expanded={manage === m.id} aria-label={__t('Manage: {0}', [m.name])} title="Manage" onclick={() => (manage = manage === m.id ? null : m.id)}>⋯</button>{/if}
        {#if manage === m.id}
          <div class="acts">
            {#if rank === 'leader'}
              <button disabled={game.busy} onclick={() => setRank(m.id, m.rank === 'member' ? 'officer' : 'member')}>{m.rank === 'member' ? 'Make officer' : 'Make member'}</button>
              <button disabled={game.busy} onclick={async () => { if (await confirm(`Make ${m.name} the leader of ${g.name}? You become an officer.`, { yes: 'Hand over', danger: true })) void setRank(m.id, 'leader'); }}>Make leader</button>
            {/if}
            {#if canKick(m)}<button disabled={game.busy} onclick={async () => { if (await confirm(`Remove ${m.name} from the guild?`, { yes: 'Remove', danger: true })) void kickMember(m.id); }}>Remove</button>{/if}
          </div>
        {/if}
      </li>
    {/each}
  </ul>
</section>

<style>
  .mem { container-type: inline-size; }
  h3 { margin: 0 0 var(--s-2); }
  h3 .muted { font-weight: 400; }
  ul { margin: 0; padding: 0; list-style: none; }
  li { --cols: minmax(0, 1fr) 2.2rem 5.7rem 4.2rem 4.4rem; display: grid; grid-template-columns: var(--cols); align-items: center; gap: 0 var(--s-2); min-height: 38px; border-top: 1px solid var(--line); font-size: var(--fs-3); }
  .some li { grid-template-columns: var(--cols) 2.25rem; }
  .hd { min-height: 1.7rem; border-top: 0; font-size: var(--fs-1); color: var(--muted); }
  .who { display: flex; align-items: center; gap: var(--s-1); min-width: 0; }
  .who::before { content: ''; flex: none; width: 8px; height: 8px; border-radius: 50%; background: var(--line); }
  .here .who::before { background: var(--good); }
  .hname { min-width: 0; min-height: 36px; font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .lv, .ls { font-variant-numeric: tabular-nums; }
  .cl, .rk { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--muted); }
  .ls { color: var(--muted); }
  .ls.good { color: var(--good); }
  .two { display: none; }
  .dots { min-height: 32px; padding: 0; background: none; border-color: transparent; font-size: var(--fs-5); line-height: 1; }
  .dots:hover, .dots[aria-expanded='true'] { border-color: var(--line); }
  .acts { grid-column: 1 / -1; display: flex; flex-wrap: wrap; justify-content: flex-end; gap: var(--s-2); padding: var(--s-1) 0 var(--s-2); }
  .acts button { min-height: var(--h-2); }
  @container (max-width: 429px) {
    .hd, .lv, .cl, .rk { display: none; }
    li, .some li { grid-template-columns: minmax(0, 1fr) auto 2.75rem; grid-template-areas: 'who ls dots' 'two two dots' 'acts acts acts'; padding: var(--s-1) 0; }
    ul:not(.some) li { grid-template-columns: minmax(0, 1fr) auto; grid-template-areas: 'who ls' 'two two'; }
    .who { grid-area: who; } .ls { grid-area: ls; font-size: var(--fs-2); }
    .hname { white-space: normal; overflow-wrap: anywhere; text-align: start; }
    .two { display: block; grid-area: two; padding-left: 0.75rem; }
    .dots { grid-area: dots; align-self: stretch; }
    .acts { grid-area: acts; }
  }
  @media (pointer: coarse) { .hname { min-height: var(--h-3); } .dots { min-height: var(--h-3); } .acts button { min-height: var(--h-3); } }
</style>
