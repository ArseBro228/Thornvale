<script lang="ts">
  import { errText } from '../lib/logtext.svelte';
  // v0.11.4: items lying on the ground here. Anyone in this place can pick them up.
  import { supabase } from '../lib/supabase';
  import { game, refresh, serverNow, toast } from '../lib/game.svelte';
  import { itemTier, rarityName } from '../lib/types';
  import ItemIcon from './ItemIcon.svelte';
  import { itemGlyph } from '../lib/icons';
  import { ground, loadGround } from '../lib/ground.svelte';

  const me = $derived(game.me!);
  let now = $state(serverNow());
  let busy = $state(false);
  const loc = $derived(me.character.location);
  $effect(() => {
    void loc;
    void loadGround();
    const t = setInterval(() => void loadGround(), 15000);
    const n = setInterval(() => (now = serverNow()), 1000);
    return () => { clearInterval(t); clearInterval(n); };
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

{#if items.length}
  <div class="panel ground">
    <h3>On the ground <span class="muted small">{items.length}</span></h3>
    {#each items as g (g.id)}
      {@const t = game.itemBrief[g.item_id]}
      <div class="row it">
        {#if t}<ItemIcon kind={itemGlyph(t, game.weaponTypes)} rarity={g.rarity ?? t.rarity} size={26} />{/if}
        <div class="grow">
          <span class={g.rarity ?? ''} class:ench={g.enchanted}>{g.enchanted ? '✦ ' : ''}{g.name}</span>
          <span class="muted small">{rarityName(g.rarity ?? 'common')}{t ? ` · Tier ${itemTier(t)} · lv ${t.min_level}` : ''} · {g.mine ? 'you dropped it' : `dropped by ${g.dropper ?? 'someone'}`} · crumbles in {left(g.expires_at)}</span>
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
