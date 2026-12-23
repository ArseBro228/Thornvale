<script lang="ts">
  /**
   * v0.35.1: what an Artificer always carries, on the Skills page: the valve of the boiler, and for a Flaskmaster the recipe
   * book: four reagents by four, a mixture where two of them meet, a question mark until it was thrown in a fight you won.
   */
  import { game, kitSkills } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { REAGENTS, isVent, mixKey, mixOf, reagent } from '../lib/boiler';
  import Info from './Info.svelte';
  import SkillFacts from './SkillFacts.svelte';
  import SkillIcon from './SkillIcon.svelte';

  const kit = $derived(kitSkills());
  const vent = $derived(kit.find(isVent));
  const mixes = $derived(kit.filter((s) => mixOf(s)));
  const known = $derived(game.me?.character.mixes ?? []);
  let open = $state<string | null>(null);
  const shown = $derived(open === 'vent' ? vent : open && known.includes(open) ? mixes.find((s) => mixOf(s) === open) : undefined);
  const flip = (k: string) => (open = open === k ? null : k);
</script>

{#if kit.length}
  <div class="panel always">
    <div class="spread">
      <h3>{mixes.length ? 'Recipe book' : 'Always with you'}<Info label="Always with you"><p>These take no slot and nobody has to teach them to you.</p>{#if mixes.length}<p>Two reagents make a mixture. In a fight, tap both and throw. A mixture gets its page here once you have won a fight in which you threw it.</p>{/if}</Info></h3>
      {#if mixes.length}<span class="small muted">{__t('{0} of {1} found', [known.length, mixes.length])}</span>{/if}
    </div>
    <div class="row2">
      {#if vent}
        <button class="vent" class:sel={open === 'vent'} onclick={() => flip('vent')} title={__t(vent.description)}><SkillIcon skill={vent} size={38} /><span><strong>{__t(vent.name)}</strong><span class="small muted">3 Pressure or more</span></span></button>
      {/if}
      {#if mixes.length}
        <table class="grid4">
          <tbody>
            <tr><td></td>{#each REAGENTS as r (r.id)}<th scope="col" style="--c:{r.color}"><i></i>{__t(r.name)}</th>{/each}</tr>
            {#each REAGENTS as r, y (r.id)}
              <tr>
                <th scope="row" style="--c:{r.color}"><i></i><span class="rn">{__t(r.name)}</span></th>
                {#each REAGENTS as q, x (q.id)}
                  {#if x < y}<td></td>{:else}
                    {@const k = mixKey(r.id, q.id)}
                    {@const s = mixes.find((m) => mixOf(m) === k)}
                    <td>
                      {#if s && known.includes(k)}
                        <button class="cell" class:sel={open === k} style="--a:{r.color};--b:{q.color}" onclick={() => flip(k)} title={__t(s.name)}><SkillIcon skill={s} size={32} /><span class="nm">{__t(s.name)}</span></button>
                      {:else}<span class="cell q" style="--a:{r.color};--b:{q.color}" title={__t('{0} and {1}: never mixed', [__t(r.name), __t(q.name)])}>?</span>{/if}
                    </td>
                  {/if}
                {/each}
              </tr>
            {/each}
          </tbody>
        </table>
      {/if}
    </div>
    {#if shown}
      <div class="what">
        <SkillIcon skill={shown} size={40} />
        <div>
          <div><strong>{__t(shown.name)}</strong>{#if mixOf(shown)}{' '}<span class="small muted">{__t(reagent(mixOf(shown)![0]).name)} + {__t(reagent(mixOf(shown)![1]).name)}</span>{/if}</div>
          <div class="small">{__t(shown.description)}</div>
          <SkillFacts skill={shown} compact />
        </div>
      </div>
    {/if}
  </div>
{/if}

<style>
  .always { display: grid; gap: 0.6rem; }
  h3 { margin: 0; }
  .row2 { display: flex; flex-wrap: wrap; gap: 0.8rem; align-items: flex-start; }
  .vent { display: inline-flex; align-items: center; gap: 0.6rem; text-align: left; }
  .vent span { display: grid; }
  .sel { border-color: var(--accent); }
  .grid4 { flex: 1 1 26rem; min-width: 0; table-layout: fixed; border-collapse: separate; border-spacing: 4px; width: 100%; }
  .grid4 th { font-weight: 600; font-size: max(0.8rem, var(--fs-min)); line-height: 1.15; overflow-wrap: anywhere; text-align: center; padding: 0 0.15rem; }
  .grid4 th i { display: block; width: 14px; height: 14px; border-radius: 50%; margin: 0 auto 3px; background: var(--c); }
  .grid4 td { padding: 0; vertical-align: top; }
  .cell { width: 100%; min-height: 4.4rem; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 0.2rem; padding: 0.3rem 0.2rem; border-radius: 9px; border: 1px solid var(--line);
    background: linear-gradient(135deg, color-mix(in srgb, var(--a) 26%, var(--panel-2)), color-mix(in srgb, var(--b) 26%, var(--panel-2))); }
  .cell.sel { border-color: var(--accent); }
  .cell.q { font-size: 1.4rem; color: var(--muted); border-style: dashed; box-sizing: border-box; opacity: 0.75; }
  .nm { font-size: max(0.76rem, var(--fs-min)); line-height: 1.1; overflow-wrap: anywhere; text-align: center; }
  /* A phone has no room for the names twice: the rows keep their colour, the columns say what it is. */
  @media (max-width: 640px) {
    .grid4 { border-spacing: 3px; flex-basis: 100%; }
    .grid4 tr:first-child > :first-child { width: 1.4rem; }
    .grid4 .rn { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); }
    .grid4 th { padding: 0; font-size: 0.75rem; letter-spacing: -0.02em; vertical-align: middle; }
    .grid4 tr:first-child th { vertical-align: bottom; }
    .grid4 th i { margin-bottom: 2px; }
    .nm { font-size: 0.75rem; letter-spacing: -0.02em; }
    .cell { padding: 0.3rem 0.05rem; }
  }
  .what { display: flex; gap: 0.7rem; align-items: flex-start; border-top: 1px solid var(--line); padding-top: 0.6rem; }
  .what > div { min-width: 0; }
</style>
