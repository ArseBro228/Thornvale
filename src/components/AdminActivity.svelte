<script lang="ts">
  import { confirm } from '../lib/ask.svelte';
  // v0.13.1 admin: what players are doing with each other right now: trades, Call for help fights,
  // Auto-Battle sessions and Junk Dealer auctions.
  import { onMount } from 'svelte';
  import { adminCall, game } from '../lib/game.svelte';

  type Trade = {
    id: number; status: string; updated_at: string; location: string | null; a_name: string; b_name: string;
    a_gold: number; b_gold: number; a_n: number; b_n: number; a_ok: boolean; b_ok: boolean; b_joined: boolean; item_names: string[];
  };
  type Help = { id: number; monster_name: string; monster_level: number; monster_hp: number; monster_max_hp: number; turn: number; zone_id: string; called_by: string | null; heroes: number };
  type Auto = { id: number; name: string; monster_name: string; started_at: string; fights: number; won: number; xp: number; gold: number; items: number };
  type Junk = { slot: number; kind: string; ref: string; qty: number; bid: number; bids: number; ends_at: string; bidder: string | null };
  type Activity = { trades: Trade[]; help: Help[]; auto: Auto[]; junk: Junk[]; cron: boolean };

  let a = $state<Activity | null>(null);
  let showDone = $state(false);
  const load = async () => (a = await adminCall<Activity>('admin_activity'));
  onMount(load);
  async function act(fn: string, args: Record<string, unknown>, ok: string) {
    if ((await adminCall(fn, args, ok)) !== null) await load();
  }
  const ago = (iso: string) => {
    const s = Math.round((Date.now() - new Date(iso).getTime()) / 1000);
    return s < 60 ? `${s}s` : s < 3600 ? `${Math.round(s / 60)}m` : s < 86400 ? `${Math.round(s / 3600)}h` : `${Math.round(s / 86400)}d`;
  };
  const left = (iso: string) => Math.max(0, Math.round((new Date(iso).getTime() - Date.now()) / 1000));
  const zoneName = (id: string) => game.zones.find((z) => z.id === id)?.name ?? id;
  const refName = (j: Junk) => (j.kind === 'item' ? game.itemBrief[j.ref]?.name : game.resources[j.ref]?.name) ?? j.ref;
  const trades = $derived((a?.trades ?? []).filter((t) => showDone || t.status === 'open'));
</script>

<div class="stack">
  <div class="spread"><p class="small muted">Live player activity. {a && !a.cron ? 'The background job for Junk auctions is not installed: ended auctions settle when someone opens the Junk Dealer.' : ''}</p><button class="link" onclick={load}>Refresh</button></div>
  {#if a}
    <div class="tool stack">
      <div class="spread"><h3>🤝 Trades ({a.trades.filter((t) => t.status === 'open').length} open)</h3><label class="small"><input type="checkbox" bind:checked={showDone} /> show the last 3 days</label></div>
      {#if trades.length === 0}<p class="small muted">No trades{showDone ? '' : ' open'}.</p>{/if}
      <ul class="list small">
        {#each trades as t (t.id)}
          <li class="spread">
            <span>
              <strong>{t.a_name}</strong> ⇄ <strong>{t.b_name}</strong>
              <span class="tag" class:good={t.status === 'done'}>{t.status}{t.status === 'open' && !t.b_joined ? ', not joined' : ''}{t.a_ok || t.b_ok ? `, ${t.a_ok && t.b_ok ? 'both' : 'one'} accepted` : ''}</span>
              <span class="muted">· {t.a_n} item(s) + {t.a_gold.toLocaleString()}g ⇄ {t.b_n} item(s) + {t.b_gold.toLocaleString()}g · {ago(t.updated_at)} ago</span>
              {#if t.item_names.length}<br /><span class="muted">{t.item_names.join(', ')}</span>{/if}
            </span>
            {#if t.status === 'open'}<button class="bad" disabled={game.busy} onclick={async () => await confirm(`Call off the trade between ${t.a_name} and ${t.b_name}?`) && act('admin_trade_cancel', { p_id: t.id }, 'Trade called off.')}>Call off</button>{/if}
          </li>
        {/each}
      </ul>
    </div>

    <div class="tool stack">
      <h3>📣 Call for help fights ({a.help.length})</h3>
      {#if a.help.length === 0}<p class="small muted">Nobody is calling for help.</p>{/if}
      <ul class="list small">
        {#each a.help as h (h.id)}
          <li>{h.called_by ?? '?'} vs <strong>{h.monster_name}</strong> lv {h.monster_level} at {zoneName(h.zone_id)} · {h.monster_hp.toLocaleString()}/{h.monster_max_hp.toLocaleString()} HP · turn {h.turn} · {h.heroes} hero(es)</li>
        {/each}
      </ul>
    </div>

    <div class="tool stack">
      <h3>⟳ Auto-Battle running ({a.auto.length})</h3>
      {#if a.auto.length === 0}<p class="small muted">Nobody is on Auto-Battle.</p>{/if}
      <ul class="list small">
        {#each a.auto as s (s.id)}
          <li><strong>{s.name}</strong> vs {s.monster_name} · {ago(s.started_at)} · {s.won}/{s.fights} won · +{s.xp.toLocaleString()} XP · +{s.gold.toLocaleString()}g · {s.items} drops</li>
        {/each}
      </ul>
    </div>

    <div class="tool stack">
      <div class="spread"><h3>🦝 Junk auctions with bids ({a.junk.length})</h3><button disabled={game.busy} onclick={() => act('admin_junk_settle', {}, 'Ended auctions settled.')}>Settle ended now</button></div>
      {#if a.junk.length === 0}<p class="small muted">No bids right now.</p>{/if}
      <ul class="list small">
        {#each a.junk as j (j.slot + j.ends_at)}
          <li>{j.qty > 1 ? `${j.qty}× ` : ''}<strong>{refName(j)}</strong> · {j.bid.toLocaleString()}g by {j.bidder ?? '?'} · {j.bids} bid(s) · {left(j.ends_at) ? `ends in ${Math.ceil(left(j.ends_at) / 60)}m` : 'ended, waiting to settle'}</li>
        {/each}
      </ul>
    </div>
  {/if}
</div>

<style>
  .list { list-style: none; margin: 0; padding: 0; }
  .list > li + li { margin-top: 0.35rem; padding-top: 0.35rem; border-top: 1px solid rgba(255, 255, 255, 0.05); }
  .tool { border: 1px solid var(--line); border-radius: 10px; padding: 0.75rem; }
  .tag { font-size: 0.75rem; border: 1px solid var(--line); border-radius: 6px; padding: 0 0.35rem; }
  label { display: inline-flex; gap: 0.35rem; align-items: center; }
</style>
