// v0.25.6: Ukrainian for the battle-for-the-land fixes (English, Ukrainian).
export const UI = [
  // Patch notes
  ['Battle for the land fixes', 'Виправлення битви за землю'],
  ['The battle for the land: soldiers, ballistae, beasts and heroes on instinct no longer all pile onto the weakest besieger. Each picks a foe that few of its side are fighting yet and keeps at it until it falls. Ballistae aim at enemy engines and companies, soldiers and beasts at the heroes in front of them.',
    'Битва за землю: солдати, балісти, звірі й герої на інстинкті більше не накидаються всі разом на найслабшого облоговця. Кожен обирає ворога, з яким б’ється мало хто з його боку, і не відступає, доки той не впаде. Балісти цілять у ворожі машини й роти, солдати та звірі — у героїв перед собою.'],
  ['Heroes now strike soldiers, ballistae and beasts at 75% instead of the 45% meant for fights between heroes. Garrisons and siege engines hit as hard as before.',
    'Герої тепер б’ють солдатів, балісти й звірів на 75% замість 45%, призначених для боїв між героями. Гарнізони й облогові машини б’ють так само сильно, як і раніше.'],
  ['Ballistae still standing when the battle for the land ends go back to their guild\'s armoury. The battle report shows which came back and which were destroyed.',
    'Балісти, що вціліли до кінця битви за землю, повертаються до арсеналу своєї гільдії. Звіт про битву показує, які повернулися, а які знищено.'],
  ['The siege panel now shows when the walls are burning after a fire pot, when the Bastion Crystal holds the garrison and when a trebuchet has already struck.',
    'Панель облоги тепер показує, коли мури горять після вогняного горщика, коли Кристал бастіону тримає гарнізон і коли требушет уже вдарив.'],
  // Siege panel
  ['A fire pot set the walls burning: the defenders\' repairs are halved while they burn.',
    'Вогняний горщик підпалив мури: поки вони горять, ремонти захисників удвічі слабші.'],
  ['🔥 The walls are burning: repairs halved for {0}', '🔥 Мури горять: ремонти вдвічі слабші ще {0}'],
  ['The defenders\' Bastion Crystal: the garrison cannot drop below a tenth while it holds. Once per siege.',
    'Кристал бастіону захисників: поки він тримає, гарнізон не впаде нижче десятої частини. Раз за облогу.'],
  ['💎 Bastion Crystal holds the garrison at a tenth for {0}', '💎 Кристал бастіону тримає гарнізон на десятій частині ще {0}'],
  ['The defenders\' Bastion Crystal has held once in this siege. It will not hold again.',
    'Кристал бастіону захисників уже втримав мури в цій облозі. Удруге він не втримає.'],
  ['💎 Bastion Crystal spent', '💎 Кристал бастіону вичерпано'],
  ['A trebuchet can strike only once per siege.', 'Требушет може вдарити лише раз за облогу.'],
  ['🪨 Trebuchet fired: no more trebuchet strikes in this siege', '🪨 Требушет уже вдарив: у цій облозі більше ударів требушетом не буде'],
  ['Up to 3 join each battle for the land as companies. Those still standing come back to the armoury.',
    'До 3 стають ротами в кожній битві за землю. Ті, що вціліли, повертаються до арсеналу.'],
  // Battle report
  ['back in the armoury', 'повернулася до арсеналу'],
  ['destroyed', 'знищено'],
  ['{0} ballistae of [{1}] go back to the guild armoury.', '{0} баліст [{1}] повертаються до арсеналу гільдії.'],
  ['A ballista of [{0}] goes back to the guild armoury.', 'Баліста [{0}] повертається до арсеналу гільдії.'],
  // Guide
  ['<strong>Siege engines</strong> go to the guild armoury. Woodworking specialists build battering rams, ballistae and trebuchets at the Woodworking Master; Alchemy specialists brew fire pots at the Alchemy Master. In an assault any member can strike with a ram (adds 3% of the garrison) or throw a fire pot (a 50% stronger strike). A trebuchet strikes 8% off a garrison from a neighbouring land, once per siege. Up to 3 ballistae of each side join the battle for the land as companies; those still standing when it ends go back to the armoury. The siege panel shows when the walls are burning, when the Bastion Crystal holds and when a trebuchet has struck.',
    '<strong>Облогові машини</strong> йдуть до арсеналу гільдії. Фахівці деревообробки будують тарани, балісти й требушети в Майстра деревообробки; фахівці алхімії варять вогняні горщики в Майстра алхімії. Під час штурму будь-хто з гільдії може вдарити тараном (додає 3% гарнізону) або кинути вогняний горщик (удар на 50% сильніший). Требушет знімає 8% гарнізону з сусідньої землі, раз за облогу. До 3 баліст кожної сторони стають ротами в битві за землю; ті, що вціліли до її кінця, повертаються до арсеналу. Панель облоги показує, коли мури горять, коли тримає Кристал бастіону і коли вже вдарив требушет.'],
  ['<strong>Garrison companies</strong> act at once on their turn, played by the server. A company has the HP of all its soldiers; each soldier has 8% of the HP and 35% of the attack of the land\'s guard (Castles raise the HP, Archer Towers the damage). It strikes with as many soldiers as can reach: 2 per standing enemy hero, shared among the companies. <strong>Ballistae</strong> and caught beasts fight the same way, as companies of one.',
    '<strong>Роти гарнізону</strong> діють одразу у свій хід, ними керує сервер. Рота має здоров’я всіх своїх солдатів; кожен солдат має 8% здоров’я і 35% атаки вартового землі (Замки додають здоров’я, Лучницькі вежі — шкоду). Рота б’є стількома солдатами, скільки дотягується: по 2 на кожного ворожого героя на ногах, поділені між ротами. <strong>Балісти</strong> й спіймані звірі б’ються так само, як роти з одного вояка.'],
  ['<strong>Who the server\'s fighters strike.</strong> Companies, ballistae, beasts and heroes on instinct spread out: each picks a foe few of its side are fighting yet and keeps at it until it falls. Soldiers and beasts go for the heroes in front of them, ballistae for enemy engines and companies, heroes on instinct for wounded foes.',
    '<strong>Кого б’ють бійці сервера.</strong> Роти, балісти, звірі й герої на інстинкті розходяться: кожен обирає ворога, з яким б’ється ще мало хто з його боку, і не відступає, доки той не впаде. Солдати й звірі йдуть на героїв перед собою, балісти — на ворожі машини й роти, герої на інстинкті — на поранених ворогів.'],
  ['<strong>On instinct.</strong> A hero who is away when the battle begins, or lets the clock run out three turns in a row, is played by the server: it heals when low and otherwise uses its hardest-hitting skill on its foe. Press <strong>Take command</strong> to play again, or <strong>Fight on instinct</strong> to hand your hero over. A single missed turn is played on instinct with plain attacks. <strong>Leave the field</strong> takes you out of the battle for good.',
    '<strong>На інстинкті.</strong> Героєм, якого немає на початку битви або який тричі поспіль пропустив хід, грає сервер: лікується, коли здоров’я мало, а інакше б’є свого ворога найсильнішим умінням. Натисни <strong>Взяти командування</strong>, щоб знову грати самому, або <strong>Битися на інстинкті</strong>, щоб передати героя серверу. Один пропущений хід грається на інстинкті звичайними атаками. <strong>Покинути поле</strong> назавжди виводить тебе з битви.'],
  ['<strong>Damage</strong> follows the ring\'s rules: hits are scaled down with level (heals and shields by half), so a fight lasts many rounds. Heroes strike soldiers, ballistae and beasts harder than they strike each other (75% instead of 45% at higher levels).',
    '<strong>Шкода</strong> йде за правилами арени: удари зменшуються з рівнем (лікування й щити — наполовину), тож бій триває багато раундів. Солдатів, балісти й звірів герої б’ють сильніше, ніж одне одного (75% замість 45% на вищих рівнях).'],
];
export const CODE = [];
export const CONTENT = [];
