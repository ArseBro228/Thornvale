// v0.25.8: Ukrainian for the group farming update (English, Ukrainian).
export const UI = [
  // Patch notes
  ['Bigger packs for bigger groups', 'Більші зграї для більших загонів'],
  ['Group Auto-Battle: a bigger group draws a bigger pack. For every hero past the first, one more monster of the land answers the call, one per turn from turn 2, with 60% of its health. What they pay is shared by the group, so a bigger group fights longer for a little more each.',
    'Груповий автобій: більший загін приваблює більшу зграю. За кожного героя, крім першого, на поклик відгукується ще один монстр цієї землі, по одному за хід починаючи з 2-го, з 60% здоров’я. Нагорода за них ділиться між загоном, тож більший загін б’ється довше, а кожен отримує трохи більше.'],
  ['Group farming efficiency: in Group Auto-Battle, XP, gold and the chance of an item drop are multiplied by 0.95 for each hero in the group (0.95^n): 90% for two heroes, 86% for three, 77% for five, 60% for ten.',
    'Ефективність групового фарму: у груповому автобою досвід, золото й шанс випадіння предмета множаться на 0,95 за кожного героя в загоні (0,95^n): 90% для двох героїв, 86% для трьох, 77% для п’ятьох, 60% для десяти.'],
  ['Hand-played party fights are not changed.', 'Бої загону вручну не змінилися.'],
  // Group Auto-Battle windows
  ['Your party fights this monster together again and again, by the party fight rules (+75% monster HP per extra hero, a second strike from 3 heroes). A bigger group draws a bigger pack: one more monster comes for every hero past the first. Each hero follows their own group role and strategy, set in the Party panel. It keeps going with everyone offline, until you stop it, fewer than two are left, the group is beaten, or nobody has opened the game for {0} hours.',
    'Твій загін знову й знову б’ється з цим монстром разом, за правилами бою загону (+75% здоров’я монстра за кожного додаткового героя, другий удар від 3 героїв). Більший загін приваблює більшу зграю: за кожного героя, крім першого, приходить ще один монстр. Кожен герой діє за своєю груповою роллю й стратегією, заданими в панелі загону. Бій триває, навіть коли всі офлайн, доки ти його не зупиниш, не лишиться менше двох, загін не буде переможено або ніхто із загону не відкриватиме гру {0} год.'],
  ['Everyone gets their own roll for drops, XP and 75% of the gold, times the group\'s farming efficiency: 0.95 for each hero in the group ({0}% with {1} heroes). The same efficiency lowers the chance of a drop. Each member sees their own share in the Party panel and in their Auto-Battle summaries.',
    'Кожен отримує власний кидок на здобич, досвід і 75% золота, помножені на ефективність фарму загону: 0,95 за кожного героя в загоні ({0}% для {1} героїв). Та сама ефективність знижує шанс випадіння предмета. Кожен учасник бачить свою частку в панелі загону та у своїх підсумках автобою.'],
  ['Changes count from the next fight. Everyone gets the same share whatever their role: XP, 75% of the gold and their own roll for drops, times 0.95 for each hero in the group.',
    'Зміни діють з наступного бою. Кожен отримує однакову частку незалежно від ролі: досвід, 75% золота й власний кидок на здобич, помножені на 0,95 за кожного героя в загоні.'],
  // Guide
  ['<strong>Bigger groups draw bigger packs.</strong> For every hero past the first, one more monster of the land (of the same pack where it has one) answers the call, one per turn from turn 2, with 60% of its health. What they pay is shared by the group (each hero gets their part of 60% of a kill), so a bigger group fights longer for a little more each. This comes on top of any pack the monster brings anyway. Bosses and two-phase monsters come alone.',
    '<strong>Більші загони приваблюють більші зграї.</strong> За кожного героя, крім першого, на поклик відгукується ще один монстр цієї землі (з тієї ж зграї, якщо вона там є), по одному за хід починаючи з 2-го, з 60% здоров’я. Нагорода за них ділиться між загоном (кожен герой отримує свою частину від 60% нагороди за вбивство), тож більший загін б’ється довше, а кожен отримує трохи більше. Це додається до зграї, яку монстр і так може привести. Боси й двофазні монстри приходять самі.'],
  ['<strong>Rewards are the same for every role</strong>: XP, 75% of the gold and your own roll for drops, with your auto-dismantle rules. All three are multiplied by the group\'s <strong>farming efficiency</strong>, 0.95 for each hero in the group (0.95^n): 90% for two heroes, 86% for three, 77% for five, 60% for ten. The run panel shows what each member has earned, and each member gets their own Auto-Battle summary.',
    '<strong>Нагорода однакова для кожної ролі</strong>: досвід, 75% золота й власний кидок на здобич, з твоїми правилами авторозбору. Усе це множиться на <strong>ефективність фарму</strong> загону, 0,95 за кожного героя (0,95^n): 90% для двох героїв, 86% для трьох, 77% для п’ятьох, 60% для десяти. Панель забігу показує, що заробив кожен учасник, і кожен отримує власний підсумок автобою.'],
];

export const CODE = [
  ['l_group_pack_more', 'Загін із {0} героїв приваблює більшу зграю: підходять ще {1}.', 'A group of {0} draws a bigger pack: {1} more are coming.'],
];

export const CONTENT = [];
