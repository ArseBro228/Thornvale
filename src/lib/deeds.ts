// The ten deeds of the Day's Embers, what comes later, and the calendar entry of the King's Night. Free of Svelte so tests can import it; the
// ways to the deeds are in embers.svelte.ts.

export type DeedId = 'king' | 'gather' | 'cook' | 'make' | 'town' | 'bounty' | 'court' | 'own' | 'ruler' | 'company';
export interface Deed { id: DeedId; /** ember_bit() on the server */ bit: number; icon: string; name: string; /** how, in one line */ hint: string }
/** The quick ones first: of two that are equally near the panel names the first. */
export const DEEDS: Deed[] = [
  { id: 'king', bit: 128, icon: '🗡️', name: 'Strike the Briar King', hint: 'One strike is enough, from wherever you are.' },
  { id: 'bounty', bit: 1, icon: '📌', name: 'Answer a bounty', hint: 'Take one from a Bounty board, do it and hand it in.' },
  { id: 'gather', bit: 32, icon: '🌿', name: 'Gather something', hint: 'Ore, wood, herbs or fish. A try counts, too.' },
  { id: 'make', bit: 8, icon: '🔨', name: 'Make something', hint: 'Anything, at any workbench.' },
  { id: 'cook', bit: 16, icon: '🍲', name: 'Cook something', hint: 'One pot, from wherever you are.' },
  { id: 'town', bit: 64, icon: '📦', name: 'Fill an order of a town', hint: 'Every workshop has two orders for you.' },
  { id: 'court', bit: 2, icon: '👑', name: 'Hand in a court task', hint: 'The court of your banner always has some.' },
  { id: 'own', bit: 512, icon: '⚖️', name: 'Learn a passive or trade', hint: 'A node of the skill tree, or one thing bought or sold at the auction house.' },
  { id: 'ruler', bit: 4, icon: '💀', name: 'Beat a boss or a floor guardian', hint: 'Many places have a boss, and every floor of a dungeon its guardian. Any level counts.' },
  { id: 'company', bit: 256, icon: '🤝', name: 'Fight beside or against another hero', hint: 'In a party, or in a friendly duel.' },
];

/** What is worth coming back for, the soonest first. */
export interface Later { what: 'deeds' | 'king' | 'leviathan'; at: number }
const SIX_HOURS = 21600_000;
/** The Leviathan comes up at the beginning of every six hours (leviathan_no() on the server). */
export const leviathanAt = (now: number) => (Math.floor(now / SIX_HOURS) + 1) * SIX_HOURS;
export function laterOn(now: number, o: { /** when today's deeds begin anew; left out while the ember is not lit */ day?: number; night?: number; sea?: boolean }): Later[] {
  const all: Later[] = [];
  if (o.day) all.push({ what: 'deeds', at: o.day });
  if (o.night) all.push({ what: 'king', at: o.night });
  if (o.sea) all.push({ what: 'leviathan', at: leviathanAt(now) });
  return all.filter((x) => x.at > now).sort((a, b) => a.at - b.at);
}
