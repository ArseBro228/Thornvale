<script lang="ts">
  import { __t, plural } from '../lib/i18n/index.svelte';
  import { partyLine } from '../lib/logtext.svelte';
  // v0.16.7 Group Auto-Battle: my role and strategy, and the party's run (status, shares, last fight).
  import { game, groupAutoStop, serverNow, setGroupStyle } from '../lib/game.svelte';
  import { DEFAULT_GROUP_STYLE, GROUP_END, GROUP_ROLES, className, type GroupStyle } from '../lib/types';
  import { CROWD } from '../lib/bigparty';
  import Meter from './Meter.svelte';
  import OneLine from './OneLine.svelte';
  import { num } from '../lib/num';
  import { store } from '../lib/store';

  /** `brief`: only the run, not the role and strategy (the panel of a place; those stand under "Here now"). */
  let { brief = false }: { brief?: boolean } = $props();
  const me = $derived(game.me!);
  const auto = $derived(game.party?.auto ?? null);
  const run = $derived(auto?.run ?? null);
  const on = $derived(run?.status === 'active' && me.character.group_auto === run.id);
  const names = $derived(Object.fromEntries((game.party?.party?.members ?? []).map((m) => [m.id, m.name])));
  const leader = $derived(!!run && run.leader_id === me.character.id);

  let style = $state<GroupStyle>({ ...DEFAULT_GROUP_STYLE });
  let dirty = $state(false);
  let showStyle = $state(false);
  let showLog = $state(false);
  // v0.43.0: a run that is over is one line: what it brought me, and ✕ puts it away for good (the server keeps it for 15 minutes).
  let away = $state(Number(store.get('tv-group-run-off')) || 0);
  let showOver = $state(false);
  const over = $derived(!!run && run.status !== 'active');
  const gone = $derived(over && away === run?.id);
  const mine = $derived(run?.members.find((m) => m.id === me.character.id));
  function putAway() {
    showOver = false;
    if (!run) return;
    away = run.id;
    store.set('tv-group-run-off', String(run.id));
  }
  $effect.pre(() => {
    const s = auto?.style;
    if (s && !dirty) style = { ...DEFAULT_GROUP_STYLE, ...s };
  });
  async function save(patch: Partial<GroupStyle>) {
    style = { ...style, ...patch };
    dirty = true;
    await setGroupStyle(patch);
    dirty = false;
  }

  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 1000);
    return () => clearInterval(t);
  });
  const left = $derived(run && on ? Math.max(0, Math.ceil((new Date(run.next_at).getTime() - now) / 1000)) : 0);
  const role = (id: string) => GROUP_ROLES.find((r) => r.id === id) ?? GROUP_ROLES[0];
  const myRole = $derived(role(style.role));
</script>

{#if auto && !(brief && (gone || !run))}
  <div class="ga stack" class:brief>
    {#if run && over && !gone && !showOver}
      <OneLine tone={run.end_reason === 'defeat' ? 'bad' : 'good'} role="status" onclose={putAway}>
        <strong>Group run over</strong>{' '}<span class="muted">· {__t('{0} of {1} won', [run.won, run.fights])}{#if mine}{' '}· +{num(mine.xp)} XP · +{num(mine.gold)} gold{/if} · {run.monster_name}</span>
        {#snippet act()}<button class="more" onclick={() => (showOver = true)} aria-expanded="false" aria-label="Details" title="Details">▾</button>{/snippet}
      </OneLine>
    {:else if run && !gone}
      <div class="run" class:ended={run.status !== 'active'}>
        <div class="spread">
          <strong>{run.status === 'active' ? '⟳ Group Auto-Battle' : 'Group Auto-Battle is over'} · {run.monster_name}</strong>
          {#if on}<span class="tm" title={run.members.length > 6 ? __t('Groups of more than 6 fight on the server\'s own clock, up to a minute later') : undefined}>{left > 0 ? `next fight in ${left}s` : 'fighting…'}</span>{/if}
        </div>
        <p class="small muted">
          {run.won}/{run.fights} fights won{run.lost ? ` · ${run.lost} lost` : ''} · rest until everyone has {run.rest_at}% HP{run.keep_going ? ' · keeps going after a defeat' : ''}
          {#if run.status !== 'active'} · ended: {GROUP_END[run.end_reason ?? ''] ?? run.end_reason}{/if}
        </p>
        <div class="shares" class:many={run.members.length >= CROWD}>
          {#each run.members as m (m.id)}
            {@const r = role(m.role)}
            <div class="share" class:out={!m.active && run.status === 'active'}>
              <div class="spread small">
                <span class="nm"><span title={r.name}>{r.icon}</span> <strong>{m.name}</strong> <span class="muted">{className(m.class)} {m.level}</span></span>
                <span class="muted">{!m.active && run.status === 'active' ? GROUP_END[m.end_reason ?? ''] ?? 'out' : r.name}</span>
              </div>
              <Meter value={m.hp} max={m.max_hp} kind={m.id === me.character.id ? 'hp' : 'ally'} size={run.members.length >= CROWD ? 'xs' : 'md'} floaters={false} />
              <div class="small gain">+{m.xp.toLocaleString()} XP · +{m.gold.toLocaleString()} gold · {plural(m.items, 'drop', 'drops')}</div>
            </div>
          {/each}
        </div>
        <div class="row">
          {#if on}
            <button class="small" disabled={game.busy} onclick={groupAutoStop}>{leader ? '■ Stop for everyone' : '■ Leave the run'}</button>
          {/if}
          {#if run.last_log?.length}<button class="link small" onclick={() => (showLog = !showLog)}>{showLog ? 'hide last fight' : 'last fight'}</button>{/if}
          {#if over}<button class="small" onclick={putAway}>Put away</button>{/if}
        </div>
        {#if showLog && run.last_log}
          <div class="log small">
            {#each run.last_log as l, i (i)}<div class={l.w}>{partyLine(l, names, me.character.id)}</div>{/each}
          </div>
        {/if}
      </div>
    {/if}

    {#if !brief}
    <div class="spread">
      <span class="small">Your group role: <strong>{myRole.icon} {myRole.name}</strong></span>
      <button class="link small" onclick={() => (showStyle = !showStyle)}>{showStyle ? 'hide' : 'role and strategy'}</button>
    </div>
    {#if showStyle}
      <div class="roles">
        {#each GROUP_ROLES as r (r.id)}
          <button class="role" class:sel={style.role === r.id} onclick={() => save({ role: r.id })}>
            <strong>{r.icon} {r.name}</strong>
            <span class="small muted">{r.text}</span>
          </button>
        {/each}
      </div>
      {#if style.role === 'support'}
        <label>
          <span class="spread small"><span>Heal and shield when anyone is below</span><strong>{style.heal_ally_below}%</strong></span>
          <input type="range" min="10" max="95" step="5" value={style.heal_ally_below} onchange={(e) => save({ heal_ally_below: +e.currentTarget.value })} />
        </label>
      {/if}
      {#if style.role === 'tank'}
        <label>
          <span class="spread small"><span>Defend when an ally is below</span><strong>{style.guard_ally_below ? `${style.guard_ally_below}%` : 'heavy strikes only'}</strong></span>
          <input type="range" min="0" max="95" step="5" value={style.guard_ally_below} onchange={(e) => save({ guard_ally_below: +e.currentTarget.value })} />
        </label>
      {/if}
      <label>
        <span class="spread small"><span>Use my own bandage when my HP is below</span><strong>{style.bandage_below ? `${style.bandage_below}%` : __t('never')}</strong></span>
        <input type="range" min="0" max="90" step="5" value={style.bandage_below} onchange={(e) => save({ bandage_below: +e.currentTarget.value })} />
      </label>
      <label class="check small"><input type="checkbox" checked={style.potions} onchange={(e) => save({ potions: e.currentTarget.checked })} /> Drink mana potions from my belt when mana is low</label>
      <label class="check small"><input type="checkbox" checked={style.join} onchange={(e) => save({ join: e.currentTarget.checked })} /> Join when my party leader starts Group Auto-Battle</label>
      <p class="muted small">Changes count from the next fight. Everyone gets the same share whatever their role: XP, 75% of the gold and their own roll for drops, times 0.95 for each hero in the group. Past four heroes there is less to find on the monsters too.</p>
    {/if}
    {/if}
  </div>
{/if}

<style>
  .ga { gap: 0.45rem; border-top: 1px solid var(--line); padding-top: 0.5rem; }
  .ga.brief { border-top: 0; padding-top: 0; }
  .more { color: var(--accent); }
  .run { display: grid; gap: 0.35rem; padding: 0.5rem 0.6rem; border-radius: 10px; background: rgba(91, 125, 71, 0.12); border: 1px solid #5b7d47; }
  .run.ended { background: var(--panel-2); border-color: var(--line); }
  .run p { margin: 0; }
  .tm { font-size: max(0.78rem, var(--fs-min)); color: var(--accent); white-space: nowrap; }
  .shares { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(190px, 100%), 1fr)); gap: 0.4rem; }
  .shares.many { grid-template-columns: repeat(auto-fill, minmax(min(165px, 100%), 1fr)); gap: 0.3rem; max-height: 19rem; overflow-y: auto; }
  .share { min-width: 0; display: grid; gap: 0.2rem; padding: 0.35rem 0.5rem; border-radius: 8px; background: var(--panel-2); border: 1px solid var(--line); }
  .share.out { opacity: 0.55; }
  .nm { min-width: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .gain { color: var(--good); }
  .roles { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(170px, 100%), 1fr)); gap: 0.4rem; }
  .role { display: grid; gap: 0.15rem; text-align: left; padding: 0.45rem 0.55rem; height: auto; white-space: normal; }
  .role.sel { border-color: var(--accent); background: var(--chosen); }
  .log { max-height: 220px; overflow-y: auto; padding: 0.4rem 0.5rem; border-radius: 8px; background: var(--panel-2); border: 1px solid var(--line); display: grid; gap: 0.1rem; }
  .log .monster { color: #e0a0a0; }
  .log .info { color: var(--muted); }
  label { display: grid; gap: 0.15rem; }
  label.check { display: flex; gap: 0.4rem; align-items: center; }
  button.small { min-height: 32px; padding: 0.3rem 0.7rem; font-size: 0.85rem; }
</style>
