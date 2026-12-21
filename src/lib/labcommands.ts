// i18n:skip
// v0.31.2: the ready-made orders of the Test lab's "Orders" tab. Each one is a button; some ask for a value or two.
// An order is a short list of scenario steps (see Step in lab.svelte.ts), so buttons, saved scenarios and scripts
// all go the same way. `who` is left out on purpose: the steps act on the ticked heroes.
import type { Step } from './lab.svelte';

export type FieldKind = 'text' | 'number' | 'monster' | 'zone' | 'spot' | 'select';
export interface Field { key: string; label: string; kind: FieldKind; def?: string | number; options?: [string, string][]; hint?: string }
export interface Cmd {
  id: string;
  group: string;
  label: string;
  /** What it does and what it needs, in one line under the button. */
  hint: string;
  fields?: Field[];
  /** How many ticked heroes it needs at least (default 1). */
  min?: number;
  steps: (f: Record<string, string | number>) => Step[];
}

const TURN: [string, string][] = [['attack', 'Attack'], ['guard', 'Defend'], ['skip', 'Skip turn'], ['bandage', 'Bandage'], ['potion', 'Mana potion'], ['retreat', 'Fall back'], ['flee', 'Flee'], ['tick', 'Let the clock run out']];

export const GROUPS = ['Talk', 'Friends', 'Party', 'Fight', 'Duels and PvP', 'Trade', 'Guild', 'Siege', 'Travel', 'Work'];

export const COMMANDS: Cmd[] = [
  // ---- Talk
  { id: 'chat', group: 'Talk', label: 'Say in Global chat', hint: 'Each hero says the line. $self_name, $me_name and $i are filled in per hero. The chat\'s own slow mode applies.',
    fields: [{ key: 'text', label: 'Line', kind: 'text', def: 'Hello, I am $self_name.' }],
    steps: (f) => [{ do: 'order', fn: 'send_chat', args: { p_body: f.text } }] },
  { id: 'party_say', group: 'Talk', label: 'Say in party chat', hint: 'For heroes that are in a party.',
    fields: [{ key: 'text', label: 'Line', kind: 'text', def: 'Ready when you are.' }],
    steps: (f) => [{ do: 'order', fn: 'party_say', args: { p_body: f.text } }] },
  { id: 'guild_say', group: 'Talk', label: 'Say in guild chat', hint: 'For heroes that are in a guild.',
    fields: [{ key: 'text', label: 'Line', kind: 'text', def: 'For the guild!' }],
    steps: (f) => [{ do: 'order', fn: 'guild_say', args: { p_body: f.text } }] },
  { id: 'mail_me', group: 'Talk', label: 'Send me a letter', hint: 'Each hero writes to you. They must stand in a city or village (Move). A letter is delivered after about a minute.',
    fields: [{ key: 'subject', label: 'Subject', kind: 'text', def: 'Greetings from $self_name' }, { key: 'body', label: 'Text', kind: 'text', def: 'A test letter, number $i of $n.' }, { key: 'gold', label: 'Gold inside', kind: 'number', def: 0 }],
    steps: (f) => [{ do: 'order', fn: 'mail_send', args: { p_to: '$me_name', p_subject: f.subject, p_body: f.body, p_gold: Number(f.gold) || 0 } }] },

  // ---- Friends
  { id: 'friend_me', group: 'Friends', label: 'Ask to be my friend', hint: 'Each hero sends you a friend request.',
    steps: () => [{ do: 'order', fn: 'friend_add', args: { p_name: '$me_name' } }] },
  { id: 'friend_them', group: 'Friends', label: 'I befriend them', hint: 'You send each hero a request and they accept at once.',
    steps: () => [{ do: 'me', fn: 'friend_add', args: { p_name: '$each_name' } }, { do: 'step', mode: { answer: true } }] },
  { id: 'answer', group: 'Friends', label: 'Accept whatever waits', hint: 'Party and guild invites, friend requests, duel challenges and trade offers that wait for the ticked heroes.',
    steps: () => [{ do: 'step', mode: { answer: true } }] },

  // ---- Party
  { id: 'party_me', group: 'Party', label: 'Join my party', hint: 'You invite each ticked hero and they accept. Stand in the same place (Move → Bring to me).',
    steps: () => [{ do: 'me', fn: 'party_invite_id', args: { p_char: '$each' } }, { do: 'step', mode: { answer: true } }] },
  { id: 'party_invite_me', group: 'Party', label: 'First one invites me', hint: 'The first ticked hero invites you to its party; the invitation shows on your screen.',
    steps: () => [{ do: 'order', who: 'first:1', fn: 'party_invite_id', args: { p_char: '$me' } }] },
  { id: 'party_own', group: 'Party', label: 'Form a party of their own', hint: 'The first ticked hero invites the rest and they accept.', min: 2,
    steps: () => [{ do: 'order', who: 'first:1', fn: 'party_invite_id', args: { p_char: '$each' }, each: 'rest' }, { do: 'step', who: 'rest', mode: { answer: true } }] },
  { id: 'party_fight', group: 'Party', label: 'Leader starts a party fight', hint: 'The first ticked hero (a party leader) attacks a monster of its place with its party.',
    fields: [{ key: 'monster', label: 'Monster', kind: 'monster' }],
    steps: (f) => [{ do: 'order', who: 'first:1', fn: 'party_start_fight', args: { p_monster: f.monster || '$monster' } }] },
  { id: 'party_leave', group: 'Party', label: 'Leave the party', hint: 'Each ticked hero leaves its party.',
    steps: () => [{ do: 'order', fn: 'party_leave' }] },

  // ---- Fight
  { id: 'fight', group: 'Fight', label: 'Attack a monster', hint: 'Each hero starts a fight in its own place. Leave the monster empty for any monster that lives there.',
    fields: [{ key: 'monster', label: 'Monster', kind: 'monster' }],
    steps: (f) => [{ do: 'order', fn: 'start_fight', args: { p_monster: f.monster || '$monster' } }] },
  { id: 'turn', group: 'Fight', label: 'Take one turn', hint: 'One action in the fight each hero is in. For whole fights use Autopilot.',
    fields: [{ key: 'action', label: 'Action', kind: 'select', options: TURN, def: 'attack' }],
    steps: (f) => [{ do: 'order', fn: 'fight_action', args: { p_action: f.action } }] },
  { id: 'help_call', group: 'Fight', label: 'Call for help', hint: 'A hero in a fight calls; heroes in the place (you too) can then join it.',
    steps: () => [{ do: 'order', fn: 'call_for_help' }] },
  { id: 'help_join', group: 'Fight', label: 'Join the fight that called', hint: 'Each hero joins an open call for help in its place.',
    steps: () => [{ do: 'order', fn: 'join_fight', args: { p_fight: '$fight' } }] },
  { id: 'auto_on', group: 'Fight', label: 'Start Auto-Battle', hint: 'The game\'s own Auto-Battle against a monster (it must be unlocked for the hero: 20 wins).',
    fields: [{ key: 'monster', label: 'Monster', kind: 'monster' }],
    steps: (f) => [{ do: 'order', fn: 'start_auto', args: { p_monster: f.monster || '$monster' } }] },
  { id: 'auto_off', group: 'Fight', label: 'Stop Auto-Battle', hint: '',
    steps: () => [{ do: 'order', fn: 'stop_auto' }] },
  { id: 'boss', group: 'Fight', label: 'Hit the world boss', hint: 'One blow each at the world boss (the game\'s cooldown per hero applies).',
    steps: () => [{ do: 'order', fn: 'attack_boss' }] },

  // ---- Duels and PvP
  { id: 'duel_me', group: 'Duels and PvP', label: 'Challenge me to a duel', hint: 'Each ticked hero challenges you (tick one). Turn on Autopilot → "Take duel turns" to have it fight.',
    fields: [{ key: 'stake', label: 'Stake (gold)', kind: 'number', def: 0 }],
    steps: (f) => [{ do: 'order', fn: 'pvp_challenge', args: { p_target: '$me', p_stake: Number(f.stake) || 0 } }] },
  { id: 'duel_them', group: 'Duels and PvP', label: 'I challenge the first one', hint: 'You challenge the first ticked hero; it accepts.',
    fields: [{ key: 'stake', label: 'Stake (gold)', kind: 'number', def: 0 }],
    steps: (f) => [{ do: 'me', fn: 'pvp_challenge', args: { p_target: '$each', p_stake: Number(f.stake) || 0 }, each: 'first:1' }, { do: 'step', who: 'first:1', mode: { answer: true } }] },
  { id: 'duel_pairs', group: 'Duels and PvP', label: 'Pair off and duel each other', hint: 'Every other ticked hero challenges the next one, who accepts. Use Autopilot to fight the duels out.', min: 2,
    steps: () => [{ do: 'order', who: 'odd', fn: 'pvp_challenge', args: { p_target: '$next', p_stake: 0 } }, { do: 'step', who: 'even', mode: { answer: true } }] },
  { id: 'pvp_attack', group: 'Duels and PvP', label: 'Attack me (open PvP)', hint: 'Each ticked hero attacks you where open PvP allows it.',
    steps: () => [{ do: 'order', fn: 'pvp_attack', args: { p_target: '$me' } }] },
  { id: 'pvp_rob', group: 'Duels and PvP', label: 'Rob me', hint: 'Each ticked hero tries to rob you where the rules allow it.',
    steps: () => [{ do: 'order', fn: 'pvp_rob', args: { p_target: '$me' } }] },
  { id: 'duel_turn', group: 'Duels and PvP', label: 'Take a duel turn', hint: 'One action in the duel each hero is in (when it is its turn).',
    fields: [{ key: 'action', label: 'Action', kind: 'select', options: [['attack', 'Attack'], ['guard', 'Defend'], ['skip', 'Skip'], ['yield', 'Yield']], def: 'attack' }],
    steps: (f) => [{ do: 'order', fn: 'pvp_act', args: { p_id: '$duel', p_action: f.action } }] },

  // ---- Trade
  { id: 'trade_me', group: 'Trade', label: 'Offer me a trade', hint: 'The first ticked hero opens a trade with you (stand in the same place).',
    steps: () => [{ do: 'order', who: 'first:1', fn: 'trade_open', args: { p_char: '$me' } }] },
  { id: 'trade_gold', group: 'Trade', label: 'Put gold in the trade', hint: 'The hero puts gold on its side of the trade that is open.',
    fields: [{ key: 'gold', label: 'Gold', kind: 'number', def: 100 }],
    steps: (f) => [{ do: 'order', fn: 'trade_set', args: { p_trade: '$trade', p_items: [], p_gold: Number(f.gold) || 0 } }] },
  { id: 'trade_ok', group: 'Trade', label: 'Accept the trade', hint: 'The hero accepts what is on the table.',
    steps: () => [{ do: 'order', fn: 'trade_accept', args: { p_trade: '$trade' } }] },
  { id: 'trade_cancel', group: 'Trade', label: 'Cancel the trade', hint: '',
    steps: () => [{ do: 'order', fn: 'trade_cancel', args: { p_trade: '$trade' } }] },

  // ---- Guild
  { id: 'guild_ready', group: 'Guild', label: 'Get ready to found a guild', hint: 'Level 30, 5,000,000 gold, your side, standing at the Hearthmoor guild hall.',
    steps: () => [{ do: 'setup', set: { free: true, level: 30, side: 'mine', gold: 5000000, place: { zone: 'hearthmoor', spot: 'hm_guildhall' }, heal: true } }] },
  { id: 'guild_found', group: 'Guild', label: 'First one founds a guild', hint: 'Needs the step above. The guild is open, so others join without asking.',
    fields: [{ key: 'name', label: 'Guild name (letters)', kind: 'text', def: 'Lab Company' }, { key: 'tag', label: 'Tag (2-4)', kind: 'text', def: 'LAB' }],
    steps: (f) => [
      { do: 'order', who: 'first:1', fn: 'guild_found', args: { p_name: f.name, p_tag: f.tag, p_motto: 'Made in the test lab' } },
      { do: 'order', who: 'first:1', fn: 'guild_settings', args: { p_motto: 'Made in the test lab', p_open: true, p_color: null } },
    ] },
  { id: 'guild_join_first', group: 'Guild', label: 'The rest join the first one\'s guild', hint: 'They must stand at a guild hall (see "Get ready").', min: 2,
    steps: () => [{ do: 'order', who: 'rest', fn: 'guild_request', args: { p_guild: '$first_guild' } }] },
  { id: 'guild_join_mine', group: 'Guild', label: 'Join my guild', hint: 'You invite each ticked hero to your guild and they accept.',
    steps: () => [{ do: 'me', fn: 'guild_invite', args: { p_char: '$each' } }, { do: 'step', mode: { answer: true } }] },
  { id: 'guild_leave', group: 'Guild', label: 'Leave the guild', hint: '',
    steps: () => [{ do: 'order', fn: 'guild_leave' }] },
  // ---- Siege
  { id: 'siege', group: 'Siege', label: 'Leader declares a siege', hint: 'The first ticked hero (a guild officer standing in the land) declares a siege: 1,000 gold, 12 hours of warning, then 2 hours of assault. Leave the land empty for the land they stand in.',
    fields: [{ key: 'region', label: 'Land id (empty: where they stand)', kind: 'text', def: '' }],
    steps: (f) => [{ do: 'order', who: 'first:1', fn: 'siege_declare', args: { p_region: String(f.region ?? '').trim() || '$self_region' } }] },
  { id: 'siege_open', group: 'Siege', label: 'Skip the 12 hours of warning', hint: 'For the ticked heroes and their guilds, so the assault on the walls is open now.',
    steps: () => [{ do: 'warp', secs: 12 * 3600 + 30, guild: true }] },
  { id: 'siege_strike', group: 'Siege', label: 'Strike or mend the walls', hint: 'Besiegers strike, defenders mend. Each hero may do it once a minute; skip 1 minute in Time to do it again at once.',
    steps: () => [{ do: 'order', fn: 'siege_strike' }] },
  { id: 'siege_fast', group: 'Siege', label: 'Bring the walls down now', hint: 'The ticked heroes strike again and again with every minute of breath skipped, until the walls are down or the land is taken.',
    steps: () => [{ do: 'step', mode: { siege: true }, times: 60, skip: 61 }] },
  { id: 'siege_muster', group: 'Siege', label: 'Skip the muster', hint: 'After the walls fall there are 5 minutes before the battle for the land. This skips them for the ticked heroes\' guilds and starts the battle.',
    steps: () => [{ do: 'warp', secs: 5 * 60 + 30, guild: true }, { do: 'order', who: 'first:1', fn: 'siege_state' }] },
  { id: 'siege_truce', group: 'Siege', label: 'End the truce', hint: 'A land cannot be besieged for 24 hours after a siege. This skips a day for the ticked heroes\' guilds, which ends the truce after their own siege.',
    steps: () => [{ do: 'warp', secs: 24 * 3600 + 60, guild: true }] },

  // ---- Travel
  { id: 'travel', group: 'Travel', label: 'Travel by road', hint: 'As players do, with the journey time. To put heroes somewhere at once use Move; to finish a journey use Time.',
    fields: [{ key: 'zone', label: 'Place', kind: 'zone' }],
    steps: (f) => [{ do: 'order', fn: 'travel', args: { p_zone: f.zone } }] },
  { id: 'walk', group: 'Travel', label: 'Walk to a spot in the city', hint: 'For heroes in a city: the smith, the guild hall, the auction house...',
    fields: [{ key: 'spot', label: 'Spot', kind: 'spot' }],
    steps: (f) => [{ do: 'order', fn: 'city_walk', args: { p_spot: f.spot } }] },
  { id: 'travel_cancel', group: 'Travel', label: 'Turn back', hint: 'Cancel the journey.',
    steps: () => [{ do: 'order', fn: 'cancel_travel' }] },

  // ---- Work
  { id: 'gather', group: 'Work', label: 'Gather here', hint: 'For heroes at a gathering place with the right tool.',
    fields: [{ key: 'times', label: 'Times', kind: 'number', def: 5 }],
    steps: (f) => [{ do: 'order', fn: 'gather', args: { p_times: Number(f.times) || 1 } }] },
  { id: 'buy', group: 'Work', label: 'Buy from the shop', hint: 'For heroes standing at a shop that sells the item.',
    fields: [{ key: 'item', label: 'Item id', kind: 'text', def: '' }, { key: 'count', label: 'Count', kind: 'number', def: 1 }],
    steps: (f) => [{ do: 'order', fn: 'buy_item', args: { p_item: f.item, p_count: Number(f.count) || 1 } }] },
  { id: 'auction', group: 'Work', label: 'Put an item up for auction', hint: 'Each hero lists the newest item in its bag (it must stand at an auction house).',
    fields: [{ key: 'price', label: 'Price', kind: 'number', def: 100 }],
    steps: (f) => [{ do: 'order', fn: 'auction_list', args: { p_inventory_id: '$item', p_price: Number(f.price) || 1 } }] },
  { id: 'sync', group: 'Work', label: 'Catch up (as if the player looked)', hint: 'Settles finished journeys, crafts and Auto-Battle for each hero, as opening the game would.',
    steps: () => [{ do: 'order', fn: 'sync' }] },
];
