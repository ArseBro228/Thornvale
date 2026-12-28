<script lang="ts">
  import { __t, fmtDur } from '../lib/i18n/index.svelte';
  import Info from './Info.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game, partyAccept, partyDecline, partyInvite, partyKick, partyLeave } from '../lib/game.svelte';
  import { heldBy } from '../lib/held';
  import { lookAt } from '../lib/herolook.svelte';
  import { goTo, secondsTo } from '../lib/nextstep.svelte';
  import { PARTY_MAX, className } from '../lib/types';
  import { CROWD, PARTY, partyHp, partyShare } from '../lib/bigparty';
  import Meter from './Meter.svelte';
  import NavIcon from './NavIcon.svelte';
  import GroupAuto from './GroupAuto.svelte';

  // v0.34.0: with no party, no invitation and no run the panel draws nothing, unless it is the place to form one (`form`).
  // v0.40.3: `brief`: one line for an invitation, one for the party, which opens the rest (`onmore`). v0.42.1: on a PC too, and with a run of the
  // group under it: whole while it fights, one line once it is over.
  let { form = false, brief = false, onmore }: { form?: boolean; brief?: boolean; onmore?: () => void } = $props();

  const me = $derived(game.me!);
  const st = $derived(game.party);
  const party = $derived(st?.party ?? null);
  const leader = $derived(!!party && party.leader_id === me.character.id);
  const full = $derived(!!party && party.members.length >= PARTY_MAX);
  const n = $derived(party?.members.length ?? 1);
  /** v0.38.4: a big party is a dense list that scrolls. */
  const many = $derived(n >= CROWD);
  const zoneName = (id: string) => game.zones.find((z) => z.id === id)?.name ?? '???';
  let name = $state('');
  let open = $state(false);

  async function invite(e: SubmitEvent) {
    e.preventDefault();
    const n = name.trim();
    if (!n) return;
    if (await partyInvite(n)) name = '';
  }

  async function kick(m: { id: string; name: string }) {
    if (await confirm(`Remove ${m.name} from the party?`, { yes: 'Remove', danger: true })) void partyKick(m.id);
  }

  /** Where a hero of the party is, when not here (then it is ''). */
  function where(m: { location: string; action: string | null; auto: boolean }): string {
    if (m.location !== me.character.location) return zoneName(m.location);
    if (m.action === 'group') return __t('on group auto');
    if (m.action === 'fight') return __t('fighting');
    if (m.action === 'travel') return __t('travelling');
    if (m.action === 'sail') return __t('at sea');
    if (m.action === 'walk') return __t('in town');
    if (m.auto || m.action === 'hunt') return 'on auto-combat';
    return '';
  }
</script>

{#if st && brief}
  {#each st.invites as inv (inv.party_id)}
    <div class="invite one">
      <span class="grow small"><strong>{inv.from}</strong> invites you to their party ({inv.size}/{PARTY_MAX}).</span>
      <button class="primary" disabled={game.busy} onclick={() => partyAccept(inv.party_id)}>Join</button>
      <button disabled={game.busy} onclick={() => partyDecline(inv.party_id)} aria-label="No thanks" title="No thanks">✕</button>
    </div>
  {/each}
  {#if party}
    {@const others = party.members.filter((m) => m.id !== me.character.id)}
    {@const near = others.filter((m) => m.location === me.character.location).length}
    <button class="line" onclick={onmore}><NavIcon name="social" size={18} /><strong>Party ({party.members.length}/{PARTY_MAX})</strong><span class="small muted nms">{others.map((m) => m.name).join(', ')}</span><span class="small" class:good={near} class:muted={!near}>{near ? __t('{0} here', [near]) : __t('nobody here')}</span><span aria-hidden="true">›</span></button>
  {/if}
  {#if st.auto?.run}<GroupAuto brief />{/if}
{:else if st && (form || party || st.invites.length || st.auto?.run)}
  <div class="panel stack party" class:slim={!party && !open && !st.invites.length}>
    <div class="spread">
      <h3>Party{party ? ` (${party.members.length}/${PARTY_MAX})` : ''}{#if party}<Info>{#if leader}You lead. Press <strong>Fight together</strong> next to a monster: everyone in the party who is here and free joins.{:else}The leader starts party fights. Stay in the same place and keep free (no travel or auto-combat) to be pulled in.{/if} The monster gets +75% HP per extra hero and strikes twice a turn with 3 or more. Everyone gets full XP and 75% of the gold. <strong>Past four heroes</strong> every further one gives the monster +150% HP and harder blows, and takes 5% off everybody's XP, gold, materials and finds. {#if leader}<strong>👥⟳</strong> next to a regular monster starts Group Auto-Battle: the party keeps fighting it by itself, each hero in their own role.{/if}</Info>{/if}</h3>
      {#if !party && form}<button class="link small" onclick={() => (open = !open)}>{open ? 'Hide' : 'Form a party'}</button>{/if}
    </div>

    {#each st.invites as inv (inv.party_id)}
      <div class="invite">
        <span class="grow"><strong>{inv.from}</strong> invites you to their party ({inv.size}/{PARTY_MAX}).</span>
        <button class="primary" disabled={game.busy} onclick={() => partyAccept(inv.party_id)}>Join</button>
        <button disabled={game.busy} onclick={() => partyDecline(inv.party_id)}>No thanks</button>
      </div>
    {/each}

    {#if party}
      {#if n > PARTY.full}
        <p class="small muted">{__t('With {0} heroes in a fight each gets {1}% of the usual XP, gold and spoils, and a monster has {2} times its health.', [n, Math.round(partyShare(n) * 100), Math.round(partyHp(n))])}</p>
      {/if}
      <div class="members" class:many>
        {#each party.members as m (m.id)}
          {@const isMe = m.id === me.character.id}
          {@const w = where(m)}
          {@const away = m.location === me.character.location ? null : secondsTo({ zone: m.location })}
          <div class="member" class:me={isMe}>
            <div class="spread small">
              <span class="nm">
                {#if m.id === party.leader_id}<span class="crown" title="Party leader">♛</span>{/if}
                <button class="hname" title="See the hero" onclick={() => lookAt(m.name)}><strong>{m.name}</strong></button>
                {#if m.title}<em>{m.title}</em>{/if}
                <span class="muted">{className(m.class)} {m.level}</span>
                {#if game.online.includes(m.name)}<span class="dot" title="Online"></span>{/if}
              </span>
              {#if away !== null}<button class="link small where" disabled={game.busy || !!heldBy()} title="Take me there: {w}" onclick={() => goTo({ zone: m.location })}>{w} <NavIcon name="walk" size={15} /> {fmtDur(away)}</button>
              {:else}<span class="where" class:here={!w}>{w || __t('here')}</span>{/if}
            </div>
            <Meter value={m.hp} max={m.max_hp} kind={isMe ? 'hp' : 'ally'} size={many ? 'xs' : 'md'} floaters={false} />
            {#if leader && !isMe}
              <button class="link small kick" disabled={game.busy} onclick={() => kick(m)} title={many ? __t('Remove {0} from the party', [m.name]) : undefined} aria-label={many ? __t('Remove {0} from the party', [m.name]) : undefined}>{many ? '✕' : __t('remove')}</button>
            {/if}
          </div>
        {/each}
      </div>
      {#if party.invited.length}<p class="muted small">Invited: {party.invited.join(', ')}</p>{/if}
      <GroupAuto />
    {/if}

    {#if (party && leader && !full) || (!party && form && open)}
      <form class="row" onsubmit={invite}>
        <input placeholder="Hero name" bind:value={name} maxlength="24" aria-label="Hero name to invite" />
        <button disabled={game.busy || !name.trim()}>Invite</button>
      </form>
      {#if !party}<p class="muted small">Invite up to {PARTY_MAX - 1} other heroes by name to fight monsters together.</p>{/if}
    {/if}

    {#if party}
      <div class="row"><button class="small" disabled={game.busy} onclick={partyLeave}>Leave party</button></div>
    {:else if st.auto?.run}
      <GroupAuto />
    {/if}
  </div>
{/if}

<style>
  .party.slim { padding-top: 0.5rem; padding-bottom: 0.5rem; }
  .party.slim h3 { margin: 0; }
  .invite { display: flex; gap: 0.5rem; align-items: center; flex-wrap: wrap; padding: 0.5rem 0.6rem; border-radius: 8px; background: rgba(201, 161, 74, 0.1); border: 1px solid rgba(201, 161, 74, 0.35); }
  .grow { flex: 1; min-width: 12rem; }
  .invite.one { flex-wrap: nowrap; } .one .grow { min-width: 0; } .one button { flex: none; }
  .line { display: flex; align-items: center; gap: 0.5rem; width: 100%; min-height: var(--h-3); padding: 3px 0.65rem; border-left-width: 3px; background: var(--panel-2); text-align: left; }
  .line > * { flex: none; } .line .nms { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .members { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(200px, 100%), 1fr)); gap: 0.5rem; }
  .member { min-width: 0; position: relative; display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.3rem; padding: 0.5rem 0.6rem; border-radius: 10px; background: var(--panel-2); border: 1px solid var(--line); }
  .member.me { border-color: color-mix(in srgb, var(--accent) 55%, var(--line)); }
  .members.many { grid-template-columns: repeat(auto-fill, minmax(min(155px, 100%), 1fr)); gap: 0.3rem; max-height: 19rem; overflow-y: auto; }
  .many .member { padding: 0.3rem 0.45rem 0.4rem; border-radius: 8px; gap: 0.2rem; }
  .many .member .spread { gap: 0.3rem; }
  .many .member:has(.kick) { padding-right: 2.75rem; }
  .many .where { max-width: 5.5rem; overflow: hidden; text-overflow: ellipsis; }
  .many .kick { position: absolute; top: 0; right: 0; bottom: 0; width: 2.75rem; min-height: 0; padding: 0; text-align: center; text-decoration: none; }
  .nm { min-width: 0; flex: 1; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .crown { color: var(--accent); margin-right: 0.15rem; }
  .dot { display: inline-block; width: 7px; height: 7px; border-radius: 50%; background: var(--good); margin-left: 0.25rem; vertical-align: middle; }
  .where { font-size: max(0.72rem, var(--fs-min)); color: var(--muted); white-space: nowrap; }
  .where.here { color: var(--good); }
  button.where { display: inline-flex; align-items: center; gap: 0.25rem; min-height: 0; color: var(--accent); }
  .kick { justify-self: end; font-size: max(0.75rem, var(--fs-min)); }
  form input { flex: 1; min-width: 10rem; }
  button.small { min-height: 32px; padding: 0.3rem 0.7rem; font-size: 0.85rem; }
</style>
