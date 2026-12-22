// v0.22.15: the beginner story of Hearthmoor Isle, as the client shows it: chapters, which quests carry the story
// and which are errands, and what each one teaches. The quests themselves live on the server (quests.id story_*).
import { trObj } from './i18n/index.svelte';

export interface StoryMeta {
  chapter: number;
  /** Part of the story chain (the rest are errands: first tries of one thing each). */
  main: boolean;
  /** What it teaches, in two or three words. */
  learn: string;
  icon: string;
  /** Where to go. */
  tip: string;
}

export const CHAPTERS: { n: number; name: string }[] = trObj([
  { n: 1, name: 'Washed ashore' },
  { n: 2, name: 'The Watch takes you in' },
  { n: 3, name: 'Letters in green wax' },
  { n: 4, name: 'Into the Deep' },
  { n: 5, name: 'The Hearth Moot' },
]);

export const STORY: Record<string, StoryMeta> = trObj({
  story_wreck: { chapter: 1, main: true, learn: 'Combat', icon: '⚔', tip: 'Fight at the Wreck of the Gull, then hand it in at the Watch house in Hearthmoor.' },
  story_clothes: { chapter: 1, main: true, learn: 'Gear', icon: '🛡', tip: 'Hero tab: put on anything from your bag.' },
  story_people: { chapter: 1, main: true, learn: 'Townsfolk', icon: '💬', tip: 'Open the People tab of any place in Hearthmoor and talk to whoever stands there.' },
  story_flotsam: { chapter: 1, main: false, learn: 'Hunting', icon: '🦀', tip: 'Nell Gannet walks the tideline at the Wreck of the Gull.' },
  story_fish: { chapter: 1, main: false, learn: 'Fishing', icon: '🎣', tip: 'Corwin Salt sits on the Hearthmoor Isle Shore.' },

  story_calling: { chapter: 2, main: true, learn: 'Class', icon: '🏛', tip: 'The Class Masters district: every trainer takes recruits from level 1.' },
  story_market: { chapter: 2, main: true, learn: 'Selling', icon: '🪙', tip: 'The Junk Dealer is in the Shops district of Hearthmoor.' },
  story_shop: { chapter: 2, main: true, learn: 'Shops', icon: '🛒', tip: 'Any shop in the Shops district.' },
  story_mill: { chapter: 2, main: true, learn: 'Hunting lands', icon: '🗺', tip: 'Millbrook is a land of its own on the isle: walk there on the map.' },
  story_teller: { chapter: 2, main: true, learn: 'Levels', icon: '⭐', tip: 'Every win and every quest gives experience.' },
  story_auto: { chapter: 2, main: false, learn: 'Auto-Battle', icon: '⟳', tip: 'Pell Rooke keeps the Bounty board in the Central Square.' },
  story_points: { chapter: 2, main: false, learn: 'Attributes', icon: '💪', tip: 'Tobin Ashgrove sits by the City gate.' },
  story_salvage: { chapter: 2, main: false, learn: 'Dismantling', icon: '♻', tip: 'Dunmar works at the Enhancement Center.' },
  story_skill: { chapter: 2, main: false, learn: 'Skill tree', icon: '✦', tip: 'Marshal Hedda Strand trains Wardens in the Class Masters district.' },

  story_seal: { chapter: 3, main: true, learn: 'The story', icon: '📜', tip: 'The Whisperwood lies on the isle, a short walk from Hearthmoor.' },
  story_gather: { chapter: 3, main: true, learn: 'Gathering', icon: '🌿', tip: 'The herb glade, timberwood, diggings and Shore of the Vale are safe to work.' },
  story_craft: { chapter: 3, main: true, learn: 'Crafting', icon: '🔨', tip: 'The Workshops district, or the bench at the Herb Garden.' },
  story_cook: { chapter: 3, main: false, learn: 'Cooking', icon: '🍲', tip: 'Cook Ambrose Tallow runs the Kitchen in Hearthmoor.' },
  story_wild: { chapter: 3, main: false, learn: 'Resource sites', icon: '☠', tip: 'Ada Hollin keeps the Hollin Fields, in Hollin Farm.' },
  story_bounty: { chapter: 3, main: false, learn: 'Bounties', icon: '📌', tip: 'Pell Rooke, at the Bounty board.' },

  story_deep: { chapter: 4, main: true, learn: 'Dungeons', icon: '🕳', tip: 'The Gnawed Deep opens off the Old Quarry Road.' },
  story_company: { chapter: 4, main: false, learn: 'Parties', icon: '👥', tip: 'Marda Fenn keeps the Thorn & Tankard in the Central Square.' },
  story_deep2: { chapter: 4, main: false, learn: 'Dungeon floors', icon: '🕯', tip: 'Ebb Cotter sits at the Quarry Cut, by the mouth of the Deep.' },

  story_envoys: { chapter: 5, main: true, learn: 'Duels, mail, upgrades', icon: '🤝', tip: 'The Watch house in Hearthmoor.' },
  story_moot: { chapter: 5, main: true, learn: 'Bosses', icon: '💀', tip: 'The assassin hides in Mossy Hollow.' },
  story_banner: { chapter: 5, main: true, learn: 'Kingdoms', icon: '⚓', tip: 'Osric Harrow at the Harbour of Hearthmoor.' },
  story_auction: { chapter: 5, main: false, learn: 'Auction house', icon: '⚖', tip: 'Orsolya keeps the auction house in Hearthmoor.' },
});

export const isStory = (id: string) => id.startsWith('story_') && id in STORY;
export const chapterName = (n: number) => CHAPTERS.find((c) => c.n === n)?.name ?? '';
