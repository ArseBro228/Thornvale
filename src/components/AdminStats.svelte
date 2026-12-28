<script lang="ts">
  // v0.40.0 admin: do heroes come back, where do they stop, and how much gold is in the world (admin_stats, world_days).
  // Counted by the server itself: no outside service, nothing about a person, only heroes.
  import { onMount } from 'svelte';
  import LoadLine from './LoadLine.svelte';
  import Info from './Info.svelte';
  import { loadInto } from '../lib/loading.svelte';
  import { dateLocale, trData } from '../lib/i18n/index.svelte';
  import { CLASSES, type ClassId } from '../lib/types';

  type Week = { week: string; heroes: number; of1: number; d1: number; of7: number; d7: number; of30: number; d30: number };
  type Day = { day: string; heroes: number; active: number; new: number; gold_purse: number; gold_bank: number; gold_guild: number; gold_other: number; sales: number; sales_gold: number; listings: number };
  type Stats = {
    heroes: number; sailed: number; classless: number; weeks: Week[]; days: Day[];
    story: { id: string; title: string; taken: number; done: number }[]; steward: { n: number; taken: number; done: number }[];
    levels: { lo: number; n: number; active: number }[]; classes: { class: string; n: number; active: number }[];
    gone: { id: string; title: string; n: number }[];
  };
  let s = $state<Stats | null>(null);
  const load = () => loadInto<Stats>('admin_stats', (d) => { s = d; });
  onMount(() => { void load(); });

  const n = (x: number) => x.toLocaleString();
  const fmtDay = (d: string) => new Date(`${d}T12:00:00Z`).toLocaleDateString(dateLocale(), { day: 'numeric', month: 'short' });
  const pct = (a: number, of: number) => (of ? `${Math.round((100 * a) / of)}%` : '·');
  const total = (d: Day) => d.gold_purse + d.gold_bank + d.gold_guild + d.gold_other;
  const band = (lo: number) => (lo >= 70 ? '70+' : lo === 1 ? '1-4' : `${lo}-${lo + 4}`);
  const most = (list: { n: number }[]) => Math.max(1, ...list.map((x) => x.n));
</script>

{#snippet bar(label: string, value: number, of: number, note: string)}
  <div class="b"><span class="bl">{label}</span><span class="bt" aria-hidden="true"><span style="width:{Math.max(value ? 2 : 0, (100 * value) / Math.max(1, of))}%"></span></span><span class="bn">{note}</span></div>
{/snippet}

{#if !s}<LoadLine of="admin_stats" again={load} />{:else}
  {@const st = s}
  <div class="tool stack">
    <div class="spread"><h3>Who comes back<Info>Of the heroes made in a week, how many were seen again at least 1, 7 or 30 days after their first day. A share counts only heroes who are old enough for it. Heroes of the test lab are left out everywhere on this page.</Info></h3><button class="link" onclick={load}>Refresh</button></div>
    <p class="small muted">Heroes: {n(st.heroes)} · across the sea: {n(st.sailed)} · without a class: {n(st.classless)}</p>
    <div class="scroll"><table>
      <thead><tr><th>Week of</th><th class="n">New</th><th class="n">Day 1</th><th class="n">Day 7</th><th class="n">Day 30</th></tr></thead>
      <tbody>{#each st.weeks as w (w.week)}<tr><td>{fmtDay(w.week)}</td><td class="n">{n(w.heroes)}</td>
        <td class="n" title="{w.d1}/{w.of1}">{pct(w.d1, w.of1)}</td><td class="n" title="{w.d7}/{w.of7}">{pct(w.d7, w.of7)}</td><td class="n" title="{w.d30}/{w.of30}">{pct(w.d30, w.of30)}</td></tr>{/each}</tbody>
    </table></div>
  </div>

  <div class="tool stack">
    <h3>How far the story goes<Info>Heroes who finished a quest / heroes who took it. The bar is the share of all heroes who finished it.</Info></h3>
    {#each st.story as q (q.id)}{@render bar(trData(q.title), q.done, st.heroes, `${n(q.done)} / ${n(q.taken)}`)}{/each}
    <h4>The steward's quests</h4>
    {#each st.steward as q (q.n)}{@render bar(`${q.n}`, q.done, st.sailed, `${n(q.done)} / ${n(q.taken)}`)}{:else}<p class="small muted">Nothing yet.</p>{/each}
    {#if st.gone.length}
      <h4>The last quest of heroes who have been gone for a week</h4>
      {#each st.gone as q (q.id)}{@render bar(trData(q.title), q.n, st.gone[0].n, n(q.n))}{/each}
    {/if}
  </div>

  <div class="tool stack">
    <h3>Levels<Info>All heroes, and in brackets those seen in the last 7 days.</Info></h3>
    {#each st.levels as l (l.lo)}{@render bar(band(l.lo), l.n, most(st.levels), `${n(l.n)} (${n(l.active)})`)}{/each}
    <h3>Classes</h3>
    {#each st.classes as c (c.class)}{@render bar(CLASSES[c.class as ClassId]?.name ?? 'No class', c.n, most(st.classes), `${n(c.n)} (${n(c.active)})`)}{/each}
  </div>

  <div class="tool stack">
    <h3>The world day by day<Info>Written once a day for the day before (UTC). Gold is what was there at that moment: in purses, in the bank, with guilds and kingdoms, and in letters and tills.</Info></h3>
    {#if st.days.length}
      <div class="scroll"><table>
        <thead><tr><th>Day</th><th class="n">Played</th><th class="n">New</th><th class="n">Gold</th><th class="n">Purses</th><th class="n">Bank</th><th class="n">Guilds</th><th class="n">Other</th><th class="n">Sales</th><th class="n">For gold</th></tr></thead>
        <tbody>{#each st.days as d (d.day)}<tr><td>{fmtDay(d.day)}</td><td class="n">{n(d.active)}</td><td class="n">{n(d.new)}</td><td class="n"><strong>{n(total(d))}</strong></td><td class="n">{n(d.gold_purse)}</td><td class="n">{n(d.gold_bank)}</td><td class="n">{n(d.gold_guild)}</td><td class="n">{n(d.gold_other)}</td><td class="n">{n(d.sales)}</td><td class="n">{n(d.sales_gold)}</td></tr>{/each}</tbody>
      </table></div>
    {:else}<p class="small muted">The first line comes with the next day.</p>{/if}
  </div>
{/if}

<style>
  p, h3, h4 { margin: 0; }
  .tool + .tool { margin-top: 1rem; }
  .scroll { overflow-x: auto; }
  table { border-collapse: collapse; width: 100%; font-size: 0.85rem; white-space: nowrap; }
  th, td { padding: 0.25rem 0.5rem; text-align: left; border-bottom: 1px solid var(--line); }
  .n { text-align: right; font-variant-numeric: tabular-nums; }
  .b { display: grid; grid-template-columns: minmax(0, 9fr) minmax(0, 11fr) auto; gap: 0.5rem; align-items: center; font-size: 0.85rem; }
  .bl { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .bt { height: 8px; border-radius: 4px; background: var(--line); overflow: hidden; }
  .bt span { display: block; height: 100%; border-radius: 4px; background: var(--accent); }
  .bn { min-width: 4.5rem; text-align: right; font-variant-numeric: tabular-nums; }
</style>
