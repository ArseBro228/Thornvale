<script lang="ts">
  // Proficiencies (v0.6.3): passive skills that grow with use and gate better gear, tools and patterns.
  import Info from './Info.svelte';
  import { game } from '../lib/game.svelte';
  import { profLevel, profXpFor, type ProfKind } from '../lib/types';
  import { profBonus } from '../lib/profbonus';

  const me = $derived(game.me!);
  const KINDS: { id: ProfKind; label: string; how: string }[] = [
    { id: 'weapon', label: 'Weapons', how: 'Win fights holding them.' },
    { id: 'armor', label: 'Armor', how: 'Win fights wearing it.' },
    { id: 'gathering', label: 'Gathering', how: 'Gather, or skin what you kill.' },
    { id: 'crafting', label: 'Crafting', how: 'Make things at the workshops and the Herb Garden.' },
  ];
  let open = $state(false);
  // v0.9.6: tap a proficiency to see what every level gives.
  let picked = $state<string | null>(null);
  const xp = (id: string) => me.profs?.[id] ?? 0;
</script>

<div class="panel stack">
  <div class="spread">
    <h3>Proficiencies<Info>Better weapons, armor, tools and Workshop patterns need them (Iron: 5, Silver: 10, then 10 more for each tier up to Thornheart and about 5 for each after it, up to 100). Open the list and tap one to see what each level gives.</Info></h3>
    <button class="link small" onclick={() => (open = !open)}>{open ? 'Hide' : 'Show'}</button>
  </div>
  {#if !open}
    {@const top = game.proficiencies.filter((p) => xp(p.id) > 0).sort((a, b) => xp(b.id) - xp(a.id)).slice(0, 4)}
    <p class="small muted">
      {#if top.length}{top.map((p) => `${p.name} ${profLevel(xp(p.id))}`).join(' · ')}{:else}Nothing practised yet.{/if}

    </p>
  {:else}
    {#each KINDS as k (k.id)}
      <div class="kind">
        <div class="spread"><strong class="small">{k.label}</strong><span class="small muted">{k.how}</span></div>
        {#each game.proficiencies.filter((p) => p.kind === k.id) as p (p.id)}
          {@const lv = profLevel(xp(p.id))}
          {@const from = profXpFor(lv)}
          {@const to = profXpFor(Math.min(100, lv + 1))}
          <button class="prof" class:picked={picked === p.id} title={p.blurb} aria-expanded={picked === p.id}
            onclick={() => (picked = picked === p.id ? null : p.id)}>
            <span class="name small">{p.name} <span class="caret">{picked === p.id ? '▾' : '▸'}</span></span>
            <span class="lv">{lv}</span>
            <div class="meter"><div style="width:{lv >= 100 ? 100 : ((xp(p.id) - from) / Math.max(1, to - from)) * 100}%"></div></div>
            <span class="small muted xp">{lv >= 100 ? 'max' : `${xp(p.id) - from}/${to - from}`}</span>
          </button>
          {#if picked === p.id}
            {@const b = profBonus(p.id, p.kind, lv)}
            <div class="detail small">
              <p class="muted">{p.blurb}</p>
              <strong>At level {lv}</strong>
              <ul>{#each b.now as t (t)}<li>{t}</li>{/each}</ul>
              {#if b.next.length}
                <strong>Level {lv + 1} adds</strong>
                <ul class="good">{#each b.next as t (t)}<li>{t}</li>{/each}</ul>
              {:else if lv >= 100}<p class="good">Mastered: level 100 is the top.</p>{/if}
              {#if b.milestones.length}
                <strong>Milestones</strong>
                <div class="miles">
                  {#each b.milestones as m (m.level + m.text)}
                    <span class:done={lv >= m.level}><b>{m.level}</b> {m.text}</span>
                  {/each}
                </div>
              {/if}
            </div>
          {/if}
        {/each}
      </div>
    {/each}
  {/if}
</div>

<style>
  .kind { border-top: 1px solid var(--line); padding-top: 0.35rem; }
  .prof { width: 100%; text-align: left; background: none; border: none; border-radius: 4px; padding: 0.15rem 0.2rem; min-height: 0; color: inherit; font: inherit; cursor: pointer; }
  .prof:hover, .prof.picked { background: var(--panel-2); }
  .caret { color: var(--muted); font-size: 0.75em; }
  .detail { border-left: 3px solid var(--accent); margin: 0.2rem 0 0.5rem 0.3rem; padding: 0.2rem 0.6rem; }
  .detail p { margin: 0.1rem 0 0.3rem; }
  .detail ul { margin: 0.15rem 0 0.4rem; padding-left: 1.1rem; }
  .miles { display: flex; flex-wrap: wrap; gap: 0.25rem 0.6rem; margin-top: 0.15rem; }
  .miles span { color: var(--muted); }
  .miles span.done { color: var(--good); }
  .prof { display: grid; grid-template-columns: 8.5rem 2rem 1fr 5.5rem; gap: 0.5rem; align-items: center; margin: 0.2rem 0; }
  .lv { font-weight: 700; text-align: right; }
  .meter { height: 6px; background: var(--panel-2, #2a241c); border-radius: 3px; overflow: hidden; }
  .meter div { height: 100%; background: var(--accent); }
  .xp { text-align: right; }
  @media (max-width: 420px) { .prof { grid-template-columns: 7rem 1.8rem 1fr; } .xp { display: none; } }
</style>
