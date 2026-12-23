// v0.36.1: Ukrainian for "A Night's Work": Auto-Battle, Group Auto-Battle and Auto-Gathering while away.
export const UI = [
  // The gathering place
  [' · stopped: the dark took your strength', ' · зупинено: темрява забрала сили'],
  ['After nightfall the dark wears you down here, also while you are away. When it takes the last of your strength, the work ends: you keep what you gathered and wake up by the nearest hearth.',
    'Після настання ночі темрява тут виснажує вас, навіть коли вас немає у грі. Коли вона забере останні сили, робота скінчиться: зібране лишиться у вас, а прокинетеся ви біля найближчого вогнища.'],
  ["The dark takes {0} HP every 5 seconds here while you work. In about {1} it takes the last of your strength and the work ends: you keep what you gathered and wake up by the nearest hearth. A town's own works are safe at any hour.",
    'За роботою темрява забирає тут {0} HP що 5 секунд. Приблизно за {1} вона забере останні сили, і робота скінчиться: зібране лишиться у вас, а прокинетеся ви біля найближчого вогнища. Власні промисли міста безпечні о будь-якій годині.'],
  // Notices
  ['Your Resource Bag is full: gathering stopped.', 'Ваша торба ресурсів повна: збирання зупинено.'],
  ['The dark took the last of your strength: gathering stopped.', 'Темрява забрала останні сили: збирання зупинено.'],
  ['Gathering finished.', 'Збирання завершено.'],
  ['Haul: {0}.', 'Здобич: {0}.'],
  ['Nothing found.', 'Нічого не знайдено.'],
  // The summary of a run
  ['Stopped by the dark: your camp fire could not keep up', 'Зупинено через темряву: табірне вогнище не встигало гоїти'],
  ['You left the group', 'Ви вийшли з групи'],
  ['Too few members left', 'Лишилося замало учасників'],
  ['Nobody came back for 12 hours', 'Ніхто не повернувся за 12 годин'],
  ['the dark was faster than the camp fires', 'темрява виявилася швидшою за табірні вогнища'],
  // Journal
  ['Group Auto-Battle is over: the dark presses in faster than your camp fires can mend you. Fights {0}, won {1}. +{2} XP, +{3} gold for you.',
    'Груповий автобій завершено: темрява тисне швидше, ніж ваші табірні вогнища встигають вас гоїти. Боїв {0}, перемог {1}. Вам +{2} досвіду, +{3} золота.'],
  ['The dark takes the last of your strength while you work.', 'Темрява забирає останні сили просто за роботою.'],
  // Guide
  ['The run <strong>ends</strong> when the leader stops it, when fewer than two members are left, when the group is beaten (unless the leader ticked "keep going"), when the dark presses in faster than the camp fires can mend you (v0.36.1: the group heals as slowly beyond the hearth-light as a hero alone), or when nobody of the group has opened the game for 12 hours. Any member can leave on their own; leaving the party leaves the run too.',
    'Похід <strong>закінчується</strong>, коли його зупиняє лідер, коли лишається менше двох учасників, коли групу розбито (якщо лідер не позначив «продовжувати»), коли темрява тисне швидше, ніж табірні вогнища встигають вас гоїти (v0.36.1: поза світлом вогнища група гоїться так само повільно, як і герой наодинці), або коли ніхто з групи не відкривав гру 12 годин. Кожен учасник може вийти сам; хто виходить із загону, виходить і з походу.'],
  ['<strong>Auto-eat.</strong> A switch on the Eat & drink tab. With it on, when a fight starts and no meal is working you eat the strongest meal in your Larder, and when you start gathering with no drink working, the strongest drink. Auto-Battle eats too, also while you are away: each meal works for the hours it lasts (v0.36.1). It is off until you turn it on.',
    "<strong>Автоїжа.</strong> Перемикач на вкладці «Їжа й напої». Коли він увімкнений і бій починається без діючої страви, ви з'їдаєте найсильнішу страву з Комори, а коли починаєте збирати без діючого напою, випиваєте найсильніший напій. Автобій теж їсть, навіть коли вас немає у грі: кожна страва діє стільки годин, на скільки її вистачає (v0.36.1). Вимкнено, доки ви не ввімкнете."],
  ["<strong>Every hour counts as it was</strong> (v0.36.1): rain and drinks help for as long as they lasted, and out in the wild the night does what it always does. When the dark takes the last of your strength, the work ends there. You keep what you gathered, and the lamp-wardens carry you to the nearest hearth for nothing. For a whole night of work, choose a town's own works or a guild's works: they are safe at any hour.",
    '<strong>Кожна година рахується такою, якою була</strong> (v0.36.1): дощ і напої допомагають стільки, скільки тривали, а в дикій місцевості ніч робить те, що й завжди. Коли темрява забирає останні сили, робота на цьому закінчується. Зібране лишається у вас, а ліхтарники безкоштовно несуть вас до найближчого вогнища. Щоб працювати цілу ніч, обирайте власні промисли міста чи промисли гільдії: вони безпечні о будь-якій годині.'],
  // Patch notes
  ["A Night's Work", 'Нічна робота'],
  ['Auto-Battle, Group Auto-Battle and Auto-Gathering were taken apart and checked with all eighteen classes. The time you are away is now worked out hour by hour, each hour as it really was.',
    'Автобій, груповий автобій та автозбирання розібрано до гвинтика й перевірено з усіма вісімнадцятьма класами. Час вашої відсутності тепер вираховується година за годиною, і кожна година така, якою була насправді.'],
  ['Auto-Battle: combos, blows taken and broken Poise count for your growing nodes. Until today most of them were lost. A Mimic learns new Echoes in Auto-Battle too.',
    'Автобій: комбо, отримані удари й зламана стійка зараховуються вашим вузлам, що ростуть. Досі більшість із них губилася. Мімік тепер і в автобої вчить нові Відлуння.'],
  ["Auto-Battle: a long night of a Necromancer or a Deathless is worked out in seconds, like everybody else's. Until today it was replayed blow by blow when you came back.",
    'Автобій: довга ніч Некроманта чи Безсмертного вираховується за лічені секунди, як і в усіх. Досі після вашого повернення її відтворювали удар за ударом.'],
  ['Meals and drinks work for the hours they last, also while you are away. Until today an evening meal did nothing for the night, and with Auto-eat one breakfast fed all of it.',
    'Страви й напої діють стільки годин, на скільки їх вистачає, навіть коли вас немає у грі. Досі вечеря нічого не давала на ніч, а з автоїжею одного сніданку вистачало на всю.'],
  ['Auto-Gathering: weather, drinks and ambushes count hour by hour, not as they are when you come back.',
    'Автозбирання: погода, напої й засідки рахуються година за годиною, а не такими, якими є на мить вашого повернення.'],
  ["Auto-Gathering in the wild: the dark now does what the guide always said, also while you are away. When it takes the last of your strength, the work ends. You keep what you gathered, and the lamp-wardens carry you to the nearest hearth for nothing. A town's own works and a guild's works are safe all night.",
    'Автозбирання в дикій місцевості: темрява тепер робить те, що завжди обіцяв довідник, навіть коли вас немає у грі. Коли вона забирає останні сили, робота закінчується. Зібране лишається у вас, а ліхтарники безкоштовно несуть вас до найближчого вогнища. Власні промисли міста й промисли гільдії безпечні всю ніч.'],
  ['The gathering panel warns you about the night, and in the dark it tells you how long your strength will last.',
    'Панель збирання попереджає про ніч, а в темряві показує, на скільки вам вистачить сил.'],
  ['Group Auto-Battle: beyond the hearth-light a group rests as slowly as a hero alone. When no camp fire can keep up with the dark, the run ends and says so.',
    'Груповий автобій: поза світлом вогнища група відпочиває так само повільно, як і герой наодинці. Коли жодне табірне вогнище не встигає за темрявою, похід закінчується і пояснює чому.'],
  ['The Auto-Battle summary shows when a run really ended, and why. A group\'s finished run no longer says "Still running".',
    'Підсумок автобою показує, коли похід справді закінчився і чому. Завершений груповий похід більше не пише «Ще триває».'],
  ['Fights are worked out faster, most of all for groups and for heroes with many skills.',
    'Бої вираховуються швидше, найбільше для груп і для героїв із багатьма вміннями.'],
];
export const CODE = [];
export const CONTENT = [];
