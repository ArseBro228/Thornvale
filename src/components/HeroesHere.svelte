<script lang="ts">
  import Window from './Window.svelte';
  import Info from './Info.svelte';
  import Why from './Why.svelte';
  import { heldBy } from '../lib/held';
  import { addFriend, blockHero, isFriend } from '../lib/friends.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { guild } from '../lib/guild.svelte';
  import { lookAt } from '../lib/herolook.svelte';
  import { trade, tradeWith } from '../lib/trade.svelte';
  import { PARTY_MAX, className, type ClassId } from '../lib/types';
  import {
    KIND_TEXT, acceptChallenge, answerGuild, attack, attackBlock, cancelChallenge, challenge, declineChallenge, inviteGuild, inviteParty,
    rob, robBlock, social, watchNearby, type HeroHere,
  } from '../lib/social.svelte';
  import { sideOf } from '../lib/sides.svelte';
  import { __t, fmtDur } from '../lib/i18n/index.svelte';
  import { pvp, watchFight } from '../lib/pvp.svelte';
  import { showLadder } from '../lib/ladders.svelte';

  const me = $derived(game.me!);
  const d = $derived(social.data);
  const here = $derived(d?.here ?? []);
  const hereN = $derived(Math.max(d?.here_n ?? 0, here.length));
  const party = $derived(game.party?.party ?? null);
  const canParty = $derived(!party || (party.leader_id === me.character.id && party.members.length < PARTY_MAX));
  const myGuild = $derived(!!guild.mine?.guild);

  let picked = $state<string | null>(null);
  let stake = $state(0);
  let now = $state(serverNow());

  $effect(() => watchNearby());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 1000);
    return () => clearInterval(t);
  });

  const left = (iso: string, _t: number) => Math.max(0, Math.round((new Date(iso).getTime() - serverNow()) / 1000));
  const mmss = (s: number) => `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
  const busy = (h: HeroHere) => (h.action === 'pvp' ? 'in the ring' : h.action === 'fight' ? __t('fighting') : h.action === 'gather' ? __t('gathering') : h.action === 'sail' ? __t('sailing') : h.action === 'hunt' ? __t('hunting') : h.action === 'group' ? 'hunting in a group' : h.action === 'walk' ? __t('walking') : null);

  function pick(h: HeroHere) {
    picked = picked === h.id ? null : h.id;
    stake = 0;
  }
  /** v0.42.1: why no fight with this hero can begin right now: something of mine, or of theirs. An attack may also interrupt a hunt, a walk and gathering. */
  const notNow = (h: HeroHere, hit = false): string | null => {
    const mine = hit && !me.battle && ['hunt', 'gather', 'walk'].includes(me.character.action ?? '') ? null : heldBy();
    return mine ?? ((hit ? ['pvp', 'fight', 'group'].includes(h.action ?? '') : !!busy(h)) ? __t('{0} is busy right now.', [h.name]) : null);
  };
  const pv = $derived(d?.pvp ?? null);
  const meLite = $derived({ id: me.character.id, level: me.character.level, side: me.character.side ?? null });
  const myGuildId = $derived(guild.mine?.guild?.id ?? null);
  const AREA_TEXT = {
    none: '🕊 Safe place: nobody may fight here.',
    kingdom: '⚔ Kingdom lands: heroes of other sides may attack you, and you them.',
    open: '☠ Neutral lands: anyone may attack anyone here, even guildmates.',
  } as const;
  const safeLeft = $derived(pv?.safe_until ? left(pv.safe_until, now) : 0);
  async function hit(h: HeroHere) {
    if (await attack(h)) picked = null;
  }
  async function robIt(h: HeroHere) {
    if (await rob(h)) picked = null;
  }
  const villageHere = $derived(!!game.zones.find((z) => z.id === me.character.location)?.trade);
  const wantedLeft = $derived(pv?.wanted_until ? left(pv.wanted_until, now) : 0);
  const hhmm = (s: number) => fmtDur(s >= 3600 ? Math.floor(s / 60) * 60 : s);
  async function fight(h: HeroHere) {
    if (await challenge(h, Math.max(0, Math.floor(stake || 0)))) picked = null;
  }
</script>

{#if d}
  <div class="panel stack heroes">
    <div class="spread">
      <h3>Heroes <span class="muted small">({hereN.toLocaleString()})</span></h3>
      <span class="row">
        <button class="link small" onclick={() => showLadder('duels')} title="The best duellists of Thornvale">🏆 Duel ladder{d.rating != null ? ` · ${d.rating}` : ''}</button>
      </span>
    </div>

    {#if pv}
      <div class="pvpline small" class:safe={pv.area === 'none'} class:open={pv.area === 'open'}>
        <span>{AREA_TEXT[pv.area]}</span>
        <span class="muted">{pv.ranked ? 'Duels here are ranked.' : 'Duels here are friendly; ranked duels are fought in the capitals and Ashcross.'}</span>
        {#if safeLeft > 0}<span class="good">You are safe from attacks for {mmss(safeLeft)}.</span>{/if}
        {#if pv.bounty > 0}<span class="bad">A bounty of {pv.bounty.toLocaleString()} gold is on your head.</span>{/if}
        {#if wantedLeft > 0}<span class="bad">⚠ You are Wanted for robbery for {hhmm(wantedLeft)} more: anyone may attack you, and no city will let you in.</span>{/if}
      </div>
    {/if}

    {#each d.guild_invites as g (g.guild_id)}
      <div class="note">
        <span class="grow"><strong>{g.by}</strong> invites you to join <strong>{g.name}</strong> [{g.tag}].</span>
        <button class="primary" disabled={game.busy} onclick={() => answerGuild(g, true)}>Join</button>
        <button disabled={game.busy} onclick={() => answerGuild(g, false)}>No thanks</button>
      </div>
    {/each}

    {#each d.challenges as f (f.id)}
      {@const s = left(f.expires_at, now)}
      <div class="note duel">
        <span class="grow">
          ⚔ <strong>{KIND_TEXT[f.kind]}</strong>:
          {#if f.mine}you challenged <strong>{f.side_b}</strong>{:else}<strong>{f.side_a}</strong> challenge{f.side_a.includes(',') ? '' : 's'} {f.side_b.includes(',') ? 'your party' : 'you'}{/if}{#if f.stake && f.kind === '1v1'}, stake {f.stake.toLocaleString()} gold each{/if}.
          {#if f.stake && f.kind !== '1v1'}{f.mine ? f.target : f.challenger} and you stake {f.stake.toLocaleString()} gold each, the others fight for honour.{/if}
          <span class="muted small">{mmss(s)} left</span>
        </span>
        {#if f.mine}
          <button disabled={game.busy} onclick={() => cancelChallenge(f.id)}>Cancel</button>
        {:else}
          <button class="primary" disabled={game.busy || !!me.battle} onclick={() => acceptChallenge(f.id)}>Fight</button>
          <button disabled={game.busy} onclick={() => declineChallenge(f.id)}>Refuse</button>
        {/if}
      </div>
    {/each}

    {#each (d.live ?? []).filter((l) => !l.mine) as l (l.id)}
      <div class="note duel">
        <span class="grow">⚔ <strong>{l.side_a}</strong> and <strong>{l.side_b}</strong> are fighting here{l.stake ? ` for ${l.stake.toLocaleString()} gold each` : ''}. <span class="muted small">Round {l.round}</span></span>
        <button disabled={!!pvp.fight} onclick={() => watchFight(l.id)}>👁 Watch</button>
      </div>
    {/each}

      {#if !here.length}<p class="muted small">Nobody else is here right now.</p>{/if}
      <ul class="list">
        {#each here as h (h.id)}
          {@const b = busy(h)}
          <li>
            <button class="row" class:on={picked === h.id} onclick={() => pick(h)} aria-expanded={picked === h.id}>
              <span class="nm">
                {#if h.guild}<span class="tag" style:border-color={h.guild_color ?? undefined}>{h.guild}</span>{/if}
                <strong>{h.name}</strong>
                {#if h.title}<em class="small">{h.title}</em>{/if}
                <span class="muted small">{className(h.class as ClassId | null)} {h.level}</span>
                {#if sideOf(h.side)}{@const sd = sideOf(h.side)!}<span class="small" style:color={sd.color} title={sd.name}>{sd.crest} {sd.name}</span>{/if}
                {#if h.bounty}<span class="bad small" title="Beat them in the open world to claim it">💰 {h.bounty.toLocaleString()}</span>{/if}
                {#if h.wanted}<span class="bad small" title="Wanted for robbery: anyone may attack them, anywhere outside safe places">⚠ Wanted</span>{/if}
                {#if h.war}<span class="bad small" title="Your guilds are at war: you may fight anywhere outside the cities">⚔ At war</span>{/if}
                {#if h.loaded}<span class="small cargo" title="Hauling trade goods">🐂 caravan{h.escort ? ' · 🛡 escort' : ''}</span>{/if}
                {#if h.same_party}<span class="good small">your party</span>{:else if h.party}<span class="muted small">in a party</span>{/if}
              </span>
              <span class="muted small">{b ?? ''}{#if h.pvp_wins || h.pvp_losses}{' '}· {h.pvp_wins}W {h.pvp_losses}L{/if}</span>
            </button>
            {#if picked === h.id}
              <div class="acts">
                <button onclick={() => lookAt(h.name)}>👤 See the hero</button>
                {#if !h.same_party}
                  <Why text={h.party ? __t('They are in a party already.') : canParty ? null : party?.leader_id !== me.character.id ? __t('Only the leader of your party can invite.') : __t('Your party is full.')}>{#snippet children(by)}<button disabled={game.busy || !canParty || h.party} aria-describedby={by}
                    onclick={() => inviteParty(h)}>👥 Invite to party</button>{/snippet}</Why>
                {/if}
                <Why text={trade.current ? __t('Finish your open trade first.') : null}>{#snippet children(by)}<button disabled={game.busy || !!trade.current} aria-describedby={by} title="Swap items and gold; both of you confirm" onclick={() => tradeWith(h.id, h.name)}>🤝 Trade</button>{/snippet}</Why>
                {#if !isFriend(h.id)}
                  <button disabled={game.busy} onclick={() => addFriend(h.name)}>➕ Add friend</button>
                {/if}
                <button disabled={game.busy} title="Hide their chat and stop their invites, trades and challenges" onclick={() => blockHero(h.name)}>🚫 Block</button>
                {#if myGuild && d.can_invite_guild && !h.guild}
                  <button disabled={game.busy} onclick={() => inviteGuild(h)}>🛡 Invite to guild</button>
                {/if}
                {#if pv && pv.area !== 'none'}
                  {@const why = attackBlock(h, meLite, myGuildId, now)}
                  <div class="fight">
                    <button class="danger" disabled={game.busy || !!why || !!me.battle || (!!me.character.action && !['hunt', 'gather', 'walk'].includes(me.character.action)) || h.action === 'pvp' || h.action === 'fight' || h.action === 'group'}
                      title={why ?? 'Attack now: the fight starts at once'} onclick={() => hit(h)}>🗡 Attack</button><Info>An attack starts a live fight at once, 30 seconds a turn. Nobody is hurt for real, but the loser drops 5% of the gold they carry to the winner and is safe from attacks for 10 minutes.</Info>
                    {#if why}<span class="muted small">{why}.</span>{:else if notNow(h, true)}<span class="muted small">{notNow(h, true)}</span>{/if}
                  </div>
                  {#if !why && pv.area === 'open' && h.level <= me.character.level - pv.gank_gap}
                    <p class="bad small">{h.name} is far below you: you win no gold, and a bounty goes on your head.</p>
                  {/if}
                  {#if h.loaded}
                    {@const rwhy = robBlock(h, meLite, myGuildId, villageHere, now)}
                    <div class="fight">
                      <button class="danger" disabled={game.busy || !!rwhy || !!me.battle || (!!me.character.action && !['hunt', 'gather', 'walk'].includes(me.character.action)) || h.action === 'pvp' || h.action === 'fight' || h.action === 'group'}
                        title={rwhy ?? 'Fall on their caravan: win and you take a quarter of their trade goods'} onclick={() => robIt(h)}>💰 Rob caravan</button>
                      {#if rwhy}<span class="muted small">{rwhy}.</span>{:else if notNow(h, true)}<span class="muted small">{notNow(h, true)}</span>{/if}
                    </div>
                    <p class="small" class:bad={pv.area === 'kingdom'} class:muted={pv.area !== 'kingdom'}>
                      {pv.area === 'kingdom'
                        ? 'Robbery in the kingdom lands is a crime: you will be Wanted for 6 hours, a bounty goes on your head, and no city will let you in.'
                        : 'In the neutral lands robbery is no crime.'}
                      Win and you take a quarter of each trade good they carry{h.escort ? ' (an eighth: they ride with an escort)' : ''}.
                    </p>
                  {/if}
                {/if}
                <div class="fight">
                  <label class="small">Stake <input type="number" min="0" step="10" bind:value={stake} inputmode="numeric" /></label>
                  <Why text={notNow(h)}>{#snippet children(by)}<button class="primary" disabled={game.busy || !!me.battle || !!me.character.action || !!b} aria-describedby={by} onclick={() => fight(h)}>
                    ⚔ Challenge{!h.same_party && party && party.members.length > 1 ? ' with party' : ''}
                  </button>{/snippet}</Why>{#if h.same_party}<Info>Only the two of you fight, the rest of the party looks on. The fight is played live, turn by turn, 30 seconds a turn, with your skills and belt. Nobody is hurt for real: you leave with the health and mana you came with. If you put up a stake, the winner takes it all.</Info>{:else}<Info>Your side is you{party && party.members.length > 1 ? ' and your party members here' : ''}; theirs is {h.name}{h.party ? ' and their party members here' : ''}. The fight is played live, turn by turn, 30 seconds a turn, with your skills and belt. Nobody is hurt for real: you leave with the health and mana you came with. A stake is between you and {h.name}: you two put it up, and the one whose side wins takes it all. Party members fight for honour and pay nothing.</Info>{/if}
                </div>
              </div>
            {/if}
          </li>
        {/each}
      </ul>
      {#if hereN > here.length}<p class="muted small">{__t('and {0} more', [(hereN - here.length).toLocaleString()])}</p>{/if}
      {#if d.recent.length}
        <div class="recent small">
          <span class="muted">Your last fights:</span>
          {#each d.recent as f (f.id)}
            <button class="link small" onclick={() => (f.live ? watchFight(f.id) : (social.viewing = f))}>{f.side_a} vs {f.side_b}</button>
          {/each}
        </div>
      {/if}
  </div>
{/if}

{#if social.viewing}
  {@const f = social.viewing}
  {@const meSide = f.result?.find((r) => r.name === me.character.name)?.side}
  <Window title={f.winner === 'draw' ? 'A draw' : meSide ? (meSide === f.winner ? 'Victory!' : 'Defeat') : 'Fight'} onclose={() => (social.viewing = null)} width={520} z={23}>
      <p class="muted small">{KIND_TEXT[f.kind]} · {f.rounds} rounds{f.stake ? ` · stake ${f.stake.toLocaleString()} gold each` : ''}</p>
      {#if f.result}
        <div class="sides">
          {#each ['a', 'b'] as side (side)}
            <div class="side" class:won={f.winner === side}>
              {#each f.result.filter((r) => r.side === side) as r, ri (ri)}
                <div class="hp small">
                  <span>{r.name}</span>
                  <span class="muted">{Math.max(1, Math.round(r.hp))}/{r.max}</span>
                  <span class="meter"><span style:width="{Math.max(0, (100 * r.hp) / r.max)}%"></span></span>
                </div>
              {/each}
            </div>
          {/each}
        </div>
      {/if}
      <ol class="log small">
        {#each f.log as l, i (i)}<li>{l}</li>{/each}
      </ol>
  </Window>
{/if}

<style>
  .heroes h3 { margin: 0; }
  .note { display: flex; flex-wrap: wrap; align-items: center; gap: 0.4rem; padding: 0.45rem 0.55rem; border-radius: 8px; background: rgba(255, 255, 255, 0.04); }
  .note.duel { border-left: 3px solid #c0392b; }
  .list { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.2rem; }
  .row { width: 100%; display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; text-align: left;
    background: transparent; border: 1px solid transparent; padding: 0.4rem 0.5rem; border-radius: 8px; min-height: 40px; }
  .row:hover, .row.on { border-color: rgba(255, 255, 255, 0.12); background: rgba(255, 255, 255, 0.03); }
  .nm { display: flex; flex-wrap: wrap; align-items: baseline; gap: 0.35rem; min-width: 0; }
  .tag { font-size: max(0.7rem, var(--fs-min)); padding: 0 0.3rem; border: 1px solid #888; border-radius: 4px; }
  .acts { display: grid; gap: 0.4rem; padding: 0.4rem 0.5rem 0.6rem; }
  .acts > button { justify-self: start; }
  .fight { display: flex; flex-wrap: wrap; gap: 0.5rem; align-items: center; }
  .fight input { width: 6.5rem; margin-left: 0.3rem; }
  .acts p { margin: 0; }
  .danger { border-color: #a33; color: #ef5a5a; }
  .pvpline { display: flex; flex-wrap: wrap; gap: 0.2rem 0.6rem; padding: 0.35rem 0.55rem; border-radius: 8px; border-left: 3px solid #c0392b; background: rgba(192, 57, 43, 0.08); }
  .pvpline.safe { border-left-color: #4a9d5b; background: rgba(74, 157, 91, 0.08); }
  .pvpline.open { border-left-color: #8e44ad; background: rgba(142, 68, 173, 0.1); }
  .recent { display: flex; flex-wrap: wrap; gap: 0.3rem 0.6rem; align-items: baseline; }
  .sides { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.6rem; }
  .side { display: grid; gap: 0.3rem; padding: 0.4rem; border-radius: 8px; border: 1px solid rgba(255, 255, 255, 0.08); }
  .side.won { border-color: #c9a227; }
  .hp { display: grid; grid-template-columns: 1fr auto; gap: 0 0.4rem; }
  .meter { grid-column: 1 / -1; height: 5px; background: rgba(255, 255, 255, 0.08); border-radius: 3px; overflow: hidden; }
  .meter span { display: block; height: 100%; background: #b33; }
  .log { margin: 0; padding-left: 1.4rem; max-height: 45vh; overflow: auto; display: grid; gap: 0.1rem; }
  @media (max-width: 420px) { .sides { grid-template-columns: 1fr; } }
  .cargo { color: #e0c06a; }
</style>
