// What the next release changes on purpose: npm run test:golden does not count these differences. Every rule says why.
//   { in: 'get_my_state' (the function or the table, or a list, or a RegExp), path: /^stats\.crit/ (where in the answer), kind: 'new' (or gone, order, refused, other), scenario: 'fights', why: '…' }
// All parts but `why` may be left out. Empty the list when the release is out: then "before" has these changes too.
export default [
  // 0323
  { in: 'translations', path: /^source$/, scenario: 'the change itself', why: '0323: the English text of a translation is stored a second time only where it differs from the key' },
  { in: 'adventure_log', path: /^$/, kind: 'new', why: '0323: the journal is tidied by about every eighth line, not by each one, so for a while there are some lines more' },
  { in: 'battles', path: /^((hero|h_state|m_state|skill_cds)\.|log\.length$)/, why: '0323: three days after a fight its report goes, and what both sides were like' },
  { in: ['land_economy', 'land_granary', 'settlements'], scenario: 'group_auto', why: '0323: lands where nobody of the builders is about are worked out every 30 minutes instead of every 5; the longer tick brings the same (scenario "minutes" ends alike)' },
  // 0326
  { in: ['zones', 'place_spots', 'zone_paths', 'city_spots'], path: /^$/, kind: 'new', scenario: 'the change itself', why: '0326: places with materials near the capitals and of the higher tiers, and halls of the envoys' },
  { in: 'zones', path: /^name$/, scenario: 'the change itself', why: '0326: a village that had the name of another one is called Duskmoor End' },
  { in: ['sync', 'get_my_state', 'adventure_log'], path: /^(log\[\*\]\.)?body$/, scenario: 'night', why: '0326: the same village in the line about who was carried to its hearth' },
  { in: ['court_tasks', 'court_state', 'court_take', 'court_claim', 'court_drop'], path: /^(tasks\[\*\]\.)?intro$/, why: '0326: tasks of the Court say from which level on the neutral lands count' },
  { in: 'court_state', path: /^tasks\[\*\]\.(id|act|need|sort|title|intro)$/, why: '0326: the Court offers no task about dungeons to a hero without one in reach' },
  { in: 'content_revs', why: '0326 and 0327: the content that is new' },
  { in: ['content_changes', 'combat_tune', 'play_rules'], why: '0326 and 0327: the content and the numbers that are new' },
  // 0327
  { path: /(^|\.)embers$/, kind: 'new', why: '0327: the embers of the day and the hearth chest' },
  { in: 'attack_boss', path: /^now$/, kind: 'new', why: '0327: a blow at the world boss answers with the table of the day' },
  { in: 'play_done', path: /^fp$/, why: '0327: a request says which state it has already, and the embers are a part of that' },
  { in: 'get_city_state', path: /^king$/, kind: 'new', why: "0327: when the next King's Night is" },
  { in: 'play_info', path: /^act(\.length|\[\*\])$/, why: '0327: ember_chest may be a part of a request' },
  { in: 'tick_log', path: /^$/, kind: 'new', why: "0327: the King's Night is a part of the server's minute" },
];
