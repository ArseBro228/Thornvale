// What the next release changes on purpose: npm run test:golden does not count these differences. Every rule says why.
//   { in: 'get_my_state' (the function or the table, or a list, or a RegExp), path: /^stats\.crit/ (where in the answer), kind: 'new' (or gone, order, refused, other), scenario: 'fights' (or a list), why: '…' }
// All parts but `why` may be left out. Empty the list when the release is out: then "before" has these changes too.
export default [
  // 0322 and 0325
  { in: 'play_gucs', scenario: 'the change itself', why: '0322: one more note a request keeps for itself (what the hero wears)' },
  { in: 'get_city_state', path: /^quests$/, kind: 'order', why: '0325: two quests of one person with the same number stood in the order of the disk; now the id decides' },
  // 0323
  { in: 'translations', path: /^source$/, scenario: 'the change itself', why: '0323: the English text of a translation is stored a second time only where it differs from the key' },
  { in: 'adventure_log', path: /^$/, kind: 'new', why: '0323: the journal is tidied by about every eighth line, not by each one, so for a while there are some lines more' },
  { in: 'battles', path: /^((hero|h_state|m_state|skill_cds)\.|log\.length$)/, why: '0323: three days after a fight its report goes, and what both sides were like' },
  { in: ['land_economy', 'land_granary', 'settlements'], scenario: 'group_auto', why: '0323: lands where nobody of the builders is about are worked out every 30 minutes instead of every 5; the longer tick brings the same (scenario "minutes" ends alike)' },
  // 0324: here the rules change, so dice cannot prove it. That a fight pays the same was counted over thousands of fights, see tests/db/groups_away*.test.mjs
  { scenario: 'group_auto', why: '0324: a group whose players are all away has most of its fights worked out from its latest real ones' },
  { in: 'auto_sessions', path: /^(sample|est$)/, why: '0324: a hero in a group keeps the latest real fights, too, and counts the ones worked out' },
  { in: ['characters', 'inventory', 'adventure_log', 'chat_messages', 'battles', 'monster_records', 'character_consumables', 'party_fights', 'character_resources', 'character_proficiencies', 'auto_sessions', 'hero_combos', 'combo_firsts', 'hero_deeds', 'party_autos', 'character_lore', 'companions', 'news'], scenario: 'guilds', why: '0324: the server stood still for twelve hours in this scenario; the group gets its 1,481 fights of that time instead of losing them' },
  // 0326
  { in: ['zones', 'place_spots', 'zone_paths', 'city_spots'], path: /^$/, kind: 'new', scenario: 'the change itself', why: '0326: places with materials near the capitals and of the higher tiers, and halls of the envoys' },
  { in: 'zones', path: /^name$/, scenario: 'the change itself', why: '0326: a village that had the name of another one is called Duskmoor End' },
  { in: ['sync', 'get_my_state', 'adventure_log'], path: /^(log\[\*\]\.)?body$/, scenario: 'night', why: '0326: the same village in the line about who was carried to its hearth' },
  { in: ['court_tasks', 'court_state', 'court_take', 'court_claim', 'court_drop'], path: /^(tasks\[\*\]\.)?intro$/, why: '0326: tasks of the Court say from which level on the neutral lands count' },
  { in: 'court_state', path: /^tasks\[\*\]\.(id|act|need|sort|title|intro)$/, why: '0326: the Court offers no task about dungeons to a hero without one in reach' },
  { in: 'clime_map', path: /^roads$/, kind: 'new', why: '0326: the weather window says how much the weather shortens a journey' },
  // 0330
  { in: ['monsters', 'item_templates', 'zone_loot', 'monster_loot', 'quests'], path: /^$/, kind: 'new', scenario: 'the change itself', why: '0330: a second hunting place at seven capitals, with its beasts, their loot and its bounty' },
  { in: ['junk_state', 'junk_stock'], why: '0330: the Junk Dealer draws his stock from more kinds of gear' },
  { in: 'get_city_state', path: /^quests\[\*\]\./, why: '0326 and 0330: a board draws its notices from more bounties' },
  { scenario: 'world_boss', in: ['get_my_state', 'inventory', 'adventure_log'], path: /^(inventory\[\*\]\.|log\[\*\]\.body$|body$|bonus\.|item_id$|quality)/, why: '0330: the loot of the world boss is drawn from more kinds of gear' },
  // 0326 and 0327
  { in: 'content_revs', why: '0326 and 0327: the content that is new' },
  { in: ['content_changes', 'combat_tune', 'play_rules'], why: '0326 and 0327: the content and the numbers that are new' },
  // 0327
  { path: /(^|\.)embers$/, kind: 'new', why: '0327: the embers of the day and the hearth chest' },
  { in: 'attack_boss', path: /^now$/, kind: 'new', why: '0327: a blow at the world boss answers with the table of the day' },
  { in: 'play_done', path: /^fp$/, why: '0327: a request says which state it has already, and the embers are a part of that' },
  { in: 'get_city_state', path: /^king$/, kind: 'new', why: "0327: when the next King's Night is" },
  { in: 'play_info', path: /^act(\.length|\[\*\])$/, why: '0327: ember_chest may be a part of a request' },
  { in: 'tick_log', path: /^$/, kind: 'new', why: "0327: the King's Night is a part of the server's minute" },

  // ---- part two: 0333 to 0350 ----
  // New fields and rows
  { in: ['quests', 'story_relics', 'city_spots', 'combat_tune', 'content_changes', 'play_rules'], path: /^$/, scenario: 'the change itself', why: '0337 to 0343: fifteen quests after level 30 with their keepsakes, the surveyor and her table in sixteen cities, the numbers of the orders, and what may travel in a batch' },
  { path: /(^|\.)(title|title_step)$/, kind: 'new', why: '0342: the title a hero wears' },
  { path: /(^|\.)xp_over$/, kind: 'new', why: '0338: experience beyond the last level' },
  { path: /(^|\.)pets\[\*\]\.(id|merc)$/, kind: 'new', why: '0344: which companion it is, for its picture' },
  { in: 'settlement_state', path: /^hire$/, kind: 'new', why: '0350: what a soldier costs' },
  { in: 'auction_my_resources', path: /^(haggle|wants)$/, kind: 'new', why: '0343 and 0350: open orders, and by how much talking lowers a price' },
  { in: 'my_guild', path: /seen_at$/, kind: 'new', why: '0339: when a member was here last, by the day' },
  { in: 'guild_list', path: /\.(seen|leader_name)$/, kind: 'new', why: '0339: who leads a guild and when somebody of it was here' },
  { in: 'play_info', path: /^(act|read)(\.length|\[\*\])$/, why: '0337 to 0343, 0345: new questions, and three doors of old times are gone' },
  { in: 'tick_log', path: /^$/, kind: 'new', why: "0338 and 0343: the ladders and the orders are a part of the server's minute" },
  { in: 'enchant_info', path: /^items$/, kind: 'order', why: 'pieces that are alike stand in the order of the disk' },
  // The words of a language are made with each migration
  { in: ['languages', 'translations', 'translations_gone', 'tr_languages'], why: '0333 to 0350: Ukrainian texts' },
  { in: ['world_boss', 'content_changes', 'play_done'], scenario: ['the change itself', 'batches', 'group_auto', 'guilds', 'minutes'], why: '0345: when the king was measured last. 0338 to 0347: what changed in the content, and which state a request has already' },
  // 0347: six changes of the balance. They change the numbers of nearly every fight. That nothing else in a fight is different was proved with these numbers taken back:
  // then only `merc` above is left in fights, conditions, parties, giants and duels.
  { in: ['monsters', 'skills', 'quests', 'resources'], scenario: 'the change itself', why: '0347: rulers, blessings that strike, notices about rulers, oath relics' },
  { in: 'get_city_state', path: /^quests\[\*\]\.reward_gold$/, why: '0347: a notice about a ruler pays twelve wins' },
  { in: 'embassy_state', path: /^mounts\.length$/, why: '0347: the embassy sells the Pack Mule only' },
  { scenario: ['fights', 'conditions', 'parties', 'giants', 'duels'], why: '0347: the balance of fights, see above' },
  { scenario: 'world_boss', why: '0345: the king measures himself by those who strike him' },
];
