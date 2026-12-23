<script lang="ts">
  import Metal from './Metal.svelte';
  import { errText } from '../lib/logtext.svelte';
  // v0.11.4: items lying on the ground here. Anyone in this place can pick them up.
  import { supabase } from '../lib/supabase';
  import { briefOf, game, refresh, serverNow, toast } from '../lib/game.svelte';
  import { itemTier, rarityName } from '../lib/types';
  import ItemIcon from './ItemIcon.svelte';
  import { itemGlyph } from '../lib/icons';
  import { ground, loadGround } from '../lib/ground.svelte';

  let now = $state(serverNow());
  let busy = $state(false);
  // v0.25.1: the area panel loads what lies here (it shows the count on its Ground tab); this keeps the clock.
  $effect(() => {
    void loadGround();
    const n = setInterval(() => (now = serverNow()), 1000);
    return () => clearInterval(n);
  });
  const items = $derived(ground.items.filter((g) => new Date(g.expires_at).getTime() > now));
  const left = (iso: string) => {
    const s = Math.max(0, Math.round((new Date(iso).getTime() - now) / 1000));
    return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
  };
  async function pick(id: number) {
    busy = true;
    const { data, error } = await supabase.rpc('pick_up', { p_id: id });
    busy = false;
    if (error) toast(errText(error), 'error');
    else toast(`Picked up ${data}.`);
    await Promise.all([loadGround(), refresh()]);
  }
</script>

{#if !items.length}
  <p class="muted small">Nothing lies on the ground here. A drop that does not fit in a full bag lands here for 30 minutes, and so does anything a hero drops with ⤓.</p>
{:else}
  <div class="panel ground">
    <h3>On the ground <span class="muted small">{items.length}</span></h3>
    {#each items as g (g.id)}
      {@const t = briefOf(g.item_id)}
      <div class="row it">
        {#if t}<ItemIcon kind={itemGlyph(t, game.weaponTypes)} rarity={g.rarity ?? t.rarity} size={26} />{/if}
        <div class="grow">
          <span class={g.rarity ?? ''} class:ench={g.enchanted}>{g.enchanted ? '✦ ' : ''}{g.name}</span>
          <span class="muted small">{rarityName(g.rarity ?? 'common')}{#if t}{' '}· <Metal t={itemTier(t)} /> · lv {t.min_level}{/if} · {g.left_full ? (g.mine ? 'your bag was full' : `${g.dropper ?? 'someone'}'s bag was full`) : g.mine ? 'you dropped it' : `dropped by ${g.dropper ?? 'someone'}`} · crumbles in {left(g.expires_at)}</span>
        </div>
        <button disabled={busy || game.busy} onclick={() => pick(g.id)}>Pick up</button>
      </div>
    {/each}
  </div>
{/if}

<style>
  .it { align-items: center; gap: 0.5rem; padding: 0.3rem 0; border-bottom: 1px solid var(--line); flex-wrap: nowrap; }
  .grow { flex: 1; min-width: 0; display: flex; flex-direction: column; }
  .ench { text-shadow: 0 0 8px rgba(201, 161, 74, 0.8); }
</style>
