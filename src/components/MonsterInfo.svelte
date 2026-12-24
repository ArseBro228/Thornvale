<script lang="ts">
  // v0.12.6: a monster's card on the unified map: stats, your record and what it can drop, with chances
  // worked out from the same loot tables the server rolls on.
  import { holdFocus } from '../lib/modal';
  import Metal from './Metal.svelte';
  import Info from './Info.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { game } from '../lib/game.svelte';
  import { supabase } from '../lib/supabase';
  import { mobArt, monsterIcon } from '../lib/areas';
  import { artUrl } from '../lib/art';
  import { RESOURCE_TINT } from '../lib/icons';
  import { heartKill, heartName, heartOfLand } from '../lib/hearts';
  import { KIN_NAME, spoilsOf } from '../lib/spoils';
  import { GIANT, isGiant, type Trick } from '../lib/giants';
  import { TRICKS } from '../lib/giantwords';
  import ItemDetails from './ItemDetails.svelte';
  import VariantTag from './VariantTag.svelte';
  import { screen } from '../lib/screen.svelte';
  import { variants, loadVariants, variantOdds, variantLine, times } from '../lib/variants.svelte';
  import { xpGap, dropGap, dungeonMult, DMG_INFO, itemTier, rarityName, resistList, SLOT_LABEL, turnLimit, PACK, PACK_NAME, PACK_TURNS, type Monster } from '../lib/types';

  let { monster, onclose, onfight, onauto }: { monster: Monster; onclose: () => void; onfight?: () => void; onauto?: () => void } = $props();

  const me = $derived(game.me!);
  const rec = $derived(me.records[monster.id]);
  const zone = $derived(game.zones.find((z) => z.id === monster.zone_id));
  // v0.18.3: `own` = only this monster drops it; `here` = only this place drops it.
  // v0.18.4: `land` = only places of this land drop it; otherwise `places` = how many places drop it.
  type Drop = { id: string; pct: number; own?: boolean; here?: boolean; land?: boolean; places?: number };
  // A place's land: the province's parent land, or the land itself.
  const landOf = (zoneId: string) => {
    const r = game.regions.find((x) => x.id === game.zones.find((z) => z.id === zoneId)?.region);
    return r ? (r.parent ?? r.id) : null;
  };
  const landName = $derived(game.regions.find((r) => r.id === landOf(monster.zone_id))?.name ?? 'this land');
  let drops = $state<Drop[] | null>(null);
  // v0.16.9: tap a drop to see the whole item, stats and all.
  let open = $state<string | null>(null);
  const lootPct = $derived(Number(me.perk_effects?.loot_pct ?? 0));

  $effect(() => {
    const m = monster;
    drops = null;
    open = null;
    void (async () => {
      if (m.kind === 'boss') {
        const { data } = await supabase.from('monster_loot').select('item_id').eq('monster_id', m.id).is('chance', null);
        const l = (data ?? []) as { item_id: string }[];
        drops = l.map((x) => ({ id: x.item_id, pct: 100 / Math.max(1, l.length) }));
      } else {
        // v0.18.3: the place's list plus the monster's own pieces, rolled together.
        const [zl, ml] = await Promise.all([
          supabase.from('zone_loot').select('item_id, chance').eq('zone_id', m.zone_id),
          supabase.from('monster_loot').select('item_id, chance').eq('monster_id', m.id).not('chance', 'is', null),
        ]);
        const ids = ((zl.data ?? []) as { item_id: string }[]).map((x) => x.item_id);
        // Which of the place's items no other place drops.
        const { data: elsewhere } = ids.length
          ? await supabase.from('zone_loot').select('item_id, zone_id').in('item_id', ids).neq('zone_id', m.zone_id)
          : { data: [] };
        const others: Record<string, string[]> = {};
        for (const x of (elsewhere ?? []) as { item_id: string; zone_id: string }[]) (others[x.item_id] ??= []).push(x.zone_id);
        const myLand = landOf(m.zone_id);
        // Each item rolls its own chance (x3 for monsters that ambush), then one of the hits drops.
        const mul = (m.kind === 'aggressive' ? 3 : 1) * (1 + lootPct) * dungeonMult(game.zones.find((z) => z.id === m.zone_id)?.floor) * dropGap(me.character.level, m.level);
        const row = (x: { item_id: string; chance: number }, own: boolean): Drop => {
          const o = others[x.item_id] ?? [];
          return {
            id: x.item_id, pct: Math.min(90, Number(x.chance) * mul * 100), own,
            here: !own && !o.length,
            land: !own && o.length > 0 && !!myLand && o.every((z) => landOf(z) === myLand),
            places: o.length + 1,
          };
        };
        const rank = (d: Drop) => (d.own ? 3 : d.here ? 2 : d.land ? 1 : 0);
        drops = [
          ...((ml.data ?? []) as { item_id: string; chance: number }[]).map((x) => row(x, true)),
          ...((zl.data ?? []) as { item_id: string; chance: number }[]).map((x) => row(x, false)),
        ].sort((a, b) => rank(b) - rank(a) || b.pct - a.pct);
      }
    })();
  });
  // v0.18.5: what a win pays, by the server's battle_conclude: XP = (level x 12 + 6) x the kind's
  // multiplier (boss 6, ambusher 2.5) x 1.5 for a boss with two bars x your XP bonus x the level gap;
  // gold = level + 1 + a random 0 to (level + 2) (kill_coins, v0.36.4), same multipliers, x3 for a hoarder, x your gold bonus.
  // v0.27.0: gold gets the level gap too.
  // v0.22.10: a dungeon monster pays more with every floor (XP, gold and drop chances alike).
  const deep = $derived(dungeonMult(game.zones.find((z) => z.id === monster.zone_id)?.floor));
  const xpPct = $derived(Number(me.perk_effects?.xp_pct ?? 0));
  const goldPct = $derived(Number(me.perk_effects?.gold_pct ?? 0));
  // v0.38.2: a giant is fought by a party, and pays each of them more.
  const giant = $derived(isGiant(monster));
  const reward = $derived.by(() => {
    const L = monster.level;
    const mult = (monster.kind === 'boss' ? 6 : monster.kind === 'aggressive' ? 2.5 : 1) * (monster.phase2 ? 1.5 : 1) * deep;
    const gap = xpGap(me.character.level, L);
    const g = mult * (giant ? GIANT.pay : 1) * ((monster.traits ?? []).includes('hoarder') ? 3 : 1) * (1 + goldPct) * gap;
    return {
      xp: Math.max(1, Math.round((L * 12 + 6) * mult * (giant ? GIANT.pay : 1) * (1 + xpPct) * gap)),
      baseXp: Math.round((L * 12 + 6) * mult * (giant ? GIANT.pay : 1)), gap,
      goldMin: Math.round((L + 1) * g), goldMax: Math.round((L * 2 + 3) * g),
    };
  });
  // v0.37.4: the materials it leaves depend on what it is (kin_spoils).
  const spoils = $derived(spoilsOf(monster));
  // v0.37.6: and now and then the heart of its land.
  const heart = $derived(heartOfLand(game.regions.find((r) => r.id === game.zones.find((z) => z.id === monster.zone_id)?.region)?.terrain));
  const pct = (p: number) => (p >= 10 ? Math.round(p) : p >= 1 ? p.toFixed(1) : p.toFixed(2)) + '%';
  const item = (id: string) => game.itemBrief[id];
  // v0.13.5: traits, special attacks and the second bar.
  const traits = $derived((monster.traits ?? []).map((id) => game.monsterTraits[id]).filter(Boolean));
  // v0.15.8: packs and the hoarder's short stay.
  const leader = $derived((monster.traits ?? []).includes('pack_leader'));
  const hoarder = $derived((monster.traits ?? []).includes('hoarder'));
  const packs = $derived(!!monster.pack && (monster.pack_max ?? 0) > 0 && monster.level >= PACK.minLevel && monster.kind !== 'boss' && !monster.phase2);
  const moves = $derived((monster.moves ?? []).map((id) => game.monsterMoves[id]).filter(Boolean));
  const p2 = $derived(monster.phase2 ?? null);
  const p2Traits = $derived((p2?.traits ?? []).filter((id) => !(monster.traits ?? []).includes(id)).map((id) => game.monsterTraits[id]).filter(Boolean));
  const p2Moves = $derived((p2?.moves ?? []).map((id) => game.monsterMoves[id]).filter(Boolean));
  const nth = (n: number) => (n === 1 ? 'every' : n === 2 ? 'every 2nd' : n === 3 ? 'every 3rd' : `every ${n}th`);
  const uniq = <T extends { id: string }>(l: T[]) => [...new Map(l.map((x) => [x.id, x])).values()];
  // v0.22.20: ordinary monsters and ambushers come in sizes and rarities; bosses and two-bar monsters do not.
  const rolls = $derived((monster.kind === 'normal' || monster.kind === 'aggressive') && !monster.phase2 && !giant);
  $effect(() => { if (rolls) void loadVariants(); });
  const vinfo = $derived(rolls ? variants.info : null);
  const sizes = $derived(vinfo ? variantOdds(vinfo, monster.level, 'size').filter((r) => r.id !== 'normal') : []);
  const rars = $derived(vinfo ? variantOdds(vinfo, monster.level, 'rarity').filter((r) => r.id !== 'common') : []);
  const spread = (n: number) => `±${Math.round(Number(n) * 100)}%`;
  let showKinds = $state(false);
</script>

<div class="backdrop" role="presentation" onclick={onclose}>
  <div class="panel modal stack" role="dialog" aria-label="{monster.name}" tabindex="-1" {@attach holdFocus} onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && onclose()}>
    <div class="head">
      {#if mobArt(monster.name)}<span class="av pic"><img src={artUrl(mobArt(monster.name)!)} alt="" /></span>{:else}<span class="av">{monsterIcon(monster)}</span>{/if}
      <div class="grow">
        <h2>{monster.name} <span class="muted lv">lv {monster.level}</span>
          {#if monster.kind === 'boss'}<span class="tag boss">boss</span>{:else if monster.kind === 'aggressive'}<span class="tag ag">ambusher</span>{/if}{#if monster.kin}<span class="tag kin" title="What it is says what it leaves behind">{KIN_NAME[monster.kin]}</span>{/if}<Info>⏳ <strong>Stays for {turnLimit(p2 ? 2 : 1, 0, hoarder)} turns.</strong> <span class="muted">If the fight is not won by the end of turn {turnLimit(p2 ? 2 : 1, 0, hoarder)}, it loses interest and slinks away: no XP, gold or loot, and no penalty either.{p2 ? ' A boss with two health bars stays 120 turns, not 80.' : ''}</span></Info></h2>
        <div class="small muted">{zone?.name}{monster.flavor ? ` · ${monster.flavor}` : ''}</div>
      </div>
      <button onclick={onclose} aria-label="Close">✕</button>
    </div>
    <div class="stats">
      <div>HP<b>{monster.hp.toLocaleString()}{#if vinfo} <span class="sp" title="Each one you meet has a little more or less">{spread(vinfo.hp_spread)}</span>{/if}{#if p2} <span class="p2hp" title="Second bar">+ {Math.round(monster.hp * (p2.hp ?? 1)).toLocaleString()}</span>{/if}</b></div>
      <div>Attack<b>{monster.atk.toLocaleString()}{#if vinfo} <span class="sp" title="Each one you meet hits a little harder or softer">{spread(vinfo.dmg_spread)}</span>{/if}</b></div>
      <div>Your record<b>{rec?.kills ?? 0} – {rec?.deaths ?? 0}</b></div>
      <div>Best hit<b>{rec?.best_hit ?? '—'}</b></div>
    </div>
    {#if monster.dmg_type || resistList(monster.resist).length}
      <div class="chips">
        {#if monster.dmg_type}<span class="chip" style="color:{DMG_INFO[monster.dmg_type].color}">{DMG_INFO[monster.dmg_type].icon} deals {DMG_INFO[monster.dmg_type].name.toLowerCase()}</span>{/if}
        {#each resistList(monster.resist) as r (r.type)}
          <span class="chip {r.v < 0 ? 'wk' : 'rs'}">{DMG_INFO[r.type].icon} {r.v < 0 ? 'weak to' : 'resists'} {DMG_INFO[r.type].name.toLowerCase()} {Math.round(Math.abs(r.v) * 100)}%</span>
        {/each}
      </div>
    {/if}
    {#if vinfo && (sizes.length || rars.length)}
      <div class="kinds" class:open={showKinds}>
        <button class="kb" aria-expanded={showKinds} onclick={() => (showKinds = !showKinds)}>
          <span class="kt">🎲 <strong>No two are alike.</strong></span>
          <span class="muted caret">{showKinds ? '▴' : '▾'}</span>
        </button>
        {#if showKinds}
          {#if screen.phone}
            <!-- A phone has no room for six columns: one kind per line, its numbers under it. -->
            <div class="kl">
              {#each [...sizes.map((r) => ({ r, v: { size: r.id, rar: 'common', hp: r.hp, dmg: r.dmg, pay: r.pay, loot: r.loot } })), ...rars.map((r) => ({ r, v: { size: 'normal', rar: r.id, hp: r.hp, dmg: r.dmg, pay: r.pay, loot: r.loot } }))] as k (k.r.id)}
                <div class="ki"><VariantTag v={k.v} /><span class="kc">{pct(k.r.pct)} <span class="muted">of fights</span></span>
                  <span class="kd muted">{variantLine(k.r)}</span></div>
              {/each}
            </div>
          {:else}
            <table class="kv">
              <thead><tr><th>Kind</th><th class="n">Chance</th><th class="n">Health</th><th class="n">Damage</th><th class="n">XP, gold</th><th class="n">Gear</th></tr></thead>
              <tbody>
                {#each sizes as r (r.id)}
                  <tr><td><VariantTag v={{ size: r.id, rar: 'common', hp: r.hp, dmg: r.dmg, pay: r.pay, loot: r.loot }} /></td>
                    <td class="n">{pct(r.pct)}</td><td class="n">{times(r.hp)}</td><td class="n">{times(r.dmg)}</td><td class="n">{times(r.pay)}</td><td class="n">{times(r.loot)}</td></tr>
                {/each}
                {#each rars as r (r.id)}
                  <tr><td><VariantTag v={{ size: 'normal', rar: r.id, hp: r.hp, dmg: r.dmg, pay: r.pay, loot: r.loot }} /></td>
                    <td class="n">{pct(r.pct)}</td><td class="n">{times(r.hp)}</td><td class="n">{times(r.dmg)}</td><td class="n">{times(r.pay)}</td><td class="n">{times(r.loot)}</td></tr>
                {/each}
              </tbody>
            </table>
          {/if}
          <p class="small muted kn">The numbers above are the usual ones. Some come smaller, larger or of a rarer kind.</p>
          <p class="small muted kn">Size and rarity are rolled apart and multiply, so a Huge Rare one has both. Gear is the chance of an item drop. Weak monsters have fewer kinds. Auto-Battle meets them too.</p>
        {/if}
      </div>
    {/if}
    {#if packs}
      <p class="small limit">🐾 <strong>{leader ? 'Always brings its' : 'Hunts in a'} {PACK_NAME[monster.pack ?? ''] ?? 'pack'}.</strong><Info>{leader ? 'Every fight' : `In about ${Math.round((monster.pack_chance ?? 0) * 100)}% of fights`}, {leader ? `${Math.min(2, monster.pack_max ?? 1)} to ${monster.pack_max}` : `1 to ${monster.pack_max}`} more from this place answer its call. They arrive over the first turns, hit you from the flank at {Math.round((leader ? PACK.flankLed : PACK.flank) * 100)}% strength while they wait, and step up one by one with {Math.round(PACK.hp * 100)}% of their health when the one in front falls. Each adds {Math.round(PACK.pay * 100)}% of its own XP and gold to the reward and {PACK_TURNS} turns to the limit.</Info></p>
    {/if}
    {#if giant || traits.length || moves.length || p2}
      <div class="kit">
        {#if giant}
          <div class="kh">🦴 {__t('A giant')} <span class="muted">· {__t('its health and strikes are for three heroes, even if fewer come')}</span></div>
          {#each monster.tricks ?? [] as t (t)}<div class="kr"><span class="mv">{TRICKS[t as Trick].name} ⚠</span><span class="muted">{TRICKS[t as Trick].text}</span></div>{/each}
          <div class="kr"><span class="mv">{__t('Gets up again')}</span><span class="muted">{__t('Two heroes must strike it in the turn it falls. Struck down by one alone, it gets up once with {0}% of its health.', [Math.round(GIANT.up * 100)])}</span></div>
        {/if}
        {#if traits.length}
          <div class="kh">Traits</div>
          {#each traits as t (t.id)}<div class="kr"><span class="tr">{t.name}</span><span class="muted">{t.blurb}</span></div>{/each}
        {/if}
        {#if moves.length}
          <div class="kh">Special attacks <span class="muted">· one {nth(monster.move_every ?? 3)} turn, in this order: {moves.map((m) => m.name).join(', ')}</span></div>
          {#each uniq(moves) as mv (mv.id)}<div class="kr"><span class="mv">{mv.name}{mv.warned ? ' ⚠' : ''}</span><span class="muted">{mv.blurb}</span></div>{/each}
        {/if}
        {#if p2}
          <div class="kh two">Second bar</div>
          <div class="kr"><span class="muted">When the first bar is emptied it rises again at full health:
            {Math.round(((p2.hp ?? 1) - 1) * 100)}% more health, {Math.round(((p2.atk ?? 1) - 1) * 100)}% harder hits,
            a special attack {nth(p2.every ?? monster.move_every ?? 3)} turn{p2Moves.length ? ` (${p2Moves.map((m) => m.name).join(', ')})` : ''}.
            Stuns, weakening and damage over time on it are cleared. Beating both bars pays 50% more XP and gold.</span></div>
          {#each p2Traits as t (t.id)}<div class="kr"><span class="tr">{t.name}</span><span class="muted">{t.blurb}</span></div>{/each}
          {#each uniq(p2Moves).filter((m) => !(monster.moves ?? []).includes(m.id)) as mv (mv.id)}<div class="kr"><span class="mv">{mv.name}{mv.warned ? ' ⚠' : ''}</span><span class="muted">{mv.blurb}</span></div>{/each}
        {/if}
      </div>
    {/if}
    <table>
      <thead><tr><th>Possible drops<Info>{#if monster.kind === 'boss'}XP and gold are for one win{monster.phase2 ? ' with both bars beaten' : ''}. A boss always drops one of these (in a party of more than four not for everybody). Tap an item to see everything about it. {:else}XP and gold are for one win by yourself{monster.phase2 ? ' with both bars beaten' : ''}{packs ? `; each pack member that joins adds ${Math.round(PACK.pay * 100)}% of its own` : ''}. In a party each hero gets full XP and 75% of the gold, with more than four heroes 5% less of everything for each further one. <strong>Its own</strong> drops only from this monster; <strong>this place</strong> drops from any monster here and nowhere else; a <strong>land's name</strong> means only places in that land drop it; <strong>N places</strong> is common gear found in many places. Tap an item to see everything about it. Each item has its own chance{monster.kind === 'aggressive' ? ' (ambushers drop three times as often)' : ''}{lootPct ? `, plus your +${Math.round(lootPct * 100)}% from skills` : ''}{dropGap(me.character.level, monster.level) < 1 ? `, and only ${Math.round(dropGap(me.character.level, monster.level) * 100)}% of it because it is far below your level` : ''}; at most one item drops per win. Rarity and stats are rolled when it drops.{/if}</Info></th><th>Base rarity</th><th class="n">Chance</th></tr></thead>
      <tbody>
        <tr class="pay"><td>★ <b>{reward.xp.toLocaleString()} XP</b>
            <span class="muted small">{reward.baseXp.toLocaleString()} base{reward.gap !== 1 ? ` · ${reward.gap > 1 ? '+' : '−'}${Math.round(Math.abs(reward.gap - 1) * 100)}% level gap (you are lv ${me.character.level})` : ''}{xpPct ? ` · +${Math.round(xpPct * 100)}% from your bonuses` : ''}</span></td>
          <td class="muted">—</td><td class="n">every win</td></tr>
        <tr class="pay"><td>🪙 <b>{reward.goldMin.toLocaleString()}–{reward.goldMax.toLocaleString()} gold</b>
            <span class="muted small">{hoarder ? 'hoarder: x3 · ' : ''}{reward.gap !== 1 ? `${reward.gap > 1 ? '+' : '−'}${Math.round(Math.abs(reward.gap - 1) * 100)}% level gap · ` : ''}{goldPct ? `+${Math.round(goldPct * 100)}% from your bonuses` : 'random in this range'}</span></td>
          <td class="muted">—</td><td class="n">every win</td></tr>
        {#each spoils as x (x.id)}
          <tr><td><i class="dot" style:background={RESOURCE_TINT[game.resources[x.id].kind] ?? 'var(--muted)'}></i><b>{x.n} × {game.resources[x.id].name}</b> <span class="muted small">material</span></td>
            <td class="muted">—</td><td class="n">{x.p >= 1 ? 'every win' : pct(x.p * 100)}</td></tr>
        {/each}
        {#if heart && game.resources[heart.id]}
          <tr><td><i class="dot" style:background={heart.color}></i><b>1 × {heartName(heart)}</b> <span class="muted small">heart of the land</span></td>
            <td class="muted">—</td><td class="n">{pct(heartKill(monster.kind) * dropGap(me.character.level, monster.level) * 100)}</td></tr>
        {/if}
        {#if drops === null}
          <tr><td colspan="3" class="muted small">Looking it up…</td></tr>
        {:else}
          {#each drops as d (d.id)}
            {@const it = item(d.id)}
            <tr class="drop" class:on={open === d.id} onclick={() => (open = open === d.id ? null : d.id)}>
              <td><button class="link dn" aria-expanded={open === d.id} onclick={(e) => { e.stopPropagation(); open = open === d.id ? null : d.id; }}>{it?.name ?? d.id}</button>
                {#if d.own}<span class="tag own" title="Only this monster drops it">its own</span>{:else if d.here}<span class="tag here" title="Only monsters of this place drop it">this place</span>{:else if d.land}<span class="tag land" title="Only places in {landName} drop it">{landName}</span>{:else if d.places}<span class="tag wide" title="Monsters in {d.places} places drop it">{d.places} places</span>{/if}
                <span class="muted small">{#if it}{SLOT_LABEL[it.slot] ?? it.slot} · <Metal t={itemTier(it)} of={it} />{/if}</span> <span class="muted small caret">{open === d.id ? '▴' : '▾'}</span></td>
              <td class={it?.rarity ?? ''}>{rarityName(it?.rarity)}</td>
              <td class="n"><span class="pct" style="width:{Math.max(3, Math.min(60, d.pct * 2))}px"></span>{pct(d.pct)}</td>
            </tr>
            {#if open === d.id}
              <tr class="det"><td colspan="3"><ItemDetails itemId={d.id} head={true} /></td></tr>
            {/if}
          {/each}
        {/if}
      </tbody>
    </table>
    {#if onfight || onauto}
      <div class="row">
        {#if onfight}<button class="primary grow" onclick={onfight}>⚔ {monster.kind === 'boss' ? 'Challenge' : 'Fight'}</button>{/if}
        {#if onauto}<button class="grow" onclick={onauto}>⟳ Auto-Battle</button>{/if}
      </div>
    {/if}
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 30; padding: 1rem; }
  .modal { width: min(640px, 100%); min-width: 0; max-height: 90dvh; overflow-y: auto; overflow-x: hidden; }
  .head { display: flex; gap: 0.7rem; align-items: center; }
  .limit { margin: 0; }
  .drop { cursor: pointer; }
  .drop:hover td, .drop.on td { background: color-mix(in srgb, var(--accent) 8%, transparent); }
  .dn { padding: 0; min-height: 0; border: 0; background: none; color: var(--text); font: inherit; text-align: left; cursor: pointer; text-decoration: underline dotted color-mix(in srgb, var(--muted) 60%, transparent); text-underline-offset: 3px; }
  .dn:hover { color: var(--accent); }
  .caret { font-size: max(0.7rem, var(--fs-min)); }
  .det td { padding: 0.4rem 0.2rem 0.8rem; border-bottom: 1px solid var(--line); }
  .head h2 { margin: 0; }
  .lv { font-size: 0.9rem; font-weight: 400; }
  .av.pic { width: 96px; height: 96px; overflow: hidden; padding: 0; }
  .av img { width: 100%; height: 100%; object-fit: cover; display: block; }
  .av { width: 48px; height: 48px; border-radius: 10px; background: #141210; border: 1px solid var(--line); display: grid; place-items: center; font-size: 26px; flex: none; }
  .grow { flex: 1; }
  .tag { font-size: max(0.7rem, var(--fs-min)); padding: 1px 7px; border-radius: 999px; border: 1px solid; margin-left: 6px; font-weight: 400; vertical-align: middle; }
  .tag.ag { color: #f0a090; border-color: #7a3d31; }
  .tag.kin { color: var(--muted); border-color: #555; }
  .tag.boss { color: #e8973a; border-color: #8a5a20; }
  .tag.own { color: #9fd38a; border-color: #3f6a32; }
  .tag.here { color: #8fc1e8; border-color: #34587a; }
  .tag.land { color: #d8b878; border-color: #6e5a2e; }
  .tag.wide { color: var(--muted, #999); border-color: #555; }
  .stats { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 6px; }
  .stats div { background: #141210; border: 1px solid var(--line); border-radius: 8px; padding: 6px 8px; font-size: max(0.75rem, var(--fs-min)); color: var(--muted); }
  .stats b { display: block; font-size: 1rem; color: var(--text); }
  @media (max-width: 500px) { .stats { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
  .chips { display: flex; flex-wrap: wrap; gap: 6px; }
  .chip { border: 1px solid var(--line); border-radius: 999px; padding: 2px 9px; font-size: max(0.75rem, var(--fs-min)); background: #221e18; }
  .chip.wk { color: #f0a090; border-color: #7a3d31; }
  .chip.rs { color: #a8d890; border-color: #4b6b3c; }
  .sp { color: var(--muted); font-size: max(0.75rem, var(--fs-min)); font-weight: 400; white-space: nowrap; }
  .kinds { background: #141210; border: 1px solid var(--line); border-radius: 8px; }
  .kinds.open { border-color: color-mix(in srgb, var(--accent) 45%, var(--line)); }
  .kb { display: flex; gap: 0.6rem; align-items: center; width: 100%; padding: 7px 10px; border: 0; background: none; color: var(--text); font: inherit; font-size: 0.85rem; text-align: left; cursor: pointer; min-height: 0; }
  .kt { flex: 1; min-width: 0; }
  .kv { font-size: 0.85rem; }
  .kv td, .kv th { padding: 4px 6px; }
  .kv td:first-child, .kv th:first-child { padding-left: 10px; }
  .kv td:last-child, .kv th:last-child { padding-right: 10px; }
  .kn { margin: 0; padding: 6px 10px 8px; }
  .kl { display: grid; border-top: 1px solid #2e2922; }
  .ki { display: flex; flex-wrap: wrap; gap: 2px 8px; align-items: center; padding: 6px 10px; border-bottom: 1px solid #2e2922; font-size: 0.85rem; }
  .kc { margin-left: auto; font-variant-numeric: tabular-nums; }
  .kd { flex-basis: 100%; font-size: max(0.8rem, var(--fs-min)); }
  .p2hp { color: #e8973a; font-size: 0.85rem; white-space: nowrap; margin-left: 4px; }
  .kit { display: grid; gap: 5px; font-size: 0.85rem; background: #141210; border: 1px solid var(--line); border-radius: 8px; padding: 8px 10px; }
  .kh { font-size: max(0.7rem, var(--fs-min)); letter-spacing: 0.08em; text-transform: uppercase; color: var(--muted); margin-top: 3px; }
  .kh:first-child { margin-top: 0; }
  .kh .muted { text-transform: none; letter-spacing: 0; font-size: max(0.78rem, var(--fs-min)); }
  .kh.two { color: #e8973a; }
  .kr { display: flex; gap: 8px; align-items: baseline; }
  .kr .tr, .kr .mv { flex: none; border: 1px solid var(--line); border-radius: 4px; padding: 0 6px; white-space: nowrap; }
  .kr .tr { color: #e8973a; border-color: #8a5a20; }
  @media (max-width: 500px) { .kr { flex-direction: column; gap: 2px; align-items: flex-start; } }
  table { width: 100%; border-collapse: collapse; font-size: 0.9rem; }
  td, th { padding: 5px 6px; border-bottom: 1px solid #2e2922; text-align: left; }
  th { font-size: max(0.7rem, var(--fs-min)); color: var(--muted); letter-spacing: 0.08em; font-weight: 400; text-transform: uppercase; }
  .n { text-align: right; white-space: nowrap; font-variant-numeric: tabular-nums; }
  /* v0.22.12: on a phone the table must fit the window: names and "every win" wrap, less padding. */
  td:first-child { overflow-wrap: anywhere; }
  @media (max-width: 500px) {
    .backdrop { padding: 0.5rem; }
    .modal { padding: 0.75rem; }
    table { font-size: 0.85rem; }
    td, th { padding: 5px 4px; }
    .pay .n { white-space: normal; }
    th { letter-spacing: 0.04em; overflow-wrap: anywhere; }
    .head { gap: 0.5rem; }
    .head .grow { min-width: 0; overflow-wrap: anywhere; }
  }
  .dot { display: inline-block; width: 0.65em; height: 0.65em; border-radius: 50%; margin-right: 0.35em; }
  .pct { display: inline-block; height: 6px; border-radius: 3px; background: var(--accent); vertical-align: middle; margin-right: 6px; }
</style>
