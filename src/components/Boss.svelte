<script lang="ts">
  import { onMount } from 'svelte';
  import BattleStage, { type Blow } from './BattleStage.svelte';
  import SkillBar, { type Tile } from './SkillBar.svelte';
  import Info from './Info.svelte';
  import KingsNight from './KingsNight.svelte';
  import LoadLine from './LoadLine.svelte';
  import Meter from './Meter.svelte';
  import { equippedSkills, game, liveMana, serverNow } from '../lib/game.svelte';
  import { king, KING_LEVEL, kingSays, loadKing, strikeKing, watchKing } from '../lib/king.svelte';
  import { figureOf, loadFigures } from '../lib/figures.svelte';
  import { outfit, wornOf } from '../lib/gearslots';
  import { heroUrl } from '../lib/stage';
  import { DMG_INFO, type DmgType } from '../lib/types';
  import { __t, fmtDur, plural } from '../lib/i18n/index.svelte';
  import { num } from '../lib/num';
  import SkillIcon from './SkillIcon.svelte';
  import SkillFacts from './SkillFacts.svelte';

  const COOLDOWN_MS = 30_000;
  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => { now = serverNow(); }, 500);
    return () => clearInterval(t);
  });
  const me = $derived(game.me!);
  // Only while this page is open does the game hear of the king.
  onMount(watchKing);
  const boss = $derived(king.now);
  const board = $derived(boss?.board ?? []);
  const last = $derived(me.character.last_boss_hit ? new Date(me.character.last_boss_hit).getTime() : 0);
  const wait = $derived(Math.max(0, Math.ceil((last + COOLDOWN_MS - now) / 1000)));
  const tooLow = $derived(me.character.level < KING_LEVEL);

  // v0.13.4: strike with an equipped skill. Each skill recovers on the king by its own clock.
  const skills = $derived(equippedSkills());
  const mana = $derived(liveMana(now));
  const skillWait = (id: string) => {
    const at = me.character.boss_cds?.[id];
    return at ? Math.max(0, Math.ceil((new Date(at).getTime() - now) / 1000)) : 0;
  };
  const clock = (s: number) => (s >= 60 ? `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}` : fmtDur(s));
  let listOpen = $state(false);

  // v0.39.5: every skill as a picture, as in any fight.
  const tiles = $derived<Tile[]>(skills.map((skill) => {
    const cd = skillWait(skill.id);
    return { skill, wait: cd, clock: cd > 0 ? clock(cd) : undefined, why: cd > 0 ? __t('ready in {0}', [clock(cd)]) : (skill.mana ?? 0) > mana ? __t('not enough mana') : wait > 0 ? __t('catch your breath') : '' };
  }));

  // ---- the scene: you before the throne, and beside you those who have hurt the king most ----
  const myFigure = $derived(heroUrl({ race: me.character.race, look: me.character.portrait }, outfit(wornOf(me.inventory))));
  const others = $derived(board.filter((b) => b.character_id !== me.character.id));
  const beside = $derived(others.slice(0, 3));
  $effect(() => void loadFigures(beside.map((b) => b.name)));
  let blow = $state.raw<Blow | null>(null);
  let n = 0;
  const tell = (b: Omit<Blow, 'n'>) => (blow = { n: ++n, ...b });
  /** What the last strike did and what the king answered: it stands on the button for as long as the hero catches their breath. */
  let said = $state<[string, string] | null>(null);
  async function strike(skill?: string) {
    const r = await strikeKing(skill);
    if (r) { tell({ foe: r.damage, crit: r.crit, hero: r.taken, heal: r.healed }); said = kingSays(r); }
  }
  // The blows of the others arrive as a new sum of damage on the board.
  let sums: Map<string, number> | null = null;
  let awakening = 0;
  onMount(() => { sums = null; });
  $effect(() => {
    const now = new Map(others.map((b) => [b.character_id, b.damage])), gen = boss?.generation ?? 0, was = awakening === gen ? sums : null;
    sums = now; awakening = gen;
    if (was) for (const [id, sum] of now) { const d = sum - (was.get(id) ?? 0); if (d > 0) tell({ foe: d, by: id }); }
  });
  const top = $derived(Math.max(1, board[0]?.damage ?? 1));
  const part = (d: number) => { const p = (100 * d) / Math.max(1, boss?.all ?? 0); return p > 0 && p < 1 ? '<1' : Math.round(p); };
</script>

<div class="boss">
  {#if !boss}<div class="panel"><LoadLine of="boss_now" again={loadKing} /></div>{:else}
    <KingsNight night={boss.night} past={boss.past} {now} />
    <div class="fight">
      <BattleStage scene="scene-briar-king" painted={70} {blow} hero={{ key: 'me', name: me.character.name, url: myFigure }} heroHp={0} foeHp={boss.hp} foeKey={`${boss.generation}`}
        friends={beside.map((b) => ({ key: b.character_id, name: b.name, url: figureOf(b.name) }))} more={Math.max(0, others.length - 3)} foe={{ key: 'king', name: __t('The {0}', [__t(boss.name)]), url: null }} />
      <div class="panel ctl">
        <div class="ttl">
          <h2>{__t('The {0}', [__t(boss.name)])}<Info>The heart of the thorns. Every hero in Thornvale strikes the same king. When he falls, everyone who drew blood shares the spoils. He wakes again with health for those who struck him lately.</Info></h2>
          <span class="small muted">Awakening #{boss.generation}</span>
        </div>
        <Meter value={boss.hp} max={boss.max_hp} kind="enemy" size="lg" label={__t(boss.name)} floaters={false} />
        {#if !tooLow && tiles.length}<SkillBar {tiles} busy={game.busy || wait > 0} keys={false} onuse={(sk) => void strike(sk.id)} />{/if}
        <button class="primary go" disabled={tooLow || wait > 0 || game.busy} onclick={() => void strike()}>
          {#if wait > 0 && !tooLow}<i class="rest" style:transform="scaleX({Math.min(1, (wait * 1000) / COOLDOWN_MS)})"></i>{/if}
          {#if said && wait > 0}<span class="said">{said[0]}{#if said[1]}{' '}<span class="nb2">{said[1]}</span>{/if}</span>{/if}
          <span class:small={!!said && wait > 0}>{tooLow ? 'Reach level 3 to fight' : wait > 0 ? `Catch your breath (${wait}s)` : 'Strike the king'}</span>
        </button>
        <p class="sr" role="status">{said ? said.join(' ') : ''}</p>
        {#if !tooLow}
          {#if skills.length === 0}
            <p class="small muted">Learn and equip skills on the Skills tab to use them here.</p>
          {:else}
            <div class="dropr">
              <button class="drop small" aria-expanded={listOpen} onclick={() => (listOpen = !listOpen)}>
                <span>What each skill does</span>
                <span class="caret muted" aria-hidden="true">{listOpen ? '▴' : '▾'}</span>
              </button><Info>A skill strike takes the place of your plain strike and uses the skill's own damage, hits and effects. Skills with no blow of their own (heals, shields, wards) add their effect to a plain strike. A stun stops the king's answer, Defend-style skills halve it and a shield soaks it up. Each skill recovers on its own clock (its cooldown × 30 s), and mana comes from your normal pool.</Info>
            </div>
            {#if listOpen}
              <ul class="skills">
                {#each skills as sk (sk.id)}
                  {@const cd = skillWait(sk.id)}
                  {@const dt = (sk.dmg_type ?? 'physical') as DmgType}
                  <li>
                    <SkillIcon skill={sk} size={34} dim={cd > 0} />
                    <div class="body">
                      <strong>{__t(sk.name)}{#if sk.kind !== 'support'}{' '}<span style="color:{DMG_INFO[dt].color}">{DMG_INFO[dt].icon}</span>{/if}</strong>
                      <span class="small muted">{sk.mana ? __t('{0} mana · ', [sk.mana]) : ''}{cd > 0 ? `ready in ${clock(cd)}` : `recovers ${clock(Math.max(1, sk.cooldown) * 30)}`}</span>
                      <SkillFacts skill={sk} compact />
                    </div>
                  </li>
                {/each}
              </ul>
            {/if}
          {/if}
        {/if}
      </div>
    </div>
    <div class="low">
      <section class="panel rank">
        <h4>What the King leaves<Info>When he falls, everybody who struck him since he woke is paid, wherever they are: gold and XP by their share of his wounds. In a King's Night a hero gets the piece that is certain only once.</Info></h4>
        <table>
          <thead><tr><td></td><th scope="col">Gold</th><th scope="col">XP</th></tr></thead>
          <tbody>
            {#if boss.mine}<tr class="now"><th scope="row">Your share now</th><td>{num(boss.mine.gold)}</td><td>{num(boss.mine.xp)}</td></tr>{/if}
            <tr><th scope="row">For a single strike</th><td>{num(boss.least[0])}</td><td>{num(boss.least[1])}</td></tr>
            <tr><th scope="row">For all his wounds</th><td>{num(boss.most[0])}</td><td>{num(boss.most[1])}</td></tr>
          </tbody>
        </table>
        <p class="small muted">One time in four a rare piece for your level comes with it, and always for whoever wounded him most.</p>
      </section>
      <section class="panel rank">
        <h4>Damage this awakening</h4>
        {#if board.length === 0}<p class="muted small">No one has struck yet. Be the first.</p>{/if}
        <ol>
          {#each board as b, i (b.character_id)}
            <li class:me={b.character_id === me.character.id}>
              <span class="no">{['🥇', '🥈', '🥉'][i] ?? i + 1}</span>
              <span class="who">{b.name} <span class="muted small">{plural(b.hits, 'hit', 'hits')}</span></span>
              <strong>{num(b.damage)}</strong><span class="muted small pc">{part(b.damage)}%</span>
              <i class="bar2" style:width="{(100 * b.damage) / top}%"></i>
            </li>
          {/each}
        </ol>
      </section>
    </div>
  {/if}
</div>

<style>
  .boss { display: grid; gap: 0.9rem; align-items: start; grid-template-columns: minmax(0, 1fr); container-type: inline-size; }
  .fight { min-width: 0; display: grid; gap: 0.6rem; grid-template-columns: minmax(0, 1fr); }
  .ctl { display: grid; gap: 0.6rem; grid-template-columns: minmax(0, 1fr); padding: 0.7rem 0.9rem; }
  .ttl { display: flex; flex-wrap: wrap; align-items: baseline; justify-content: space-between; gap: 0 0.8rem; }
  .fight :global(.stage) { --h: clamp(210px, 36vh, 430px); }
  h2, h4, p { margin: 0; }
  /* Always as high as the longest answer that stands on it, so that nothing below it moves. */
  .go { position: relative; overflow: hidden; width: 100%; min-height: 4.4rem; font-size: 1.05rem; display: grid; align-content: center; justify-items: center; gap: 0.15rem; line-height: 1.25; }
  .said { font-size: var(--fs-4, 1rem); }
  .nb2 { display: inline-block; }
  .sr { position: absolute; width: 1px; height: 1px; margin: 0; overflow: hidden; clip-path: inset(50%); }
  .go span { position: relative; }
  .go:disabled { opacity: 1; background: color-mix(in srgb, var(--accent) 28%, var(--panel)); color: var(--text); }
  .rest { position: absolute; inset: 0; background: rgba(0, 0, 0, 0.28); transform-origin: left; transition: transform 0.5s linear; will-change: transform; } /* see TurnClock */
  .dropr { display: flex; align-items: center; }
  .drop { flex: 1; display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; }
  .skills { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.6rem; }
  .skills li { display: flex; gap: 0.6rem; align-items: flex-start; }
  .body { flex: 1; min-width: 0; display: grid; gap: 0.1rem; }
  .low { display: grid; gap: var(--s-4); align-items: start; grid-template-columns: repeat(auto-fit, minmax(min(100%, 20rem), 1fr)); }
  .rank { padding: 0.7rem 0.9rem; }
  table { width: 100%; border-collapse: collapse; margin: var(--s-1) 0 var(--s-2); font-variant-numeric: tabular-nums; }
  td, th { padding: var(--s-1) 0; font-weight: 400; text-align: right; }
  thead th { padding: 0; font-size: var(--fs-2); color: var(--muted); }
  tbody th { text-align: left; color: var(--muted); }
  tbody tr { border-top: 1px solid var(--line); }
  .now th, .now td { color: var(--text); font-weight: 600; }
  ol { list-style: none; margin: 0.4rem 0 0; padding: 0; display: grid; gap: 0.35rem; }
  ol li { position: relative; display: grid; grid-template-columns: 1.6rem minmax(0, 1fr) auto 2.6rem; align-items: baseline; gap: 0.4rem; padding-bottom: 0.35rem; }
  .no { text-align: center; color: var(--muted); }
  .who { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .pc { text-align: right; }
  .bar2 { position: absolute; left: 0; bottom: 0; height: 3px; border-radius: 2px; background: color-mix(in srgb, var(--bad) 75%, transparent); }
  .me .who, .me strong { color: var(--accent); }
  .me .bar2 { background: var(--accent); }
  @media (max-width: 860px) { .fight :global(.stage) { --h: clamp(180px, 50vw, 330px); } }
</style>
