<script lang="ts">
  // v0.16.7: the leader's start window for Group Auto-Battle.
  import Window from './Window.svelte';
  import Info from './Info.svelte';
  import Why from './Why.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { game, groupAutoStart } from '../lib/game.svelte';
  import { autoKills, GROUP_ROLES, OFFLINE_HOURS, type Monster } from '../lib/types';

  let { monster, onclose }: { monster: Monster; onclose: () => void } = $props();
  const me = $derived(game.me!);
  const c = $derived(me.character);
  const kills = $derived(me.records[monster.id]?.kills ?? 0);
  const needKills = $derived(autoKills(monster, game.zones));
  const unlocked = $derived(kills >= needKills);
  const zone = $derived(game.zones.find((z) => z.id === monster.zone_id));
  const members = $derived(game.party?.party?.members ?? []);
  /** v0.43.0: why this hero does not come along, in a word or two (null: they do). */
  const stays = (m: (typeof members)[number]): string | null =>
    m.id === c.id ? null : m.location !== c.location ? __t('elsewhere') : m.action || m.auto ? __t('busy') : m.hp <= 0 ? __t('down')
      : m.level < (zone?.min_level ?? 1) ? __t('level {0} needed', [zone?.min_level ?? 1]) : null;
  const ready = $derived(members.filter((m) => !stays(m)));
  const myRole = $derived(GROUP_ROLES.find((r) => r.id === (game.party?.auto?.style.role ?? 'damage'))!);
  let rest_at = $state(60);
  let keep_going = $state(false);

  async function start() {
    if (await groupAutoStart(monster.id, { rest_at, keep_going })) onclose();
  }
</script>

<Window title="Group Auto-Battle: {monster.name}" {onclose} width={520} z={23}>
  {#snippet info()}<Info><p>Your party fights this monster together again and again, by the party fight rules (+75% monster HP per extra hero, +150% for each past the fourth, a second strike from 3 heroes and more from 6). A bigger group draws a bigger pack: one more monster comes for every hero past the first. Each hero follows their own group role and strategy, set in the Party panel. It keeps going with everyone offline, until you stop it, fewer than two are left, the group is beaten, or nobody has opened the game for {OFFLINE_HOURS} hours.</p><p>Everyone gets their own roll for drops, XP and 75% of the gold, times the group's farming efficiency: 0.95 for each hero in the group ({Math.round(Math.pow(0.95, Math.max(2, ready.length)) * 100)}% with {Math.max(2, ready.length)} heroes). The same efficiency lowers the chance of a drop. Past four heroes each finds fewer materials too: 5% less for every further hero. Each member sees their own share in the Party panel and in their Auto-Battle summaries.</p></Info>{/snippet}
    {#if !unlocked}
      <p class="small">You, the leader, need {needKills} wins against the {monster.name} first ({kills} so far).</p>
    {/if}
    <div class="who small">
      {#each members as m (m.id)}
        {@const why = stays(m)}
        <span class="chip" class:no={!!why}>{why ? '✕' : '✓'} {m.name}{m.id === c.id ? ` (${myRole.name})` : ''}{#if why}{' '}<span class="muted">· {why}</span>{/if}</span>
      {/each}
    </div>
    <p class="muted small">✓ comes along, unless they have switched joining off. ✕ stays behind.</p>
    <label>
      <span class="spread"><span>Rest between fights until everyone has at least</span><strong>{rest_at}%</strong></span>
      <input type="range" min="10" max="100" step="5" bind:value={rest_at} />
    </label>
    <label class="check">
      <input type="checkbox" bind:checked={keep_going} />
      Keep going after a defeat (everyone who falls loses 10% of their gold each time)
    </label>
  {#snippet foot()}
      <Why text={!unlocked ? null : ready.length < 2 ? __t('It takes two heroes at least: call one of your party here.') : null}>{#snippet children(by)}
        <button class="primary" disabled={game.busy || !unlocked || ready.length < 2} aria-describedby={by} onclick={start}>⟳ Start with {ready.length} heroes</button>{/snippet}</Why>
      <button onclick={onclose}>Cancel</button>
  {/snippet}
</Window>

<style>
  .who { display: flex; flex-wrap: wrap; gap: 0.35rem; }
  .chip { padding: 0.15rem 0.5rem; border-radius: 999px; border: 1px solid #5b7d47; color: #b8e0a0; }
  .chip.no { border-color: var(--line); color: var(--muted); }
  label { display: grid; gap: 0.2rem; }
  label.check { display: flex; gap: 0.5rem; align-items: center; }
</style>
