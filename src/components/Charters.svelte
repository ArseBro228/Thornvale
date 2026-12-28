<script lang="ts">
  import LoadLine from './LoadLine.svelte';
  // v0.25.3: Specialist Charters. Without `prof`: the list at the Royal Court, where charters are unlocked.
  // With `prof`: that profession's charter tree at its Master, where perks are raised.
  import { tierName } from '../lib/types';
  import Info from './Info.svelte';
  import { game } from '../lib/game.svelte';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import {
    BRANCH_LABEL, charters, loadCharters, MAT_LABEL, rankUp, takeCapstone, unlockCharter,
    type Charter, type CharterBranch, type CharterNode,
  } from '../lib/charters.svelte';

  let { prof = null }: { prof?: string | null } = $props();

  $effect(() => {
    void game.me?.character.city_spot;
    void loadCharters();
  });

  const s = $derived(charters.state);
  const one = $derived(prof ? (s?.charters.find((c) => c.prof === prof) ?? null) : null);
  let open = $state<string | null>(null);
  const relicName = (id: string) => trData(game.resources[id]?.name ?? id);
  const have = (id: string) => s?.relics[id] ?? 0;
  const g = (n: number) => n.toLocaleString();
  const mats = (kind: string, tier: number, n: number) => __t('{0} × {1}, {2} or better', [n, MAT_LABEL[kind] ?? kind, tierName(tier)]);

  const BRANCHES: CharterBranch[] = ['mastery', 'guild', 'workshop'];
  const byBranch = (c: Charter, b: CharterBranch) => c.nodes.filter((n) => n.branch === b).sort((a, z) => a.slot - z.slot);
  // v0.25.4: a perk needs the nearest perk before it that is already in force (stage-4 perks are skipped).
  const prevNode = (c: Charter, branch: CharterBranch, slot: number) =>
    c.nodes.filter((x) => x.branch === branch && x.slot < slot && x.stage <= 2).sort((a, z) => z.slot - a.slot)[0] ?? null;
  const prevOk = (c: Charter, n: CharterNode) => {
    const p = n.branch === 'capstone' ? prevNode(c, n.slot === 0 ? 'mastery' : 'guild', 99) : prevNode(c, n.branch, n.slot);
    return !p || p.rank > 0;
  };
  function canRaise(c: Charter, n: CharterNode): boolean {
    const k = n.cost;
    if (!s || !k || n.stage > 2 || !c.unlocked || !prevOk(c, n)) return false;
    return c.level >= k.level && s.gold >= k.gold && have(k.relic) >= k.relic_n && k.have >= k.n;
  }
  function trialText(c: Charter): string {
    return c.trial === 'item'
      ? __t('Hand in one exceptional (superior or better) piece of the Thornheart tier or better that you made yourself.')
      : __t('Bring {0}.', [mats(c.mat_kind, 7, c.trial_n)]);
  }
  function trialOk(c: Charter): boolean {
    return c.trial === 'item' ? !!c.trial_item : (c.trial_have ?? 0) >= c.trial_n;
  }
  function unlockOk(c: Charter): boolean {
    return !!s && c.level >= s.unlock_level && s.gold >= s.next_gold && s.rep >= s.next_rep && trialOk(c);
  }
  const ranks = (c: Charter) => c.nodes.filter((n) => n.branch !== 'capstone').reduce((a, n) => a + n.rank, 0);
</script>

<div class="charters stack">
  {#if !s}
    <LoadLine of="charter_state" again={loadCharters} />
  {:else if !prof}
    <!-- At the Royal Court -->
    <div class="spread"><h3>📜 Specialist Charters<Info>A charter makes you a specialist of one profession: a top craftsman, or the engineer, medic or builder a guild needs in a siege. Unlock it here with the Crown's seal, then raise its perks one rank at a time at that profession's Master.</Info></h3><span class="muted small">{s.owned} held</span></div>
    <div class="need small">
      <span>{__t('Next charter: {0} gold (you have {1})', [g(s.next_gold), g(s.gold)])}</span>
      <span>{__t('{0} Royal Reputation (you have {1})', [g(s.next_rep), g(s.rep)])}</span>
      <span>{__t("Profession level {0} and the Master's Trial", [s.unlock_level])}</span>
    </div>
    {#if !s.side}<p class="note small">Only heroes sworn to a side can earn the Crown's seal.</p>{/if}
    <div class="list">
      {#each s.charters as c (c.prof)}
        <div class="card" class:held={c.unlocked}>
          <button class="head" aria-expanded={open === c.prof} onclick={() => (open = open === c.prof ? null : c.prof)}>
            <span><strong>{c.name}</strong> <span class="muted small">· {c.title}</span></span>
            <span class="small {c.unlocked ? 'good' : c.level >= s.unlock_level ? '' : 'muted'}">
              {c.unlocked ? __t('Held · {0} ranks', [ranks(c)]) : __t('Level {0}', [c.level])}
            </span>
          </button>
          {#if open === c.prof}
            <div class="body small">
              {#if c.unlocked}
                <p class="muted">Raise its perks at the {c.name} Master in any city.</p>
              {:else}
                <ul class="req">
                  <li class:ok={c.level >= s.unlock_level}>{c.name} level {s.unlock_level} (you: {c.level})</li>
                  <li class:ok={s.gold >= s.next_gold}>{g(s.next_gold)} gold</li>
                  <li class:ok={s.rep >= s.next_rep}>{g(s.next_rep)} Royal Reputation</li>
                  <li class:ok={trialOk(c)}>
                    Master's Trial: {trialText(c)}
                    {#if c.trial === 'item' && c.trial_item}<span class="muted"> {__t('You would hand in: {0}.', [trData(c.trial_item.name)])}</span>{/if}
                    {#if c.trial === 'mat'}<span class="muted"> {__t('You have {0}.', [g(c.trial_have ?? 0)])}</span>{/if}
                  </li>
                </ul>
                {#if s.at_court}
                  <button class="small" disabled={game.busy || !unlockOk(c)} onclick={() => unlockCharter(c.prof)}>Unlock the {c.name} charter</button>
                {:else}
                  <p class="muted">Unlock it at your side's Royal Court.</p>
                {/if}
              {/if}
            </div>
          {/if}
        </div>
      {/each}
    </div>
  {:else if one}
    <!-- At the Profession Master -->
    <div class="spread"><h3>{one.name} charter</h3><span class="muted small">{one.title}</span></div>
    {#if !one.unlocked}
      <p class="note small">The {one.name} charter is unlocked at your side's Royal Court (level {s.unlock_level}, {g(s.next_gold)} gold, {g(s.next_rep)} Royal Reputation and the Master's Trial). Here you can see what it holds.</p>
    {/if}
    <div class="relics small">
      <span>{g(s.gold)} gold</span>
      {#each ['charter_1', 'charter_2', 'charter_3'] as id (id)}<span class:none={!have(id)}>📜 {relicName(id)} <strong>{have(id)}</strong></span>{/each}
    </div>
    <div class="tree">
      {#each BRANCHES as b (b)}
        <section class="branch b-{b}">
          <h4>{__t(BRANCH_LABEL[b])}{#if b === 'guild'}<Info>Works for your whole guild in sieges, the battle for the land, guild cities and enterprises. For each perk the guild's best specialist counts.</Info>{/if}</h4>
          {#each byBranch(one, b) as n (n.id)}
            <div class="node" class:later={n.stage > 2} class:lit={n.rank > 0}>
              <div class="spread"><strong>{n.name}</strong><span class="small rank">{n.rank}/{n.max_rank}</span></div>
              <p class="small">{n.blurb}</p>
              {#if n.stage > 2}<p class="muted small">Arrives with the siege engines update.</p>{/if}
              {#if n.stage <= 2 && n.cost && one.unlocked}
                <p class="small muted cost">
                  {__t('Rank {0}', [n.rank + 1])}: <span class:bad={one.level < n.cost.level}>{__t('level {0}', [n.cost.level])}</span> ·
                  <span class:bad={s.gold < n.cost.gold}>{__t('{0} gold', [g(n.cost.gold)])}</span> ·
                  <span class:bad={have(n.cost.relic) < n.cost.relic_n}>{n.cost.relic_n} × {relicName(n.cost.relic)}</span> ·
                  <span class:bad={n.cost.have < n.cost.n}>{mats(one.mat_kind, n.cost.tier, n.cost.n)}</span>
                </p>
                {#if s.at_master === one.prof}
                  <button class="small primary" disabled={game.busy || !canRaise(one, n)} onclick={() => rankUp(n.id)}>
                    {!prevOk(one, n) ? __t('Needs the perk above') : __t('Raise to rank {0}', [n.rank + 1])}
                  </button>
                {/if}
              {/if}
            </div>
          {/each}
        </section>
      {/each}
    </div>
    <section class="caps">
      <h4>{__t(BRANCH_LABEL.capstone)} <span class="muted small">· hold one of the two</span><Info>{__t('The first costs level {0}, {1} gold, {2} Royal Reputation and {3} × {4}, and needs the last perk of its branch. Swapping later costs {5} gold.', [s.cap_level, g(s.cap_gold), g(s.cap_rep), s.cap_codex, relicName('charter_3'), g(s.swap_gold)])}</Info></h4>
      <div class="caprow">
        {#each byBranch(one, 'capstone') as n (n.id)}
          {@const mine = one.capstone === n.id}
          <div class="node cap" class:later={n.stage > 2} class:lit={mine}>
            <div class="spread"><strong>◆ {n.name}</strong>{#if mine}<span class="good small">Yours</span>{/if}</div>
            <p class="small">{n.blurb}</p>
            {#if n.stage > 2}
              <p class="muted small">Arrives with the siege engines update.</p>
            {:else if !mine && one.unlocked && s.at_master === one.prof}
              <button class="small primary" disabled={game.busy || !prevOk(one, n) || (one.capstone ? s.gold < s.swap_gold : one.level < s.cap_level || s.gold < s.cap_gold || s.rep < s.cap_rep || have('charter_3') < s.cap_codex)}
                onclick={() => takeCapstone(n.id)}>
                {one.capstone ? __t('Swap to this ({0} gold)', [g(s.swap_gold)]) : !prevOk(one, n) ? __t('Needs the last perk of its branch') : __t('Take this capstone')}
              </button>
            {/if}
          </div>
        {/each}
      </div>
    </section>
  {/if}
</div>

<style>
  .charters { gap: 0.6rem; }
  h3, h4 { margin: 0.2rem 0 0; }
  .tuck { margin: 0; }
  .need { display: flex; flex-wrap: wrap; gap: 0.3rem 1rem; padding: 0.5rem 0.65rem; border-radius: 10px; background: rgba(240, 201, 106, 0.08); border: 1px solid rgba(240, 201, 106, 0.3); }
  .note { padding: 0.45rem 0.55rem; border-radius: 8px; background: rgba(255, 255, 255, 0.05); margin: 0; }
  .list { display: grid; gap: 0.35rem; }
  .card { border-radius: 8px; border: 1px solid rgba(255, 255, 255, 0.08); min-width: 0; }
  .card.held { border-color: rgba(120, 200, 120, 0.35); }
  .head { width: 100%; display: flex; flex-wrap: wrap; justify-content: space-between; align-items: baseline; gap: 0.3rem 0.8rem; text-align: left; background: none; border: 0; padding: 0.55rem 0.65rem; min-height: 44px; color: inherit; cursor: pointer; }
  .body { padding: 0 0.65rem 0.6rem; display: grid; gap: 0.4rem; }
  .req { margin: 0; padding-left: 1.1rem; display: grid; gap: 0.2rem; }
  .req li { color: var(--bad-text); }
  .req li.ok { color: var(--good, #7ccf7c); }
  .relics { display: flex; flex-wrap: wrap; gap: 0.35rem; }
  .relics span { padding: 0.1rem 0.45rem; border-radius: 6px; background: rgba(255, 255, 255, 0.05); }
  .relics .none { color: var(--muted); background: none; }
  .tree { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 230px), 1fr)); gap: 0.6rem; }
  .branch { display: grid; gap: 0.4rem; align-content: start; min-width: 0; }
  .node { display: grid; gap: 0.3rem; padding: 0.5rem 0.6rem; border-radius: 8px; border: 1px solid rgba(255, 255, 255, 0.08); border-left: 3px solid var(--bc, #888); min-width: 0; }
  .b-mastery { --bc: #4f9fd6; } .b-guild { --bc: #e2552f; } .b-workshop { --bc: #6fb36c; } .cap { --bc: #e9b949; }
  .node.lit { background: rgba(255, 255, 255, 0.04); }
  .node.later { border-style: dashed; color: var(--muted); }
  .node p { overflow-wrap: anywhere; }
  .rank { font-variant-numeric: tabular-nums; }
  .cost .bad { color: var(--bad-text); }
  .caps { display: grid; gap: 0.4rem; }
  .caprow { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 260px), 1fr)); gap: 0.5rem; }
</style>
