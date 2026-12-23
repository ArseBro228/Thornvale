<script lang="ts" module>
  /** v0.13.1: one line icon per Hearthmoor place, in the same style as the item icons. */
  const P: Record<string, string[]> = {
    // workshops: each is an anvil or bench with its own trade on top
    anvil: ['M5 17h17c0 2 2 3 5 3v2h-7l1 3h3v3H9v-3h3l1-3H9c-2 0-4-2-4-5z'],
    workshop: ['M5 21h17c0 2 2 3 5 3v1H9', 'M12 25l1 3M20 25l-1 3', 'M8 4l7 7M6 6l4-4 3 3-4 4z', 'M17 15l8-8 2 2-8 8z'],
    melee: ['M5 21h17c0 2 2 3 5 3v1H9', 'M12 25l1 3M20 25l-1 3', 'M24 3h3v3L15 18l-3-3z', 'M10 13l7 7M9 17l3 3'],
    ranged: ['M4 22h24M7 22v6M25 22v6', 'M9 3c9 2 13 7 13 9s-4 7-13 9', 'M9 3v18', 'M5 12h19l-3-2M24 12l-3 2'],
    // jewelry: the same bench with a gem ring on it
    jewelry: ['M4 22h24M7 22v6M25 22v6', 'M16 10a5.5 5.5 0 110 11 5.5 5.5 0 010-11z', 'M13 5h6l2 2.5-5 3.5-5-3.5z', 'M11 7.5h10', 'M25 13l.7 1.6 1.6.7-1.6.7-.7 1.6-.7-1.6-1.6-.7 1.6-.7z'],
    arcane: ['M7 16h18l-2 9c0 2-2 3-4 3h-6c-2 0-4-1-4-3z', 'M5 16h22', 'M12 12c0-2 2-3 2-5M18 12c0-2-2-3-2-5', 'M23 3l1 2 2 1-2 1-1 2-1-2-2-1 2-1z'],
    enhance: ['M5 19h17c0 2 2 3 5 3v1H9', 'M12 23l1 5M20 23l-1 5M10 28h12', 'M15 3l1.5 4 4 1.5-4 1.5L15 14l-1.5-4-4-1.5 4-1.5z', 'M24 6l.8 2 2 .8-2 .8L24 12l-.8-2.4-2-.8 2-.8z'],
    tools: ['M5 10c5-5 12-6 16-3-4-1-8 0-11 3z', 'M13 8l-7 20', 'M18 16l9 9-3 3-9-9z', 'M20 18l-2 2M22 20l-2 2M24 22l-2 2'],
    // shops
    weapons: ['M4 4h3l14 14-3 3L4 7z', 'M28 4h-3L11 18l3 3L28 7z', 'M7 24l4-4M25 24l-4-4M5 26l2 2M27 26l-2 2'],
    armor: ['M9 6l4 2h6l4-2 4 5-3 3v12H8V14l-3-3z', 'M16 9v17M11 16h10'],
    fletcher: ['M7 27L24 6M11 28L27 10M5 22L20 4', 'M24 6h-4M24 6v4M27 10h-4M27 10v4M20 4h-4M20 4v4'],
    curios: ['M16 4a8 8 0 110 16 8 8 0 010-16z', 'M10 24h12l2 4H8z', 'M13 10c1-2 3-2 4-2'],
    apothecary: ['M13 4h6M14 4v7l-7 12c-1 2 0 5 3 5h12c3 0 4-3 3-5l-7-12V4', 'M9 19h14'],
    auction: ['M16 4v22M9 28h14', 'M6 9h20', 'M6 9l-3 8h6zM26 9l-3 8h6z', 'M3 17c0 2 6 2 6 0M23 17c0 2 6 2 6 0'],
    stable: ['M9 27V15a7 7 0 0114 0v12', 'M6 27h6M20 27h6', 'M10 16h1M10 21h1M21 16h1M21 21h1'],
    junk: ['M9 10c-3 4-4 9-3 13 1 4 4 5 10 5s9-1 10-5c1-4 0-9-3-13z', 'M10 10l2-5h8l2 5', 'M13 10l3 3 3-3'],
    // square
    gate: ['M4 28V10l4-4 4 4v18M20 28V10l4-4 4 4v18', 'M12 28v-9a4 4 0 018 0v9', 'M12 13h8'],
    board: ['M5 6h22v14H5z', 'M8 20v8M24 20v8', 'M9 10h6M9 14h5M18 9h5v7h-5z'],
    guild: ['M8 28V4', 'M8 5h17l-4 5 4 5H8', 'M13 8l2 2 3-3'],
    tavern: ['M7 9h13v17c0 1-1 2-2 2H9c-1 0-2-1-2-2z', 'M20 12h3c2 0 3 1 3 3v3c0 2-1 3-3 3h-3', 'M7 9c0-3 3-4 6-3 2-2 6-1 7 3', 'M11 14v9M16 14v9'],
    watch: ['M10 28V10h12v18', 'M8 10V5h3v2h3V5h4v2h3V5h3v5', 'M14 28v-6a2 2 0 014 0v6', 'M15 13h2v3h-2z'],
    chapel: ['M16 3v5M13.5 5.5h5', 'M10 14l6-6 6 6v14H10z', 'M14 28v-5a2 2 0 014 0v5', 'M16 13v3'],
    // the garden's sprout, and the alchemy flask that brews what grows there
    herbs: ['M11 28V13', 'M11 19c-5 0-7-3-7-8 5 0 7 3 7 8z', 'M11 15c4 0 7-3 7-8-4 0-7 3-7 8z', 'M6 28h9', 'M20 12h6M21 12v5l-4 8c-1 2 0 3 2 3h8c2 0 3-1 2-3l-4-8v-5', 'M19 23h8'],
    // trainers
    warden: ['M16 4l10 3v8c0 7-5 11-10 13-5-2-10-6-10-13V7z', 'M16 9v14M11 14h10'],
    arcanist: ['M11 29L21 9', 'M22.5 3a3.5 3.5 0 110 7 3.5 3.5 0 010-7z', 'M7 10l1 2 2 1-2 1-1 2-1-2-2-1 2-1z'],
    ranger: ['M9 4c10 3 14 9 14 12s-4 9-14 12', 'M9 4v24', 'M5 16h20l-3-2M25 16l-3 2'],
    priest: ['M16 10a6 6 0 110 12 6 6 0 010-12z', 'M16 3v4M16 25v4M3 16h4M25 16h4M7 7l3 3M22 22l3 3M7 25l3-3M22 10l3-3'],
    monk: ['M9 14v-3a2 2 0 014 0v-2a2 2 0 014 0v1a2 2 0 014 0v2a2 2 0 014 0v7c0 5-3 8-8 8h-1c-4 0-7-3-7-7z', 'M9 16h6'],
    // a skull, an oak leaf, a lute
    necromancer: ['M16 4c-6 0-10 4-10 9 0 3 2 5 4 6v4h12v-4c2-1 4-3 4-6 0-5-4-9-10-9z', 'M12 13a2 2 0 110 4 2 2 0 010-4zM20 13a2 2 0 110 4 2 2 0 010-4z', 'M13 23v4M16 23v4M19 23v4'],
    druid: ['M16 28V12', 'M16 4c6 3 9 8 7 14-3 2-5 2-7 0-2 2-4 2-7 0-2-6 1-11 7-14z', 'M16 17l-4-4M16 15l4-4'],
    mimic: ['M5 9c4 2 7 2 11 0 4 2 7 2 11 0 0 10-4 16-11 19C9 25 5 19 5 9z', 'M9 15q3-3 5 1M18 16q2-4 5-1', 'M12 21q4 4 8 0'],
    oathsworn: ['M16 4v17M11 21h10M16 21v6M13.500 27h5M16 4l-2.200 3M16 4l2.200 3', 'M7 9h4M7 13h4M21 9h4M21 13h4'],
    twinsoul: ['M16 4a12 12 0 100 24 12 12 0 000-24z', 'M16 4c5 4 5 8 0 12s-5 8 0 12', 'M12 9a1.500 1.500 0 110 3 1.500 1.500 0 010-3zM20 20a1.500 1.500 0 110 3 1.500 1.500 0 010-3z'],
    hourkeeper: ['M9 4h14M9 28h14M11 4c0 8 5 8 5 12s-5 4-5 12M21 4c0 8-5 8-5 12s5 4 5 12', 'M13.500 25h5'],
    tidecaller: ['M4 22c3-12 21-12 24 0z', 'M4 22h24', 'M10 22v-3h5v3', 'M21 12V6h3v8', 'M3 27c3-2 5-2 8 0s5 2 8 0 5-2 9 0'],
    unwritten: ['M4 17h24l-2 4H6z', 'M8 21v7M24 21v7', 'M10 17l1-3h9l1 3', 'M26 3c-6 1-9 4-10 10M16 13l-1.500 2.500', 'M5 4l-1 3M10 3l-1 3M7 9l-1 3'],
    deathless: ['M12 4h8', 'M16 4v13', 'M10 17h12v5q0 4-6 7-6-3-6-7z', 'M5 28h22'],
    augur: ['M9 5h12v20H9z', 'M21 8l5 2-5 15', 'M11.500 15q3.500-4 7 0-3.500 4-7 0z', 'M15 14.500v1'],
    marshal: ['M9 29V4', 'M9 5h17l-4.500 5.500 4.500 5.500H9z', 'M5 29h8'],
    artificer: ['M16 5l1.6 3.3 3.5-1 .9 3.5 3.5.9-1 3.5L28 16.800l-3.5 1.600 1 3.500-3.500.9-.9 3.500-3.500-1L16 28l-1.600-3.500-3.500 1-.9-3.500-3.500-.9 1-3.500L4 16l3.500-1.600-1-3.500 3.500-.9.9-3.500 3.500 1z', 'M16 12a4 4 0 1 0 0 8 4 4 0 1 0 0-8z'],
    bard: ['M13 18a6 6 0 100 10 6 6 0 000-10z', 'M17 19L26 6', 'M24 4l4 3-2 2-4-3z', 'M12 23h2'],
    trainer: ['M4 12l12-6 12 6-12 6z', 'M9 15v6c3 3 11 3 14 0v-6', 'M28 12v7'],
    // v0.15.9: a profession Master (hammer over an open book)
    master: ['M5 24c4-2 8-2 11 0 3-2 7-2 11 0V12c-4-2-8-2-11 0-3-2-7-2-11 0z', 'M16 12v12', 'M12 4h8v4h-8z', 'M16 8v4'],
    // v0.21.7: the Grocer (a basket of goods)
    grocer: ['M5 14h22l-3 13H8z', 'M10 14l4-8M22 14l-4-8', 'M11 19v4M16 19v4M21 19v4'],
    // v0.21.8: the Kitchen (a pot over a flame)
    kitchen: ['M6 13h20v6a8 8 0 01-8 8h-4a8 8 0 01-8-8z', 'M4 13h24', 'M12 8c0-2 2-2 2-4M18 8c0-2 2-2 2-4'],
    // v0.25.2: the Royal Court (a crown)
    // v0.26.6: a Market (a crate on a cart)
    market: ['M4 12h20v9H4z', 'M4 16h20M14 12v9', 'M24 15h4v6', 'M9 25a2 2 0 110-4 2 2 0 010 4zM21 25a2 2 0 110-4 2 2 0 010 4z'],
    embassy: ['M4 26h24', 'M6 26V13h20v13', 'M4 13l12-7 12 7', 'M10 17v6M16 17v6M22 17v6'],
    // v0.36.5: Home Street (a house with a door and a chimney), Craftsmen's Row (a shop sign over a bench)
    home: ['M4 15L16 5l12 10', 'M7 13v14h18V13', 'M13 27v-7h6v7', 'M22 9V5h3v7'],
    // v0.37.2: the Shipyard (a hull on the slip), the Harbour (an anchor)
    shipyard: ['M4 15h24l-4 8H8z', 'M16 15V5l7 7h-7', 'M3 28h26', 'M10 23v5M22 23v5'],
    harbour: ['M16 4a2.500 2.500 0 110 5 2.500 2.500 0 010-5z', 'M16 9v18', 'M11 13h10', 'M5 18c0 6 5 9 11 9s11-3 11-9', 'M3 20l2-3 3 2M29 20l-2-3-3 2'],
    // v0.37.5: the Bank (a vault door with its wheel)
    bank: ['M5 5h22v22H5z', 'M16 9a7 7 0 100 14 7 7 0 000-14z', 'M16 11.500v9M11.500 16h9', 'M8 27v2M24 27v2'],
    plots: ['M6 4v24', 'M6 7h18v9H6', 'M12 13.500l6-5M16.500 7.500l3 3', 'M12 27h16M15 27v-5h10v5'],
    // v0.36.9: rooms of a house: the Cellar (steps under an arch), the Garden (a sprout on a bed), the Study (a book and a candle), the Trophy hall (a horned head on a shield)
    cellar: ['M5 28V14a11 11 0 0122 0v14', 'M5 28h22', 'M10 28v-4h4v-4h4v-4h4'],
    garden: ['M4 22h24l-2 6H6z', 'M16 22V11', 'M16 15c-5 0-7-3-7-7 5 0 7 3 7 7z', 'M16 13c4 0 7-3 7-8-4 0-7 3-7 8z'],
    study: ['M4 25c4-2 7-2 10 0 3-2 6-2 10 0V14c-4-2-7-2-10 0-3-2-6-2-10 0z', 'M14 14v11', 'M26 12v8M24.500 12h3', 'M26 9c-1.500-1.500 0-3 0-4 0 1 1.500 2.500 0 4z'],
    trophies: ['M9 11h14v7c0 5-4 8-7 10-3-2-7-5-7-10z', 'M10 11C6 11 4 8 4 4c2 3 4 3 7 4M22 11c4 0 6-3 6-7-2 3-4 3-7 4', 'M13 16h1.500M17.500 16H19M14 22h4'],
    // v0.37.3: the Guest room (a bed under a small window), a guest book
    guests: ['M4 27V13M4 23h24M28 27v-6a4 4 0 00-4-4H12v6', 'M6.500 19.500a2 2 0 104 0 2 2 0 10-4 0z', 'M17 5h7v7h-7zM20.500 5v7M17 8.500h7'],
    court: ['M5 26h22', 'M6 26L4 10l7 6 5-10 5 10 7-6-2 16', 'M16 18a2 2 0 110 4 2 2 0 010-4z']
  };
  const BY_SPOT: Record<string, string> = {
    hm_workshop: 'workshop', hm_workshop_melee: 'melee', hm_workshop_ranged: 'ranged', hm_workshop_arcane: 'arcane', hm_workshop_jewelry: 'jewelry', hm_smithy: 'enhance', hm_tools: 'tools',
    hm_weapons: 'weapons', hm_armorer: 'armor', hm_fletcher: 'fletcher', hm_curios: 'curios', hm_apothecary: 'apothecary', hm_market: 'auction',
    hm_stable: 'stable', hm_junk: 'junk', hm_gate: 'gate', hm_board: 'board', hm_guildhall: 'guild', hm_tavern: 'tavern', hm_watch: 'watch',
    hm_chapel: 'chapel', hm_herbs: 'herbs', hm_warden: 'warden', hm_arcanist: 'arcanist', hm_ranger: 'ranger', hm_priest: 'priest', hm_monk: 'monk', hm_necromancer: 'necromancer', hm_druid: 'druid', hm_bard: 'bard', hm_mimic: 'mimic', hm_artificer: 'artificer', hm_oathsworn: 'oathsworn', hm_twinsoul: 'twinsoul', hm_marshal: 'marshal', hm_hourkeeper: 'hourkeeper', hm_augur: 'augur', hm_deathless: 'deathless', hm_tidecaller: 'tidecaller'
  };
  const BY_KIND: Record<string, string> = {
    craft: 'workshop', smith: 'enhance', shop: 'weapons', apothecary: 'apothecary', auction: 'auction', stable: 'stable', junk: 'junk', gate: 'gate',
    quests: 'board', guild: 'guild', tavern: 'tavern', trainer: 'trainer', master: 'master', grocer: 'grocer', kitchen: 'kitchen', court: 'court', market: 'market', embassy: 'embassy', homes: 'home', plots: 'plots', shipyard: 'shipyard', harbour: 'harbour', bank: 'bank'
  };
  const BY_NPC: Record<string, string> = {
    tilda: 'workshop', brann: 'melee', ysolde: 'ranged', orrin: 'arcane', linnea: 'jewelry', herbalist: 'herbs', weaponsmith: 'weapons', armorer: 'armor', fletcher: 'fletcher', curios: 'curios', toolmaker: 'tools',
    warden: 'warden', arcanist: 'arcanist', ranger: 'ranger', priest: 'priest', monk: 'monk', necromancer: 'necromancer', druid: 'druid', bard: 'bard', mimic: 'mimic', artificer: 'artificer', oathsworn: 'oathsworn', twinsoul: 'twinsoul', marshal: 'marshal', hourkeeper: 'hourkeeper', augur: 'augur', deathless: 'deathless', tidecaller: 'tidecaller', unwritten: 'unwritten'
  };
  /** Colour family per district, so a place's tile says where it belongs. */
  const TINT: Record<string, string> = {
    workshop: '#e0a35a', melee: '#e0a35a', ranged: '#e0a35a', arcane: '#e0a35a', jewelry: '#e0a35a', enhance: '#e0a35a', tools: '#7fc8b8', herbs: '#9cc96b',
    weapons: '#7fc8b8', armor: '#7fc8b8', fletcher: '#7fc8b8', curios: '#7fc8b8', apothecary: '#7fc8b8', auction: '#7fc8b8', stable: '#7fc8b8', junk: '#7fc8b8', grocer: '#7fc8b8', market: '#7fc8b8', bank: '#7fc8b8', embassy: '#e0c06a', kitchen: '#e0a35a',
    warden: '#a99cf0', arcanist: '#a99cf0', ranger: '#a99cf0', priest: '#a99cf0', monk: '#a99cf0', necromancer: '#a99cf0', druid: '#a99cf0', bard: '#a99cf0', mimic: '#a99cf0', artificer: '#a99cf0', oathsworn: '#a99cf0', twinsoul: '#a99cf0', marshal: '#a99cf0', hourkeeper: '#a99cf0', augur: '#a99cf0', deathless: '#a99cf0', tidecaller: '#a99cf0', unwritten: '#a99cf0', trainer: '#a99cf0', master: '#e0b35a', home: '#d8a7a0', plots: '#d8a7a0', guests: '#d8a7a0', court: '#f0c96a'
  };
  /** The icon key of a city place (by id, then the person working there, then its kind). */
  export function placeKey(s: { id: string; kind?: string | null; npc?: string | null }): string {
    return BY_SPOT[s.id] ?? BY_NPC[s.npc ?? ''] ?? BY_KIND[s.kind ?? ''] ?? 'gate';
  }
</script>

<script lang="ts">
  let { spot, name, size = 30 }: { spot?: { id: string; kind?: string | null; npc?: string | null }; name?: string; size?: number } = $props();
  const key = $derived(name ?? (spot ? placeKey(spot) : 'gate'));
</script>

<span class="pi" style="--sz:{size}px;--t:{TINT[key] ?? '#e2c27a'}" aria-hidden="true">
  <svg viewBox="0 0 32 32" width={Math.round(size * 0.74)} height={Math.round(size * 0.74)}>
    {#each P[key] ?? P.gate as d (d)}<path {d} />{/each}
  </svg>
</span>

<style>
  .pi {
    width: var(--sz); height: var(--sz); flex: none; display: inline-grid; place-items: center; border-radius: 8px; vertical-align: middle;
    color: var(--t);
    background: radial-gradient(circle at 35% 30%, color-mix(in srgb, var(--t) 22%, transparent), color-mix(in srgb, var(--t) 6%, #15120e) 72%);
    border: 1px solid color-mix(in srgb, var(--t) 45%, transparent);
  }
  svg { fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; }
</style>
