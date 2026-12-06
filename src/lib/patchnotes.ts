// Newest first. Add an entry for every release and bump "version" in package.json.
// The in-game "What's new" window shows any entries newer than the last one a
// player has seen. Keep CHANGELOG.md in sync (copy the same text).
export interface PatchNote {
  version: string;
  date: string;
  title: string;
  changes: string[];
}

export const PATCH_NOTES: PatchNote[] = [
  {
    version: '0.2.0',
    date: '2026-12-07',
    title: 'Paths of the valley',
    changes: [
      'Paths: at level 5 choose one of three subclasses for your class (9 in total).',
      'Perk trees: earn 1 perk point per level from level 5 and spend it on 7 perks in 4 tiers, capstone at level 20.',
      'New perk effects: lifesteal, double strikes, reflected damage, curses, companions, faster hunts and more.',
      'Auto-battle: after 50 kills, hunt a zone on repeat. You rest automatically when wounded.',
      'The guide explains paths, perks and auto-battle.',
    ],
  },
  {
    version: '0.1.1',
    date: '2026-12-07',
    title: 'A guide for new heroes',
    changes: [
      'New "? Guide" button at the top of the screen: how hunting, stats, builds, gear and the world boss work.',
      'Fixed the game not loading data on the live site.',
    ],
  },
  {
    version: '0.1.0',
    date: '2026-12-07',
    title: 'The thorns awaken',
    changes: [
      'Create a hero: Warden, Arcanist or Ranger.',
      'Hunt in four zones, from Mossy Hollow to the Thornspire Ruins.',
      'Find and equip weapons, armor and trinkets. Sell what you do not need.',
      'Spend 5 stat points per level to shape your build.',
      'World chat and a list of who is online.',
      'The Briar King: a world boss every player fights together. Everyone who hits it shares the reward.',
    ],
  },
];
