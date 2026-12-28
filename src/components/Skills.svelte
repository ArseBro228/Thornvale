<script lang="ts">
  import { num } from '../lib/num';
  import { store } from '../lib/store';
  import HScroll from './HScroll.svelte';
  import Info from './Info.svelte';
  import SkillFacts from './SkillFacts.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import SkillIcon from './SkillIcon.svelte';
  import { effSkill, equipSkill, game, learnSkill, setSkillSigils, skillOpen, wandererOpen } from '../lib/game.svelte';
  import { DMG_INFO, className, type Skill, roleEffects, WEB_TAGS, tagName, perkFx, sigilFits, socketLevel, treeBonusFor, SIGIL_BRANDS } from '../lib/types';
  import SpecChooser from './SpecChooser.svelte';
  import ComboTag from './ComboTag.svelte';
  import AnswerPick from './AnswerPick.svelte';
  import EchoBook from './EchoBook.svelte';
  import MixBook from './MixBook.svelte';
  import OathBook from './OathBook.svelte';
  import DeckBook from './DeckBook.svelte';
  import Desk from './Desk.svelte';
  import { isBlank, isInk } from '../lib/verses';
  import { echoGreatSlots, echoSlots, isEcho, isGreat, plainEcho } from '../lib/echoes';

  let { echoes = false }: { /** v0.35.0: the Echo book of a Mimic instead of the skills */ echoes?: boolean } = $props();

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const learned = $derived(me.my_skills ?? {});
  const slots = $derived(me.skill_slots ?? 0);
  // v0.35.0: Echoes have slots of their own (EchoBook.svelte).
  const usedSlots = $derived(game.skills.filter((s) => learned[s.id] && skillOpen(s) && s.scope !== 'echo').length);
  const wornEchoes = $derived(game.skills.filter((s) => isEcho(s) && learned[s.id] === true && skillOpen(s)).sort((a, b) => Number(isGreat(a)) - Number(isGreat(b)) || a.sort - b.sort));
  const freeEcho = $derived.by(() => {
    const worn = wornEchoes.filter((s) => !isGreat(s)).length, spare = (great: boolean) => game.skills.some((s) => isEcho(s) && isGreat(s) === great && learned[s.id] === false && c.level >= s.min_level);
    return (worn < echoSlots(c.level) && spare(false)) || (wornEchoes.length === worn && echoGreatSlots(c.level) > 0 && spare(true));
  });
  const toBook = () => { game.perksView = 'echoes'; };
  const tomes = $derived(me.inventory.filter((i) => i.item.slot === 'tome' && !i.equipped).length);
  const sub = $derived(game.subclasses.find((s) => s.id === c.subclass));
  const sub2 = $derived(game.subclasses.find((s) => s.id === c.subclass2));
  const secondAt = $derived(me.second_spec_level ?? 25);
  // v0.13.8: class (5), subclass (10), specialization (20).
  const ladder = $derived(me.spec_level !== undefined);
  const role = $derived(game.roles.find((r) => r.id === c.role));
  /** Skills you learned for a specialization you no longer follow: they wait until you switch back. */
  const resting = $derived(game.skills.filter((s) => s.scope === 'subclass' && learned[s.id] !== undefined && !skillOpen(s)));
  const specName = (id: string | null) => __t(game.subclasses.find((s) => s.id === id)?.name ?? '');
  const sp = $derived(game.skillPoints);
  const cost = (s: Skill) => s.skill_points ?? 1;
  const nextSlotAt = $derived(slots >= 10 ? null : (Math.floor(c.level / 5) + 1) * 5);

  /** v0.35.9: an Unwritten learns inks and writes the skills at the desk. */
  const inky = $derived(c.class === 'unwritten');
  const inkIn = (id: string) => Object.values(me.written?.pages ?? {}).find((p) => p.ink === id)?.name;
  const groups = $derived([
    c.class === 'unwritten'
      ? { cat: 'class', title: 'Inks of the Unwritten', chooser: false, note: 'An ink is not a skill and needs no slot. Learn it once, then use it at the desk: it changes one skill that you write.', list: game.skills.filter((s) => s.scope === 'class' && s.class === c.class) }
      : c.class
      ? { cat: 'class', title: `${className(c.class)} skills`, chooser: false, note: null, list: game.skills.filter((s) => s.scope === 'class' && s.class === c.class) }
      : { cat: 'class', title: 'Classless skills', chooser: false,
          note: 'Tricks of the open road that only heroes without a class can use. Taking a class later clears them and gives their skill points back. A class trainer can start you on a class, in Hearthmoor or in a city of the mainland.',
          list: game.skills.filter((s) => s.scope === 'classless') },
    ...(!c.class && wandererOpen()
      ? [{ cat: 'class', title: "Wanderer's Path skills", chooser: false,
           note: 'You walked far enough without a master to find your own way. These open only to classless heroes of level 25 and up.',
           list: game.skills.filter((s) => s.scope === 'wanderer') }]
      : []),
    ...(c.class && ladder && role ? [{
      cat: 'role', title: inky ? `${role.name} inks (your subclass)` : `${role.name} skills (your subclass)`, chooser: false,
      note: `${role.role}. ${role.blurb} On your sheet: ${roleEffects(role).map((e) => e.text).join(', ')}.`,
      list: game.skills.filter((s) => s.scope === 'role' && s.role === c.role).sort((a, b) => a.min_level - b.min_level),
    }] : []),
    ...(c.class ? [{
      cat: 'spec', title: sub ? (inky ? `${__t(sub.name)} inks (your specialization)` : `${__t(sub.name)} skills (your specialization)`) : inky ? 'Specialist inks' : 'Specialist skills',
      note: sub ? null : 'Specializations open once you have a class.',
      chooser: !sub && !!c.class,
      list: game.skills.filter((s) => s.scope === 'subclass' && s.subclass === c.subclass),
    }] : []),
    ...(sub2
      ? [{ cat: 'spec', title: `${__t(sub2.name)} skills (your second specialization)`, chooser: false, note: null, list: game.skills.filter((s) => s.scope === 'subclass' && s.subclass === c.subclass2) }]
      : sub && !ladder
        ? [{ cat: 'spec', title: 'Second specialization', chooser: false, list: [],
             note: c.level >= secondAt ? 'You can add a second specialization now: pick it on the Skill tree tab.' : `At level ${secondAt} you can add a second specialization and learn its skills too.` }]
        : []),
    ...(resting.length
      ? [{ cat: 'resting', title: 'Skills waiting for you', chooser: false, list: resting,
           note: 'You learned these for a specialization you switched away from. They stay yours: switch back at your class trainer to use them again.' }]
      : []),
    { cat: 'universal', title: 'General skills', chooser: false, note: 'Universal skills: any hero can learn these, whatever the class.', list: game.skills.filter((s) => s.scope === 'universal') },
  ]);

  // v0.14.4: the loadout. One tile per slot, so the whole set of equipped skills is in view at once.
  const MAX_SLOTS = 10;
  const equipped = $derived(game.skills.filter((s) => learned[s.id] === true && skillOpen(s) && s.scope !== 'echo'));
  const bench = $derived(game.skills.filter((s) => learned[s.id] === false && skillOpen(s) && s.scope !== 'echo' && !isInk(s) && !isBlank(s)));
  /** Level at which slot n (counted from 1) opens: 2 to start, then one every 5 levels. */
  const slotLevel = (n: number) => (n <= 2 ? 1 : (n - 2) * 5);
  let picked = $state<string | null>(null);
  // v0.22.20: a skill in the lists shows its name, cost and description; tags and numbers open on a tap.
  let openSkill = $state<string | null>(null);
  let picking = $state(false);
  const pickedSkill = $derived(equipped.find((s) => s.id === picked) ?? null);
  const fighting = $derived(c.action === 'fight');
  /** v0.41.0: "12 mana", "cd 3": two pieces that stay whole; the line breaks between them or not at all. */
  const tileLine = (s: Skill) => costLine(s).split(' · ');
  function costLine(s0: Skill) {
    const s = effSkill(s0);
    if (c.class === 'augur') return s.mana ? __t('{0} mana', [s.mana]) : __t('no mana');   // v0.35.6: a card has no cooldown
    return s.mana ? __t('{0} mana · cd {1}', [s.mana, s.cooldown - 1]) : __t('no mana · cd {0}', [s.cooldown - 1]);
  }

  // v0.18.7: tags, sockets and Sigils.
  const sockets = $derived(me.sockets ?? 0);
  const owned = $derived(me.sigils_owned ?? []);
  const sigOf = (id: string) => me.skill_sigils?.[id] ?? [];
  const sigil = (id: string) => game.sigils.find((g) => g.id === id);
  const treeFx = $derived.by(() => {
    const t: Record<string, number> = {};
    for (const p of game.perks)
      if ((p.class === 'web' || p.class === 'branch') && (me.perks[p.id] ?? 0) > 0)
        for (const [k, v] of perkFx(p)) t[k] = (t[k] ?? 0) + v;
    return t;
  });
  let sockPick = $state<number | null>(null);
  let sockOf = $state<string | null>(null);
  $effect(() => { void picked; sockPick = null; });
  /** Sigils you could put in socket i of this skill (owned, fitting, not already in it, one Brand). */
  function choices(s: Skill, i: number) {
    const cur = sigOf(s.id);
    const otherBrand = cur.some((g, j) => j !== i && SIGIL_BRANDS.includes(g));
    return game.sigils.filter((g) => owned.includes(g.id) && sigilFits(g.id, s) && !cur.some((x, j) => j !== i && x === g.id)
      && !(otherBrand && g.brand));
  }
  function putSigil(s: Skill, i: number, g: string | null) {
    const cur = [...sigOf(s.id)];
    if (g) cur[i] = g; else cur.splice(i, 1);
    sockPick = null;
    void setSkillSigils(s.id, cur.filter(Boolean).slice(0, sockets));
  }
  const typeColor = (s: Skill) => (s.kind === 'support' ? '#8fd1a0' : DMG_INFO[s.dmg_type ?? 'physical'].color);

  function stateOf(s: Skill): 'equipped' | 'learned' | 'can' | 'locked' {
    if (learned[s.id] === true) return 'equipped';
    if (learned[s.id] === false) return 'learned';
    if (c.level >= s.min_level) return 'can';
    return 'locked';
  }
  const kindLabel = { physical: 'Physical', magic: 'Magic', support: 'Support' } as const;

  // v0.15.4: quick filters. Category (General, Class, Subclass, Specialization), type and state.
  type Cat = 'all' | 'universal' | 'class' | 'role' | 'spec' | 'resting';
  type Kind = 'all' | 'physical' | 'magic' | 'support';
  type Have = 'all' | 'equipped' | 'learned' | 'can' | 'locked';
  const saved = store.json<{ cat?: Cat; kind?: Kind; have?: Have }>('tv-skill-filter', {});
  let cat = $state<Cat>(saved.cat ?? 'all');
  let kind = $state<Kind>(saved.kind ?? 'all');
  let have = $state<Have>(saved.have ?? 'all');
  $effect(() => store.setJson('tv-skill-filter', { cat, kind, have }));
  const CAT_LABEL = $derived<Record<Cat, string>>({
    all: 'All', universal: 'General', class: c.class ? `Class (${className(c.class)})` : 'Classless',
    role: role ? `Subclass (${role.name})` : 'Subclass', spec: 'Specialization', resting: 'Waiting',
  });
  const HAVE_LABEL: Record<Have, string> = { all: 'Any state', equipped: 'Equipped', learned: 'Learned, not equipped', can: 'Can learn now', locked: 'Level too low' };
  const cats = $derived((['all', 'universal', 'class', 'role', 'spec', 'resting'] as Cat[]).filter((k) => k === 'all' || groups.some((g) => g.cat === k)));
  const passes = (s: Skill) => (kind === 'all' || s.kind === kind) && (have === 'all' || stateOf(s) === have);
  const narrowed = $derived(kind !== 'all' || have !== 'all');
  const catCount = (k: Cat) => groups.filter((g) => k === 'all' || g.cat === k).reduce((a, g) => a + g.list.filter(passes).length, 0);
  // A category that is gone (a class change, say) falls back to All.
  const catNow = $derived<Cat>(cats.includes(cat) ? cat : 'all');
  const shownGroups = $derived(
    groups.filter((g) => catNow === 'all' || g.cat === catNow)
      .map((g) => ({ ...g, list: g.list.filter(passes) }))
      .filter((g) => !narrowed || g.list.length > 0),
  );
  const shownCount = $derived(shownGroups.reduce((a, g) => a + g.list.length, 0));
  /** v0.34.4: a subclass or a specialization is open and not chosen: the choice stands first on the page, not under all the skills. */
  const choosing = $derived(!!c.class && (!c.role ? c.level >= (me.role_level ?? 10) : !c.subclass && c.level >= (me.spec_level ?? 20)));
</script>

{#snippet tagRow(s: Skill)}
  {#if s.tags?.length}
    <div class="tags">{#each s.tags as t (t)}<span class="ttag" style="--t:{WEB_TAGS[t]?.color ?? '#a39a89'}">{tagName(t)}</span>{/each}</div>
  {/if}
{/snippet}

{#snippet treeLine(s: Skill)}
  {@const tb = treeBonusFor(effSkill(s), treeFx)}
  {#if tb.parts.length}<div class="small muted">From your tree: {tb.pct > 0 ? '+' : ''}{Math.round(tb.pct * 100)}% damage ({tb.parts.join(', ')}).</div>{/if}
{/snippet}

{#snippet socketRow(s: Skill)}
  <div class="socks">
    <span class="small muted">Sockets</span>
    {#each [0, 1, 2] as i (i)}
      {@const g = sigOf(s.id)[i]}
      {#if i >= sockets}
        <span class="sock off" title="Opens at level {socketLevel(i + 1)}">◇ level {socketLevel(i + 1)}</span>
      {:else if g}
        <button class="sock on" disabled={game.busy || fighting} title={sigil(g)?.description} onclick={() => putSigil(s, i, null)}>◆ {sigil(g)?.name ?? g} <span class="muted">✕</span></button>
      {:else if i === sigOf(s.id).length}
        <button class="sock" class:sel={sockOf === s.id && sockPick === i} disabled={game.busy || fighting} onclick={() => { sockPick = sockOf === s.id && sockPick === i ? null : i; sockOf = s.id; }}>◇ empty</button>
      {:else}
        <span class="sock off">◇ empty</span>
      {/if}
    {/each}
  </div>
  {#if sockPick !== null && sockOf === s.id}
    {@const ch = choices(s, sockPick)}
    <div class="sigpick">
      {#if ch.length === 0}
        <p class="small muted">{owned.length ? 'None of your Sigils fits this skill.' : 'You have no Sigils yet.'} Sigils are unlocked on the diamond ◆ nodes of the Thornweb (Skill tree tab), in the lands between two classes. Eight more are bound from two runes at the Enhancement Center.</p>
      {:else}
        {#each ch as g (g.id)}
          <button class="sigopt" onclick={() => putSigil(s, sockPick!, g.id)}><strong>◆ {g.name}</strong><span class="small muted">{g.description}</span></button>
        {/each}
      {/if}
    </div>
  {/if}
{/snippet}

<div class="stack">
  {#if me.skill_slots === undefined}
    <div class="panel"><p class="muted">Skills arrive with the next update.</p></div>
  {:else if echoes}
    <EchoBook sockets={socketRow} />
  {:else}
    {#if choosing}<SpecChooser />{/if}
    <div class="panel loadout">
      <div class="spread">
        <h2>Skills<Info label="How skills work">Learn a skill with gold{sp ? ' and skill points (you get 1 every 2 levels plus a bonus point every 10 levels; skills that need a tome cost 2)' : ''} once you reach its level, then equip it. Only equipped skills appear in fights and auto-combat. You get 2 slots, plus 1 every 5 levels (up to 10){nextSlotAt ? `: next slot at level ${nextSlotAt}` : ''}. Most skills cost mana. You have <strong>{me.max_mana}</strong> mana: what you have left after a fight carries into the next one. It recovers {Math.round((me.stats.mregen ?? 0.05) * 1000) / 10}% each turn in a fight (more with Spirit) and refills slowly between fights (empty to full in {Math.round((me.mana_regen_secs ?? 300) / 60)} minutes). Magic skills strike with your spell attack (<strong>{me.stats.matk ?? me.stats.atk}</strong>, from Intellect), other damaging skills with your attack (<strong>{me.stats.atk}</strong>). Skill tree bonuses to skill and spell damage add up to at most +100%. Each skill has a damage type (⚔ physical, 🔥 fire, ❄ frost, ⚡ lightning, ☣ poison, ☾ shadow, ✦ arcane): aim for a monster's weak spot. <br />Every skill has <strong>tags</strong> (Melee, Spell, Fire, Summon...), the same as the Thornweb's, and tree nodes with a matching damage tag make it stronger. From level 10 a skill has a <strong>socket</strong> (2 at level 20, 3 at 35): put a <strong>Sigil</strong> in it to change how the skill works. Sigils are unlocked on the tree's diamond nodes and each fits only some skills. Changing them is free outside a fight. {#if tomes}You have {tomes} Ancient Tome{tomes === 1 ? '' : 's'}.{/if}</Info></h2>
        <span class="small">
          {#if sp}<span class="pts" class:good={sp.left > 0}>{sp.left} skill point{sp.left === 1 ? '' : 's'}</span> · {/if}
          <span class:full={usedSlots >= slots}>{usedSlots} / {slots} slots used</span>
        </span>
      </div>
      <div class="tiles" role="group" aria-label="Equipped skills">
        {#each Array.from({ length: MAX_SLOTS }, (_, i) => i) as i (i)}
          {@const sk = equipped[i]}
          {#if sk}
            <button class="tile on" class:sel={picked === sk.id} style="--c:{typeColor(sk)}"
              onclick={() => { picked = picked === sk.id ? null : sk.id; picking = false; }} title={__t(sk.description)}>
              <span class="pic"><SkillIcon skill={sk} size={38} /><i><ComboTag skill={effSkill(sk)} short /></i></span>
              <span class="tx"><strong>{__t(sk.name)}</strong><span class="small muted cost">{#each tileLine(sk) as x, k (k)}<span>{x}</span>{/each}</span></span>
            </button>
          {:else if i < slots}
            <button class="tile empty" class:sel={picking} onclick={() => { picking = !picking; picked = null; }}>
              <span class="plus">+</span>
              <span class="tx"><strong>Empty slot</strong><span class="small muted">{bench.length ? 'tap to equip' : 'learn a skill below'}</span></span>
            </button>
          {:else}
            <div class="tile locked">
              <span class="plus">🔒</span>
              <span class="tx"><span class="small muted">Slot {i + 1}</span><span class="small muted">level {slotLevel(i + 1)}</span></span>
            </div>
          {/if}
        {/each}
      </div>
      {#if pickedSkill}
        <div class="pick" style="--c:{typeColor(pickedSkill)}">
          <SkillIcon skill={pickedSkill} size={40} />
          <div class="grow">
            <div><strong>{__t(pickedSkill.name)}</strong> <span class="muted small">{kindLabel[pickedSkill.kind]} · lv {pickedSkill.min_level} · {tileLine(pickedSkill)}{#if pickedSkill.party}{' '}· 👥 whole party{/if}</span> <ComboTag skill={effSkill(pickedSkill)} /></div>
            <div class="small">{__t(pickedSkill.description)}</div>
            {@render tagRow(pickedSkill)}
            <SkillFacts skill={effSkill(pickedSkill)} compact />
            {@render treeLine(pickedSkill)}
            {@render socketRow(pickedSkill)}
          </div>
          <button disabled={game.busy || fighting} onclick={() => { const id = pickedSkill.id; picked = null; void equipSkill(id, false); }}>Unequip</button>
        </div>
      {:else if picking}
        <div class="bench">
          {#if bench.length === 0}
            <p class="small muted">You have no learned skills waiting. Learn one from the lists below and it can go in this slot.</p>
          {:else}
            <p class="small muted">Put one of your learned skills in the empty slot{fighting ? ' (after this fight)' : ''}:</p>
            {#each bench as sk (sk.id)}
              <button class="tile cand" style="--c:{typeColor(sk)}" disabled={game.busy || fighting} title={__t(sk.description)}
                onclick={() => { if (usedSlots + 1 >= slots) picking = false; void equipSkill(sk.id, true); }}>
                <SkillIcon skill={sk} size={32} />
                <span class="tx"><strong>{__t(sk.name)}</strong><span class="small muted cost">{#each tileLine(sk) as x, k (k)}<span>{x}</span>{/each}</span></span>
              </button>
            {/each}
          {/if}
        </div>
      {/if}
    </div>

    {#if c.class === 'mimic'}
      <div class="panel echoes">
        <span class="small muted">Your Echoes</span>
        {#each wornEchoes as s (s.id)}<button class="chip small" style="--c:{typeColor(s)}" title={__t(s.description)} onclick={toBook}>{plainEcho(__t(s.name))}</button>{:else}<span class="small">none worn</span>{/each}
        <button class="small" class:primary={freeEcho} onclick={toBook}>{freeEcho ? 'Fill a free Echo slot' : 'Open the Echo book'}</button>
      </div>
    {/if}
    {#if c.class === 'artificer'}<MixBook />{/if}
    {#if c.class === 'oathsworn'}<OathBook />{/if}
    {#if c.class === 'augur'}<DeckBook />{/if}
    {#if inky}<Desk sockets={socketRow} />{/if}
    <AnswerPick />

    <div class="panel filt">
      <HScroll role="group" label="Which skills">
        {#each ['all', 'equipped', 'learned', 'can', 'locked'] as k (k)}
          <button class="chip small" class:on={have === k} aria-pressed={have === k} onclick={() => (have = k as Have)}>{HAVE_LABEL[k as Have]}</button>
        {/each}
      </HScroll>
      <div class="sel small">
        <select aria-label="Skill category" value={catNow} onchange={(e) => (cat = (e.currentTarget as HTMLSelectElement).value as typeof cat)}>
          {#each cats as k (k)}<option value={k}>{CAT_LABEL[k]} ({catCount(k)})</option>{/each}
        </select>
        <select aria-label="Skill type" value={kind} onchange={(e) => (kind = (e.currentTarget as HTMLSelectElement).value as Kind)}>
          {#each ['all', 'physical', 'magic', 'support'] as k (k)}<option value={k}>{k === 'all' ? 'Any type' : kindLabel[k as Exclude<Kind, 'all'>]}</option>{/each}
        </select>
        {#if catNow !== 'all' || narrowed}<button class="link small" onclick={() => { cat = 'all'; kind = 'all'; have = 'all'; }}>Show everything</button>{/if}
      </div>
      {#if narrowed && shownCount === 0}<p class="small muted">No skill matches these filters.</p>{/if}
    </div>

    {#each shownGroups as g, i (g.cat + i)}
      {#if g.chooser}
        {#if !choosing}<SpecChooser />{/if}
      {:else}
      <div class="panel">
        <h3>{g.title}</h3>
        {#if g.note}<p class="muted small">{g.note}</p>{/if}
        {#each g.list as s (s.id)}
          {@const st = stateOf(s)}
          {@const isOpen = openSkill === s.id}
          <div class="skill" class:on={st === 'equipped'} class:dim={st === 'locked'}>
            <SkillIcon skill={s} size={40} dim={st === 'locked'} />
            <div class="grow">
              <button class="shead" aria-expanded={isOpen} title={isOpen ? 'Hide the details' : 'Show tags and exact numbers'} onclick={() => (openSkill = isOpen ? null : s.id)}>
                <strong>{__t(s.name)}</strong>
                <span class="chev" aria-hidden="true">{isOpen ? '▴' : '▾'}</span>
              </button>
              <div class="muted small">
                    {#if isInk(s)}ink · lv {s.min_level}{:else}{kindLabel[s.kind]}{#if s.dmg_type && s.kind !== 'support' && s.dmg_type !== s.kind}{' · '}<span style="color:{DMG_INFO[s.dmg_type].color}">{DMG_INFO[s.dmg_type].icon} {DMG_INFO[s.dmg_type].name.toLowerCase()}</span>{/if} · lv {s.min_level} · {s.mana ? `${s.mana} mana` : 'no mana'} · cooldown {s.cooldown - 1}{#if s.party}{' · '}<span class="party">👥 whole party</span>{/if}{/if}
                {' '}<ComboTag skill={st === 'equipped' || st === 'learned' ? effSkill(s) : s} />
              </div>
              <div class="small">{__t(s.description)}</div>
              {#if isOpen}
                {@render tagRow(s)}
                <SkillFacts skill={st === 'equipped' || st === 'learned' ? effSkill(s) : s} compact />
                {#if st === 'equipped' || st === 'learned'}{@render treeLine(s)}{/if}
              {/if}
              {#if sigOf(s.id).length}<div class="small sigline">◆ {sigOf(s.id).map((g) => sigil(g)?.name ?? g).join(' · ')}</div>{/if}
            </div>
            <div class="row do" class:low={st === 'can' || st === 'locked' || !skillOpen(s) || isInk(s)}>
              {#if st === 'equipped'}
                <button class="small" disabled={game.busy || c.action === 'fight'} onclick={() => equipSkill(s.id, false)}>Unequip</button>
              {:else if st === 'learned'}
                {#if isInk(s) && skillOpen(s)}
                  <span class="small" class:muted={!inkIn(s.id)}>{inkIn(s.id) ? __t('in “{0}”', [inkIn(s.id)!]) : 'not in any skill yet'}</span>
                {:else if skillOpen(s)}
                  <button class="small" disabled={game.busy || c.action === 'fight' || usedSlots >= slots} onclick={() => equipSkill(s.id, true)}>Equip</button>
                {:else}
                  <span class="muted small">{s.scope === 'classless' || s.scope === 'wanderer' ? 'classless only' : `needs ${specName(s.subclass)}`}</span>
                {/if}
              {:else if st === 'can'}
                <button class="small" disabled={game.busy || c.gold < s.unlock_gold || (s.tome && tomes < 1) || (!!sp && sp.left < cost(s))} onclick={() => learnSkill(s.id)}>
                  Learn {num(s.unlock_gold)}g{sp && cost(s) ? ` + ${cost(s)} pt` : ''}{s.tome ? ' + tome' : ''}
                </button>
              {:else}
                <span class="muted small">level {s.min_level} · {num(s.unlock_gold)}g{sp && cost(s) ? ` · ${cost(s)} skill point${cost(s) === 1 ? '' : 's'}` : ''}{s.tome ? ' + Ancient Tome' : ''}</span>
              {/if}
            </div>
          </div>
        {/each}
      </div>
      {/if}
    {/each}
  {/if}
</div>

<style>
  .filt .chip { flex: none; white-space: nowrap; }
  .sel { display: flex; gap: 0.5rem; align-items: center; flex-wrap: wrap; }
  .sel select { flex: 1 1 8rem; min-width: 0; max-width: 16rem; }
  .echoes { display: flex; flex-wrap: wrap; gap: 0.4rem; align-items: center; }
  .echoes .chip { border-left: 4px solid var(--c); }
  .echoes > button:last-child { margin-left: auto; }
  .loadout { position: sticky; top: 0; z-index: 6; display: flex; flex-direction: column; gap: 0.5rem; box-shadow: 0 6px 14px rgba(0, 0, 0, 0.35); }
  .loadout h2 { margin: 0; }
  .loadout p { margin: 0; }
  .tiles { display: grid; grid-template-columns: repeat(auto-fill, minmax(max(8.6rem, 19%), 1fr)); gap: 0.4rem; }
  .tile { display: flex; gap: 0.45rem; align-items: center; min-height: 3.3rem; padding: 0.3rem 0.45rem; border-radius: 10px; border: 1px solid var(--line);
    background: var(--panel-2); color: var(--text); text-align: left; min-width: 0; }
  .tile .pic { position: relative; flex: none; line-height: 0; }
  .tile .pic i { position: absolute; right: -5px; bottom: -4px; display: grid; place-items: center; width: 1.2rem; height: 1.2rem; border-radius: 50%; background: var(--panel); font-style: normal; line-height: 1; }
  .tile .pic i:not(:has(*)) { display: none; }
  .tile .pic i :global(.ct) { font-size: 0.7rem; }
  .tile .tx .cost { display: flex; flex-wrap: wrap; gap: 0 0.5rem; font-size: 0.8rem; }
  .tile .tx .cost span { white-space: nowrap; }
  .tile .tx { display: flex; flex-direction: column; min-width: 0; line-height: 1.2; }
  .tile .tx strong, .tile .tx span { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .tile.on { border-color: color-mix(in srgb, var(--c) 60%, var(--line)); border-left: 4px solid var(--c); cursor: pointer; }
  .tile.on.sel, .tile.empty.sel { outline: 2px solid var(--accent); outline-offset: 1px; }
  .tile.empty { border-style: dashed; cursor: pointer; }
  .tile.empty:hover, .tile.on:hover, .tile.cand:hover { background: color-mix(in srgb, var(--accent) 10%, var(--panel-2)); }
  .tile.locked { border-style: dashed; opacity: 0.5; }
  .tile .plus { flex: none; width: 38px; height: 38px; display: grid; place-items: center; border-radius: 8px; border: 1px dashed var(--line); color: var(--muted); font-size: 1.2rem; }
  .pick { display: flex; gap: 0.6rem; align-items: center; flex-wrap: wrap; border: 1px solid var(--line); border-left: 4px solid var(--c); border-radius: 10px; padding: 0.45rem 0.6rem; background: var(--panel-2); }
  .bench { display: grid; grid-template-columns: repeat(auto-fill, minmax(11rem, 1fr)); gap: 0.4rem; border: 1px dashed var(--line); border-radius: 10px; padding: 0.5rem; }
  .bench p { grid-column: 1 / -1; }
  .tile.cand { border-left: 4px solid var(--c); cursor: pointer; min-height: 2.8rem; }
  @media (max-width: 860px) {
    .tiles { grid-template-columns: repeat(auto-fill, minmax(min(100%, 8.2rem), 1fr)); }   /* v0.41.0: two, or one where the text is set to Biggest */
    .tile { min-height: 2.9rem; }
    .tile.locked { display: none; }
    .loadout { position: static; }
    .tile { padding: 0.35rem 0.4rem; gap: 0.35rem; }
    /* v0.40.3: two tiles a row leave little: the name keeps its words whole at every text size. */
    .tile .tx strong { font-size: calc(0.86rem / var(--fs-scale)); }
  }
  /* v0.26.2: narrow tiles cut a skill name to "Тяжёл…"; names and the line under them take up to two lines. */
  .tile .tx strong, .tile .tx span { white-space: normal; overflow-wrap: break-word; hyphens: auto; display: -webkit-box; -webkit-line-clamp: 2; line-clamp: 2; -webkit-box-orient: vertical; }
  .tile .tx strong { -webkit-line-clamp: 3; line-clamp: 3; }   /* v0.41.0: "Blessing of Courage" at 360 wide; v0.42.0: «Благословення відваги» beside the wider menu of a PC */
  .filt { display: flex; flex-direction: column; gap: 0.4rem; }
  .filt p { margin: 0; }
  .grow { flex: 1; min-width: 12rem; }
  /* v0.41.0: icon | name | button, and the words under them over the full width. Gold name = equipped. */
  .skill { display: grid; grid-template-columns: 40px minmax(0, 1fr) auto; gap: 0.1rem 0.6rem; align-items: start; padding: 0.55rem 0; border-bottom: 1px solid var(--line); }
  .skill > :global(svg) { grid-row: 1 / span 2; }
  .skill > .grow { display: contents; }
  .skill > .grow > * { grid-column: 2 / -1; }
  .skill > .grow > .shead { grid-column: 2; min-height: 40px; align-items: center; }
  .skill > .do { grid-area: 1 / 3; justify-content: flex-end; }
  .do button { min-width: 5.5rem; }
  @media (max-width: 860px) { .skill > .do.low { grid-area: auto / 2 / auto / -1; justify-content: flex-start; } }
  @media (min-width: 861px) {   /* room for the facts beside the name */
    .skill > .grow { display: flex; flex-wrap: wrap; align-items: baseline; gap: 0.1rem 0.4rem; min-width: 0; }
    .skill > .grow > * { flex: 1 0 100%; }
    .skill > .grow > .shead, .skill > .grow > .shead + div { flex: 0 1 auto; width: auto; min-height: 0; }
    .skill > .do { align-self: center; }
  }
  .skill.on strong { color: var(--accent); }
  .shead { display: flex; gap: 0.2rem; width: 100%; min-height: 0; padding: 0; border: 0; background: none; color: inherit; font: inherit; text-align: left; cursor: pointer; }
  .shead .chev { flex: none; color: var(--muted); padding: 0 0.3rem; }
  .shead:hover .chev, .shead[aria-expanded='true'] .chev { color: var(--accent); }
  .skill.dim > .grow { color: var(--muted); }   /* v0.42.0: the picture is pale, the words stay readable */
  .full { color: var(--accent); }
  .pts { font-weight: 600; }
  .party { color: #8fd1a0; }
  .tags { display: flex; flex-wrap: wrap; gap: 0.25rem; margin: 0.2rem 0; }
  .ttag { font-size: max(0.7rem, var(--fs-min)); border: 1px solid var(--t); color: var(--t); border-radius: 999px; padding: 0 0.45rem; }
  .socks { display: flex; flex-wrap: wrap; gap: 0.3rem; align-items: center; margin-top: 0.35rem; }
  .sock { font-size: 0.8rem; border-radius: 8px; border: 1px dashed var(--line); background: var(--panel); color: var(--muted); padding: 0.15rem 0.55rem; min-height: 30px; }
  .sock.on { border: 1px solid #7fd1c7; color: #7fd1c7; }
  .sock.sel { outline: 2px solid var(--accent); }
  .sock.off { opacity: 0.55; display: inline-flex; align-items: center; }
  .sigpick { display: grid; grid-template-columns: repeat(auto-fill, minmax(14rem, 1fr)); gap: 0.35rem; margin-top: 0.35rem; }
  .sigpick p { grid-column: 1 / -1; margin: 0; }
  .sigopt { display: flex; flex-direction: column; align-items: flex-start; text-align: left; gap: 0.1rem; border: 1px solid #7fd1c7; border-radius: 8px; background: var(--panel); color: var(--text); padding: 0.35rem 0.5rem; }
  .sigopt strong { color: #7fd1c7; }
  .sigline { color: #7fd1c7; }
</style>
