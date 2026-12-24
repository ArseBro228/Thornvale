<script lang="ts">
  // v0.40.0: somebody of your party, your guild or your friends calls for help. The card says who, against what and where;
  // it joins the fight when you stand there and leads the way when you do not.
  import { game, liveHp } from '../lib/game.svelte';
  import { helpCalls, joinFight, loadHelp } from '../lib/social.svelte';
  import { goTo, secondsTo, trail } from '../lib/nextstep.svelte';
  import { fmtDur, trData } from '../lib/i18n/index.svelte';
  import { PARTY_MAX } from '../lib/types';

  const c = $derived(game.me!.character);
  const me = $derived(game.me!);
  const calls = $derived(me.battle ? [] : helpCalls.list.filter((h) => !helpCalls.hidden.includes(h.id)).slice(0, 2));
  const stuck = $derived(game.busy || !!c.action || !!c.auto_monster || !!me.battle || liveHp() < 1);
  // While a card is up it is looked after: a fight that is over takes its card along.
  const any = $derived(calls.length > 0);
  $effect(() => {
    if (!any) return;
    const t = setInterval(() => { if (document.visibilityState === 'visible') void loadHelp(); }, 20000);
    return () => clearInterval(t);
  });
  const hide = (id: number) => (helpCalls.hidden = [...helpCalls.hidden, id]);
  async function join(id: number) { if (await joinFight(id)) { hide(id); game.wantTab = 'adventure'; } else void loadHelp(); }
</script>

{#if any}
  <div class="calls" role="status">
    {#each calls as h (h.id)}
      {@const here = h.zone === c.location}
      {@const secs = here ? null : secondsTo({ zone: h.zone })}
      <div class="panel call">
        <div class="grow"><strong>🆘 {h.by} calls for help</strong>
          <div class="small">{h.monster} <span class="muted">lv {h.level}{h.kind === 'boss' ? ' · boss' : ''}</span> · 📍 {trData(game.zones.find((z) => z.id === h.zone)?.name ?? h.zone)}</div></div>
        {#if here}<button class="primary small" disabled={stuck || h.n >= PARTY_MAX} onclick={() => join(h.id)}>⚔ Join fight</button>
        {:else if secs !== null}<button class="small" disabled={stuck || trail.to?.zone === h.zone} onclick={() => goTo({ zone: h.zone })}>🚶 Take me there · {fmtDur(secs)}</button>{/if}
        <button class="link" onclick={() => hide(h.id)} aria-label="Close">✕</button>
      </div>
    {/each}
  </div>
{/if}

<style>
  .calls { position: fixed; left: 50%; transform: translateX(-50%); top: 4.2rem; z-index: 55; width: min(460px, calc(100% - 1rem)); display: grid; gap: 0.4rem; }
  .call { display: flex; flex-wrap: wrap; align-items: center; gap: 0.5rem; margin: 0; padding: 0.5rem 0.65rem; border-left: 4px solid var(--bad); box-shadow: 0 4px 18px rgba(0, 0, 0, 0.5); }
  .grow { flex: 1 1 12rem; min-width: 0; }
  @media (max-width: 860px) { .calls { top: 6.3rem; } }
</style>
