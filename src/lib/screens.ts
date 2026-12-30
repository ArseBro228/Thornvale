// v0.40.1: every screen and window that has a file of its own, fetched when it is first opened (lazy.ts). To add one: a line here,
// and `const Name = lazy('Name');` where it is used, instead of the import. One plain import of the same component
// anywhere puts it back into the start download; tests/unit/screens.test.ts notices.
//
// Why one list, imported by main.ts alone: a file names the files it loads, and those names change with their content. With the
// import() calls spread over the screens, a changed word in the Guild also renamed the City and the App. Now it renames
// the Guild and main.js. (Everybody else takes the type from here, never the list.)
//
// The names are for the report about a crash, not for players: i18n:skip
import type { Screen } from './screenlist';

export const SCREENS = {
  // before the game
  NewPassword: { get: () => import('../components/NewPassword.svelte'), name: 'New password' },
  CreateHero: { get: () => import('../components/CreateHero.svelte'), name: 'New hero' },
  RacePicker: { get: () => import('../components/RacePicker.svelte'), name: 'Race choice', window: true },
  SidePicker: { get: () => import('../components/SidePicker.svelte'), name: 'Banner choice', window: true },
  ClassChooser: { get: () => import('../components/ClassChooser.svelte'), name: 'Class choice', window: true },
  // the tabs
  QuestLog: { get: () => import('../components/QuestLog.svelte'), name: 'Quests' },
  Hero: { get: () => import('../components/Hero.svelte'), name: 'Hero' },
  Skills: { get: () => import('../components/Skills.svelte'), name: 'Skills' },
  SkillTree: { get: () => import('../components/SkillTree.svelte'), name: 'Skill tree' },
  ComboBook: { get: () => import('../components/ComboBook.svelte'), name: 'Combo book' },
  Guild: { get: () => import('../components/Guild.svelte'), name: 'Guild' },
  Social: { get: () => import('../components/Social.svelte'), name: 'Social' },
  Boss: { get: () => import('../components/Boss.svelte'), name: 'Boss' },
  Admin: { get: () => import('../components/Admin.svelte'), name: 'Admin' },
  AdminLab: { get: () => import('../components/AdminLab.svelte'), name: 'Test lab' },
  // the windows
  WhatsNew: { get: () => import('../components/WhatsNew.svelte'), name: "What's new", window: true },
  Guide: { get: () => import('../components/Guide.svelte'), name: 'Guide', window: true },
  GuideRu: { get: () => import('../components/GuideRu.svelte'), name: 'Guide (Russian)', window: true },
  AccountData: { get: () => import('../components/AccountData.svelte'), name: 'Account and data' },
  Settings: { get: () => import('../components/Settings.svelte'), name: 'Settings', window: true },
  Support: { get: () => import('../components/Support.svelte'), name: 'Support', window: true },
  Pouch: { get: () => import('../components/Pouch.svelte'), name: 'Pouch', window: true },
  CookCamp: { get: () => import('../components/CookCamp.svelte'), name: 'Cooking and camp', window: true },
  SkyWindow: { get: () => import('../components/SkyWindow.svelte'), name: 'Sky', window: true },
  HeroLook: { get: () => import('../components/HeroLook.svelte'), name: 'Hero look', window: true },
  Deeds: { get: () => import('../components/Deeds.svelte'), name: 'Feats' },
  ShownPiece: { get: () => import('../components/ShownPiece.svelte'), name: 'Shown piece', window: true },
  Ladders: { get: () => import('../components/Ladders.svelte'), name: 'Hall of Names', window: true },
  CompareCard: { get: () => import('../components/CompareCard.svelte'), name: 'Item card', window: true, quiet: true },
  AutoDismantleSheet: { get: () => import('../components/AutoDismantleSheet.svelte'), name: 'Auto-Dismantle', window: true },
  // windows that open by themselves
  StoryScene: { get: () => import('../components/StoryScene.svelte'), name: 'Story scene', window: true, quiet: true },
  RiversNight: { get: () => import('../components/RiversNight.svelte'), name: 'The night the rivers came back', window: true, quiet: true },
  DialogueWindow: { get: () => import('../components/DialogueWindow.svelte'), name: 'Conversation', window: true },
  TradeWindow: { get: () => import('../components/TradeWindow.svelte'), name: 'Trade', window: true, quiet: true },
  PvpArena: { get: () => import('../components/PvpArena.svelte'), name: 'Duel', window: true, quiet: true },
  SeaBattle: { get: () => import('../components/SeaBattle.svelte'), name: 'Sea battle', window: true, quiet: true },
  // on the map
  Fight: { get: () => import('../components/Fight.svelte'), name: 'Fight' },
  AutoSetup: { get: () => import('../components/AutoSetup.svelte'), name: 'Auto-Battle', window: true },
  GroupAutoSetup: { get: () => import('../components/GroupAutoSetup.svelte'), name: 'Group Auto-Battle', window: true },
  MonsterInfo: { get: () => import('../components/MonsterInfo.svelte'), name: 'Monster', window: true },
  SeaPanel: { get: () => import('../components/SeaPanel.svelte'), name: 'Sea' },
  SiegePanel: { get: () => import('../components/SiegePanel.svelte'), name: 'Siege' },
  SettlementsPanel: { get: () => import('../components/SettlementsPanel.svelte'), name: 'Settlements' },
  SettlementInside: { get: () => import('../components/SettlementInside.svelte'), name: 'Settlement' },
  WorldNews: { get: () => import('../components/WorldNews.svelte'), name: 'World news' },
  // the city
  City: { get: () => import('../components/City.svelte'), name: 'City' },
  Workshop: { get: () => import('../components/Workshop.svelte'), name: 'Workshop' },
  Stable: { get: () => import('../components/Stable.svelte'), name: 'Stable' },
  Tavern: { get: () => import('../components/Tavern.svelte'), name: 'Tavern' },
  Shop: { get: () => import('../components/Shop.svelte'), name: 'Shop' },
  AuctionHouse: { get: () => import('../components/AuctionHouse.svelte'), name: 'Auction house' },
  Wanted: { get: () => import('../components/Wanted.svelte'), name: 'Wanted goods' },
  JunkDealer: { get: () => import('../components/JunkDealer.svelte'), name: 'Junk dealer' },
  Grocer: { get: () => import('../components/Grocer.svelte'), name: 'Grocer' },
  TradePost: { get: () => import('../components/TradePost.svelte'), name: 'Trading post' },
  BoardList: { get: () => import('../components/BoardList.svelte'), name: 'Bounty board' },
  Kitchen: { get: () => import('../components/Kitchen.svelte'), name: 'Kitchen' },
  RoyalCourt: { get: () => import('../components/RoyalCourt.svelte'), name: 'Royal court' },
  Embassy: { get: () => import('../components/Embassy.svelte'), name: 'Embassy' },
  Bank: { get: () => import('../components/Bank.svelte'), name: 'Bank' },
  HomeStreet: { get: () => import('../components/HomeStreet.svelte'), name: 'Homes' },
  CraftRow: { get: () => import('../components/CraftRow.svelte'), name: 'Craft row' },
  Shipyard: { get: () => import('../components/Shipyard.svelte'), name: 'Shipyard' },
  Harbour: { get: () => import('../components/Harbour.svelte'), name: 'Harbour' },
  Charters: { get: () => import('../components/Charters.svelte'), name: 'Charters' },
  SiegeEngines: { get: () => import('../components/SiegeEngines.svelte'), name: 'Siege engines' },
  Trainings: { get: () => import('../components/Trainings.svelte'), name: 'Trainings' },
  Enchanting: { get: () => import('../components/Enchanting.svelte'), name: 'Enchanting' },
  Runes: { get: () => import('../components/Runes.svelte'), name: 'Runes' },
  CityWorks: { get: () => import('../components/CityWorks.svelte'), name: 'City works' },
  FallenBoard: { get: () => import('../components/FallenBoard.svelte'), name: 'The fallen' },
} satisfies Record<string, Screen>;

export type Screens = typeof SCREENS;
export type ScreenName = keyof Screens;
