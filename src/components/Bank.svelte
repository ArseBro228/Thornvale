<script lang="ts">
  import RunBar from './RunBar.svelte';
  import LoadLine from './LoadLine.svelte';
  import Story from './Story.svelte';
  import Why from './Why.svelte';
  // v0.37.5: the bank, one with a door in every city: the account, the vault, deposits, loans.
  import { store } from '../lib/store';
  import { onMount } from 'svelte';
  import Info from './Info.svelte';
  import Fold from './Fold.svelte';
  import Stash from './Stash.svelte';
  import Tabs from './Tabs.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import { longTime, secsTo } from '../lib/homes.svelte';
  import { bank, bankDay, borrow, buyVault, closeDeposit, costAfter, dayIn, loadBank, openDeposit, putGold, rate, repay, storeVault, takeGold, takeVault, type BankDeposit } from '../lib/bank.svelte';

  onMount(() => { void loadBank(); });
  const me = $derived(game.me!);
  const st = $derived(bank.state);
  const purse = $derived(me.character.gold);
  /** What the hero can pay with here: the account first, then the purse. */
  const funds = $derived(purse + (st?.gold ?? 0));
  const busy = $derived(game.busy || !!me.character.action);
  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 1000); return () => clearInterval(t); });

  type View = 'gold' | 'vault' | 'deposits' | 'loan';
  const seen = store.get('tv-bank-view') as View | null;
  let view = $state<View>(seen && ['vault', 'deposits', 'loan'].includes(seen) ? seen : 'gold');
  function show(v: string) { view = v as View; store.set('tv-bank-view', v); }
  const n = (x: number) => x.toLocaleString();
  /** A number typed by the player: whole, not below 0, not above `max`. */
  const whole = (x: number | null, max: number) => Math.max(0, Math.min(Math.floor(Number(x) || 0), max));

  // ---- the account ----
  let amount = $state<number | null>(null);
  const moveIn = $derived(whole(amount, purse)), moveOut = $derived(whole(amount, st?.gold ?? 0));
  async function move(fn: (g: number | null) => Promise<number | null>, g: number | null) { if ((await fn(g)) !== null) amount = null; }

  // ---- the vault ----
  const vault = $derived(st?.vaults[(st?.vault ?? 0) - 1] ?? null);
  const nextVault = $derived(st?.vaults[st?.vault ?? 0] ?? null);
  const goodsUsed = $derived(Object.values(st?.goods ?? {}).reduce((a, b) => a + b, 0));
  async function buy() {
    if (nextVault && (await confirm(__t('Pay {0} gold for this vault: {1}? You pay once, it stays yours.', [n(nextVault.gold), nextVault.name])))) void buyVault(nextVault.grade);
  }

  // ---- deposits ----
  const terms = $derived((st?.terms ?? []).filter((t) => t.deposit !== null));
  let dDays = $state(7), dGold = $state<number | null>(null);
  const dTerm = $derived(terms.find((t) => t.days === dDays) ?? terms[0]);
  const locked = $derived((st?.deposits ?? []).reduce((a, d) => a + d.amount, 0));
  const dMax = $derived(Math.max(0, Math.min(funds, (st?.deposit_cap ?? 0) - locked)));
  const dPut = $derived(whole(dGold, dMax));
  const ready = $derived((st?.deposits ?? []).filter((d) => secsTo(d.until, now) === 0));
  async function lock() { if ((await openDeposit(dPut, dTerm.days)) !== null) dGold = null; }
  async function unlock(d: BankDeposit) {
    if (secsTo(d.until, now) > 0 && !(await confirm(__t('Take {0} gold out now? You lose the interest: {1} gold.', [n(d.amount), n(Math.floor(d.amount * d.rate))])))) return;
    void closeDeposit(d.id);
  }

  // ---- loans ----
  const loan = $derived(st?.loan ?? null);
  const loanTerms = $derived((st?.terms ?? []).filter((t) => t.loan !== null));
  let lDays = $state(7), lGold = $state<number | null>(null), back = $state<number | null>(null);
  const lTerm = $derived(loanTerms.find((t) => t.days === lDays) ?? loanTerms[0]);
  const credit = $derived(st?.credits[st?.credit ?? 0] ?? null);
  const nextCredit = $derived(st?.credits[(st?.credit ?? 0) + 1] ?? null);
  const limit = $derived((credit?.limit ?? 0) + (st?.house ?? 0));
  const lTake = $derived(whole(lGold, limit));
  const dueLeft = $derived(loan ? secsTo(loan.due, now) : 0);
  const dueSum = $derived(loan ? costAfter(loan.amount, loan, loan.days) - loan.paid : 0);
  const pay = $derived(whole(back, Math.min(loan?.owed ?? 0, funds)));
  async function lend() {
    const t = { days: lTerm.days, rate: lTerm.loan! };
    const text = __t('Borrow {0} gold for {1}? You pay back {2} by {3}.', [n(lTake), plural(t.days, 'day', 'days'), n(costAfter(lTake, t, t.days)), bankDay(dayIn(t.days))]);
    if (await confirm(lTake > (credit?.limit ?? 0) ? `${text} ${__t('Your houses stand behind this loan: you cannot sell them until it is paid.')}` : text)) { if ((await borrow(lTake, t.days)) !== null) lGold = null; }
  }
  async function payBack(g: number | null) { if ((await repay(g)) !== null) back = null; }
</script>

{#snippet coins(x: number, big = false)}<span class="coins" class:big><i aria-hidden="true"></i>{n(x)}</span>{/snippet}

{#snippet door(bolts: number)}
  <svg class="door" viewBox="0 0 64 64" width="84" height="84" aria-hidden="true">
    <rect x="3" y="3" width="58" height="58" rx="7" /><circle cx="32" cy="32" r="22" /><circle cx="32" cy="32" r="17.500" class="in" />
    {#each Array(5) as _, i (i)}{@const a = (i / 5) * Math.PI * 2 - Math.PI / 2}<circle cx={32 + Math.cos(a) * 19.8} cy={32 + Math.sin(a) * 19.8} r="1.700" class="bolt" class:lit={i < bolts} />{/each}
    <path d="M32 21v22M21 32h22M24.200 24.200l15.600 15.600M39.800 24.200L24.200 39.800" class="wheel" /><circle cx="32" cy="32" r="4" class="hub" />
  </svg>
{/snippet}

<div class="bank stack">
{#if !st}
  <div class="panel"><LoadLine of="bank_state" again={loadBank}>Wilmot counts to the end first…</LoadLine></div>
{:else}
  <div class="panel stack">
    <div class="sums">
      <div class="sum main"><span class="small muted">In your account</span>{@render coins(st.gold, true)}</div>
      <div class="sum"><span class="small muted">On you</span>{@render coins(purse)}</div>
      {#if locked}<div class="sum"><span class="small muted">In deposits</span>{@render coins(locked)}</div>{/if}
      {#if loan}<div class="sum" class:late={loan.late}><span class="small muted">{loan.late ? __t('Overdue debt') : __t('Loan to pay back')}</span>{@render coins(loan.owed)}</div>{/if}
    </div>
    <Tabs label="Bank" value={view} onpick={show} tabs={[
      { id: 'gold', label: __t('Your gold') },
      { id: 'vault', label: __t('Vault'), count: vault && (st.items.length >= vault.items || goodsUsed >= vault.goods) ? __t('full') : undefined, full: true },
      { id: 'deposits', label: __t('Deposits'), dot: ready.length > 0 },
      { id: 'loan', label: __t('Loans'), dot: !!loan && (loan.late || dueLeft < 86400) }]} />

    {#if view === 'gold'}
      <p class="small note">Gold in the account is safe. A monster that beats you takes 10% of the gold you carry, another hero 5%. You can take it out in every city, for free.</p>
      <div class="till">
        <label class="gold"><i aria-hidden="true"></i><input type="number" min="1" inputmode="numeric" placeholder="how much" aria-label="How much gold" bind:value={amount} /></label>
        <button class="primary" disabled={busy || moveIn < 1} onclick={() => void move(putGold, moveIn)}>Put in</button>
        <button disabled={busy || moveOut < 1} onclick={() => void move(takeGold, moveOut)}>Take gold out</button>
        <button disabled={busy || purse < 1} onclick={() => void move(putGold, null)}>Put all in ({n(purse)})</button>
        <button disabled={busy || st.gold < 1} onclick={() => void move(takeGold, null)}>Take all out ({n(st.gold)})</button>
      </div>
      <Story>“I count it twice when it comes in, and twice when it goes out.”</Story>
    {:else if view === 'vault'}
      {#if vault}
        <Stash kind="vault" items={st.items} goods={st.goods} space={vault} store={storeVault} take={takeVault} />
      {:else}
        <p class="small note">A vault keeps items and materials, and you can open it in every city. It is smaller than a chest at home and costs more, but it is always near. Trade goods for the markets stay outside.</p>
      {/if}
      {#if nextVault}
        <div class="offer">
          {@render door(nextVault.grade)}
          <div class="txt">
            <strong class="name">{nextVault.name}</strong>
            <span class="small">{#if vault}Items: {vault.items} → {nextVault.items}. Materials: {n(vault.goods)} → {n(nextVault.goods)}.{:else}{nextVault.items} items and {n(nextVault.goods)} materials.{/if}</span>
            <Why text={funds < nextVault.gold ? __t('You have {0}.', [n(funds)]) : null}>{#snippet children(by)}<button class:primary={!vault} disabled={busy || funds < nextVault.gold} aria-describedby={by} onclick={buy}>Buy for {n(nextVault.gold)} gold</button>{/snippet}</Why>
          </div>
        </div>
      {:else}<p class="small good">The bank has no bigger vault than yours.</p>{/if}
      <Fold id="bank-vaults" plain title="All vaults">
        <table class="small"><thead><tr><th>Vault</th><th>Price, once</th><th>Items</th><th>Materials</th></tr></thead>
          <tbody>{#each st.vaults as v (v.grade)}<tr class:mine={v.grade === st.vault}><td>{v.name}{#if v.grade === st.vault}{' '}<span class="good">yours</span>{/if}</td><td>{n(v.gold)}</td><td>{v.items}</td><td>{n(v.goods)}</td></tr>{/each}</tbody></table>
      </Fold>
    {:else if view === 'deposits'}
      <p class="small note">You lock gold away for a time and get more back. If you need it earlier, you get it without the interest.</p>
      {#each st.deposits as d (d.id)}
        {@const left = secsTo(d.until, now)}
        <div class="paper" class:done={left === 0}>
          <div class="txt"><strong>{n(d.amount)} gold</strong> <span class="good">+{n(Math.floor(d.amount * d.rate))}</span>
            <div class="small muted">{left > 0 ? __t('{0} left, until {1}', [longTime(left), bankDay(d.until, true)]) : __t('The time is over: collect your gold.')}</div>
            {#if left > 0}<RunBar from={Date.parse(d.until) - d.days * 86400e3} to={Date.parse(d.until)} />{/if}
          </div>
          <button class="small" class:primary={left === 0} disabled={busy} onclick={() => void unlock(d)}>{left === 0 ? __t('Collect') : __t('Take out early')}</button>
        </div>
      {/each}
      <div class="offer col">
        <div class="terms" role="group" aria-label="How long">
          {#each terms as t (t.days)}<button class="term" class:on={dTerm.days === t.days} aria-pressed={dTerm.days === t.days} onclick={() => (dDays = t.days)}><span>{plural(t.days, 'day', 'days')}</span><strong class="good">+{rate(t.deposit!)}</strong></button>{/each}
        </div>
        <div class="row act">
          <label class="gold"><i aria-hidden="true"></i><input type="number" min="100" max={dMax} inputmode="numeric" placeholder="how much" aria-label="How much gold" bind:value={dGold} /></label>
          <button disabled={busy || dMax < 100} onclick={() => (dGold = dMax)}>As much as I can</button>
          <button class="primary" disabled={busy || dPut < 100 || st.deposits.length >= st.deposit_max} onclick={lock}>Lock away</button>
        </div>
        <p class="small note">{#if dPut >= 100}{dGold! > dMax ? __t('You can lock away {0} at most.', [n(dMax)]) + ' ' : ''}{__t('You get {0} gold back on {1}.', [n(dPut + Math.floor(dPut * dTerm.deposit!)), bankDay(dayIn(dTerm.days))])}{:else}At least 100 gold. It is taken from your account first, then from the gold on you.{/if}</p>
        <p class="small muted note">Your deposits: {n(locked)} of {n(st.deposit_cap)} gold at your level.</p>
      </div>
    {:else if loan}
      {#if loan.late}
        <p class="small bad note">This loan is overdue. The bank keeps {rate(st.rules.keep)} of all gold you get until the debt is paid. The debt does not grow any more, and the bank never takes items or houses.</p>
      {:else}
        <div class="paper" class:warn={dueLeft < 86400}>
          <div class="txt"><strong>{n(loan.amount)} gold for {plural(loan.days, 'day', 'days')}</strong> <span class="muted small">{rate(loan.rate)}</span>
            <div class="small" class:bad={dueLeft < 86400}>{__t('{0} left, until {1}', [longTime(dueLeft), bankDay(loan.due, true)])}</div>
            <RunBar from={Date.parse(loan.due) - loan.days * 86400e3} to={Date.parse(loan.due)} />
            <div class="small muted">Paid back now: {n(loan.owed)}. On the last day: {n(dueSum)}.{loan.paid ? ` ${__t('You have paid {0} already.', [n(loan.paid)])}` : ''}</div>
          </div>
        </div>
      {/if}
      <div class="row act">
        <label class="gold"><i aria-hidden="true"></i><input type="number" min="1" inputmode="numeric" placeholder="how much" aria-label="How much gold" bind:value={back} /></label>
        <button disabled={busy || pay < 1} onclick={() => void payBack(pay)}>Pay a part</button>
        {#if funds >= loan.owed}<button class="primary" disabled={busy} onclick={() => void payBack(null)}>Pay all ({n(loan.owed)})</button>
        {:else}<button class="primary" disabled={busy || funds < 1} onclick={() => void payBack(funds)}>Pay all I have ({n(funds)})</button>{/if}
      </div>
      <p class="small muted note">The gold is taken from your account first, then from the gold on you. {loan.late ? '' : __t('On the last day the bank takes it from your account by itself.')} {loan.backed ? __t('Your houses stand behind this loan: you cannot sell them until it is paid.') : ''}</p>
    {:else if me.character.level < st.rules.level}
      <p class="small note">The bank lends gold to heroes from level {st.rules.level}.</p>
      <Story>“Come back when you are taller. I mean it kindly.”</Story>
    {:else}
      <p class="small note">{st.house ? __t('You can borrow up to {0} gold, {1} of it because of your houses.', [n(limit), n(st.house)]) : __t('You can borrow up to {0} gold.', [n(limit)])} <Info><p>The gold comes into your account. If you pay back early, you pay interest only for the days you used; a day begun is a day.</p><p>With more than {n(credit?.limit ?? 0)} gold your houses stand behind the loan, and you cannot sell them until it is paid.</p></Info></p>
      <div class="offer col">
        <div class="terms" role="group" aria-label="How long">
          {#each loanTerms as t (t.days)}<button class="term" class:on={lTerm.days === t.days} aria-pressed={lTerm.days === t.days} onclick={() => (lDays = t.days)}><span>{plural(t.days, 'day', 'days')}</span><strong>{rate(t.loan!)}</strong></button>{/each}
        </div>
        <div class="row act">
          <label class="gold"><i aria-hidden="true"></i><input type="number" min="100" max={limit} inputmode="numeric" placeholder="how much" aria-label="How much gold" bind:value={lGold} /></label>
          <button disabled={busy} onclick={() => (lGold = limit)}>As much as I can</button>
          <button class="primary" disabled={busy || lTake < 100} onclick={lend}>Borrow</button>
        </div>
        <p class="small note">{#if lTake >= 100}{__t('You pay back {0} gold by {1}, less if you pay early.', [n(costAfter(lTake, { days: lTerm.days, rate: lTerm.loan! }, lTerm.days)), bankDay(dayIn(lTerm.days))])}{:else}At least 100 gold.{/if}</p>
      </div>
    {/if}
    {#if view === 'loan'}
      <Fold id="bank-credit" plain title="Your credit" note={credit?.name ?? ''}>
        {#if nextCredit}<p class="small note">{__t('Next: {0}. Pay back in time a loan of at least half of your limit that you kept for {1} or longer.', [nextCredit.name, plural(st.rules.days, 'day', 'days')])}</p>{/if}
        <table class="small"><thead><tr><th>The bank calls you</th><th>Loans up to, at your level</th></tr></thead>
          <tbody>{#each st.credits as k (k.credit)}<tr class:mine={k.credit === st.credit}><td>{k.name}{#if k.credit === st.credit}{' '}<span class="good">you</span>{/if}</td><td>{n(k.limit)}</td></tr>{/each}</tbody></table>
      </Fold>
      <Fold id="bank-late" plain title="If you do not pay in time">
        <ul class="small gets"><li>The bank takes what is in your account.</li><li>If that is not enough, {rate(st.rules.fee)} is added once. After that the debt does not grow.</li><li>The bank keeps {rate(st.rules.keep)} of all gold you get until the debt is paid.</li><li>Your credit falls by one step.</li><li>The bank never takes items or houses.</li></ul>
      </Fold>
    {/if}
  </div>
{/if}
</div>

<style>
  .bank { container-type: inline-size; min-width: 0; }
  .sums { display: grid; grid-template-columns: repeat(auto-fit, minmax(8.5rem, 1fr)); gap: 0.4rem; }
  .sum { display: flex; flex-direction: column; justify-content: center; gap: 0.1rem; padding: 0.45rem 0.7rem; border: 1px solid var(--line); border-radius: 10px; background: var(--panel-2); min-width: 0; }
  .sum.main { border-color: color-mix(in srgb, var(--accent) 45%, var(--line)); }
  .sum.late { border-color: var(--bad); }
  .coins { display: inline-flex; align-items: center; gap: 0.35rem; font-weight: 600; font-variant-numeric: tabular-nums; }
  .coins.big { font-size: 1.3rem; color: var(--accent); }
  .coins i, .gold i { flex: none; width: 0.8em; height: 0.8em; border-radius: 50%; background: radial-gradient(circle at 35% 30%, #ffe7a8, #d8a23c 60%, #8a5f1c); }
  .note { margin-bottom: 0; }
  .offer .note { margin-top: 0; }
  .act { gap: 0.4rem; flex-wrap: wrap; align-items: center; }
  .act button { flex: 1 1 auto; }
  .till { display: grid; grid-template-columns: 1fr 1fr; gap: 0.4rem; }
  .till .gold { grid-column: 1 / -1; }
  @container (min-width: 600px) { .till { grid-template-columns: minmax(0, 1.4fr) repeat(2, minmax(0, 1fr)); } .till .gold { grid-column: 1; grid-row: 1 / 3; align-self: start; } }
  .gold { display: flex; align-items: center; gap: 0.4rem; flex: 2 1 9rem; min-width: 0; }
  .gold input { flex: 1; min-width: 0; width: 100%; }
  .offer { display: flex; gap: 0.9rem; align-items: center; padding: 0.7rem 0.8rem; border: 1px solid color-mix(in srgb, var(--accent) 40%, var(--line)); border-radius: 12px; background: var(--panel-2); }
  .offer.col { flex-direction: column; align-items: stretch; gap: 0.6rem; }
  .txt { flex: 1; min-width: 0; }
  .offer .txt { display: flex; flex-direction: column; gap: 0.35rem; }
  .name { font-size: 1.1rem; }
  .terms { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.4rem; }
  .term { display: flex; flex-direction: column; align-items: center; gap: 0.05rem; line-height: 1.25; padding: 0.4rem 0.3rem; border-radius: 10px; min-width: 0; }
  .term.on { border-color: var(--accent); background: var(--chosen); }
  .paper { display: flex; gap: 0.7rem; align-items: center; padding: 0.5rem 0.7rem; border: 1px solid var(--line); border-radius: 10px; }
  .paper.done { border-color: var(--good); }
  .paper.warn { border-color: var(--bad); }
  .paper :global(.bar) { margin: 0.3rem 0; }
  .gets { margin: 0; padding-left: 1.1rem; display: grid; gap: 0.2rem; }
  table { width: 100%; border-collapse: collapse; font-variant-numeric: tabular-nums; }
  th, td { text-align: right; padding: 0.25rem 0.4rem; border-bottom: 1px solid var(--line); }
  th:first-child, td:first-child { text-align: left; }
  tr.mine td { background: color-mix(in srgb, var(--good) 10%, transparent); }
  .door { flex: none; fill: none; stroke: #b9a27a; stroke-width: 1.4; stroke-linecap: round; }
  .door rect { fill: #221d18; stroke: #6d5a3e; } .door circle { fill: #3a332b; } .door .in { fill: #2b2620; stroke: #6d5a3e; }
  .door .bolt { fill: #4b4238; stroke: none; } .door .bolt.lit { fill: #e0b35a; }
  .door .wheel { stroke: #e0b35a; stroke-width: 1.8; } .door .hub { fill: #e0b35a; stroke: #221d18; }
</style>
