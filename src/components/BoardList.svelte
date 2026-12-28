<script lang="ts">
  // The quests one giver has for you, with their buttons: the Bounty board (in a city, and in a village at the trader's shed), the Watch,
  // the steward... It stands in City.svelte and, for villages, in AreaPanel.svelte.
  import type { Snippet } from 'svelte';
  import { num } from '../lib/num';
  import { said } from '../lib/said';
  import { __t, fmtDur, U } from '../lib/i18n/index.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { acceptQuest, askAbandon, city, claimQuest, dialogue, loadCity, NPCS, questAt, questGoal, type Quest, type QuestNpc } from '../lib/city.svelte';
  import { noticeOrder, noticeSeconds } from '../lib/nextstep.svelte';
  import { TOWNSFOLK } from '../lib/townsfolk.svelte';
  import { STORY } from '../lib/storyline';
  import StoryTag from './StoryTag.svelte';
  import Info from './Info.svelte';
  import LoadLine from './LoadLine.svelte';

  let { npc = 'board', village = false, children }: { npc?: QuestNpc; /** the board of a village */ village?: boolean; /** more in the same panel */ children?: Snippet } = $props();

  const board = $derived(npc === 'board');
  const cs = $derived(city.state);
  const c = $derived(game.me!.character);
  const teller = $derived(TOWNSFOLK.find((p) => (p.gives ?? []).includes(npc)));
  const activeCount = $derived(cs ? cs.quests.filter((q) => q.status === 'active' || q.status === 'ready').length : 0);
  // The board lists what you hold first, then the notices that suit you: near your level, and not too far a road.
  const list = $derived.by(() => {
    const all = cs ? cs.quests.filter((q) => q.npc === npc) : [];
    if (!board) return all;
    const held = (q: Quest) => (q.status === 'ready' ? 0 : q.status === 'active' ? 1 : 2);
    return [...all].sort((x, y) => held(x) - held(y) || noticeOrder(x) - noticeOrder(y) || x.min_level - y.min_level);
  });
  let all = $state(false);
  function rewards(q: Quest): string {
    const r = [`${num(q.reward_gold)} gold`, `${num(q.reward_xp)} XP`];
    if (q.reward_item) r.push(q.reward_item);
    if (q.reward_consumable) r.push(`${q.reward_qty} × ${q.reward_consumable}`);
    if (q.reward_relic) r.push(__t('keepsake: {0}', [q.reward_relic]));
    return r.join(' · ');
  }
  const waitText = (iso: string) => {
    const ms = new Date(iso).getTime() - serverNow();
    if (ms <= 0) return null;
    const h = Math.floor(ms / 3600000), m = Math.ceil((ms % 3600000) / 60000);
    return h > 0 ? `${U(h, 'h')} ${U(m, 'm')}` : U(m, 'm');
  };
</script>

{#if !cs}
  <div class="panel"><LoadLine of="get_city_state" again={loadCity} /></div>
{:else}
  <p class="muted small">Quests in progress: <button class="link small" title="Quests tab" onclick={() => (game.wantTab = 'quests')}>{activeCount}/{cs.quest_max_active}</button><Info>Wins count from the moment you accept, in manual and auto fights alike.</Info></p>
  <div class="panel">
    <div class="spread"><h3>{#if village}The village board<Info>Nailed to the door of the trader's shed: the same notices as in the city, those from around here first. Take them here, hand them in here.</Info>{:else}{NPCS[npc].name}<Info>{NPCS[npc].role}. <em>{NPCS[npc].blurb}</em></Info>{/if}</h3>{#if teller}<button class="small" onclick={() => (dialogue.with = teller.id)}>💬 Talk</button>{/if}</div>
    {#if list.length === 0}
      <p class="muted small">{board ? 'No bounties for your level right now.' : 'Nothing for you right now. Come back stronger.'}</p>
    {/if}
    {#each (board && !all ? list.slice(0, 8) : list) as q (q.id)}
      {@const wait = q.available_at ? waitText(q.available_at) : null}
      <div class="quest" class:ready={q.status === 'ready'} class:beginner={q.id in STORY}>
        <StoryTag id={q.id} />
        <div class="spread">
          <strong>{q.title}</strong>
          {#if q.min_level > c.level}<span class="muted small">needs lv {q.min_level}</span>{/if}
        </div>
        <p class="small story">{said(q.intro)}</p>
        <div class="small">{questGoal(q)}{questAt(q)}{#if board}{@const road = noticeSeconds(q)}{#if road}<span class="muted">{' '}· 🚶 {fmtDur(road)}</span>{/if}{/if}</div>
        {#if q.status === 'active' || q.status === 'ready'}
          <div class="bar thin"><div style="width:{(q.progress / q.need) * 100}%;background:var(--good)"></div></div>
          <div class="small muted">{q.progress}/{q.need}</div>
        {/if}
        <div class="small muted">Reward: {rewards(q)}</div>
        <div class="row">
          {#if q.status === 'ready'}
            <button class="primary" disabled={game.busy} onclick={() => claimQuest(q.id)}>Hand in</button>
          {:else if q.status === 'active'}
            <button class="small" disabled={game.busy} onclick={() => askAbandon(q)}>Abandon</button>
          {:else if wait}
            <span class="muted small">Done{q.times_done > 1 ? ` ${q.times_done} times` : ''}. New bounty in {wait}.</span>
          {:else}
            <button disabled={game.busy || q.min_level > c.level || activeCount >= cs.quest_max_active} onclick={() => acceptQuest(q.id)}>Accept</button>
          {/if}
        </div>
      </div>
    {/each}
    {@render children?.()}
    {#if board && list.length > 8}
      <button class="link small" onclick={() => (all = !all)}>{all ? 'Show the nearest 8' : `Show all ${list.length} notices`}</button>
    {/if}
  </div>
{/if}

<style>
  .quest { padding: 0.6rem 0; border-bottom: 1px solid var(--line); }
  .quest:last-child { border-bottom: none; }
  .quest p { margin: 0.25rem 0; }
  .quest .row { margin-top: 0.4rem; }
  .quest.ready strong { color: var(--good); }
  .quest.beginner { padding: 0.6rem 0.7rem; margin: 0.4rem 0; border: 1px solid color-mix(in srgb, var(--good) 40%, var(--line)); border-left: 4px solid var(--good); border-radius: 10px; background: linear-gradient(135deg, color-mix(in srgb, var(--good) 8%, transparent), transparent 60%); }
</style>
