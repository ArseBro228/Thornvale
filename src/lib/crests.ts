// v0.18.6: class crests for the Thornweb starts (and anywhere else a class needs a badge).
// Drawn on a 100 x 100 box with round strokes; colour comes from `currentColor`.
export const CRESTS: Record<string, string> = {
  warden: '<path d="M50 14 L80 25 V50 C80 70 66 83 50 89 C34 83 20 70 20 50 V25 Z"/><path d="M50 26 V78 M33 44 H67"/><path d="M30 34 l-4 -4 M70 34 l4 -4 M40 64 l-5 3 M60 64 l5 3" stroke-width="3"/>',
  druid: '<path d="M50 62 V40 M50 46 L38 31 L37 18 M38 31 L27 27 M50 46 L62 31 L63 18 M62 31 L73 27 M44 38 L34 40 M56 38 L66 40"/><path d="M50 60 C38 68 40 82 50 89 C60 82 62 68 50 60 Z"/><path d="M50 64 V86"/>',
  necromancer: '<path d="M32 52 C30 30 70 30 68 52 C68 60 63 62 62 66 V74 H38 V66 C37 62 32 60 32 52 Z"/><circle cx="42" cy="51" r="5"/><circle cx="58" cy="51" r="5"/><path d="M46 74 V68 M50 74 V68 M54 74 V68"/><path d="M20 90 L74 14 M74 14 C88 22 92 38 86 52 C82 38 74 30 62 28"/>',
  arcanist: '<path d="M50 14 C62 30 72 42 68 60 C65 74 57 82 50 84 C43 82 35 74 32 60 C30 48 38 42 43 33 C46 44 52 47 55 41 C57 33 53 24 50 14 Z"/><path d="M50 56 C55 62 56 70 50 76 C44 70 45 62 50 56 Z"/><circle cx="50" cy="50" r="38" stroke-dasharray="3 7" stroke-width="2"/>',
  priest: '<circle cx="50" cy="50" r="13"/><path d="M50 18 V28 M50 72 V82 M18 50 H28 M72 50 H82 M27 27 L34 34 M66 66 L73 73 M73 27 L66 34 M34 66 L27 73"/><path d="M50 42 V58 M43 49 H57" stroke-width="3"/>',
  bard: '<circle cx="50" cy="64" r="19"/><circle cx="50" cy="63" r="5"/><path d="M50 45 V14 M45 16 H55 L57 9 H43 Z M47 22 H53 M47 28 H53"/><path d="M46 82 V46 M54 82 V46" stroke-width="1.6"/>',
  ranger: '<path d="M32 14 Q78 50 32 86"/><path d="M32 14 L32 86" stroke-width="1.6"/><path d="M14 50 H84 M84 50 L73 44 M84 50 L73 56 M14 50 L8 44 M14 50 L8 56 M20 50 L14 44 M20 50 L14 56"/>',
  monk: '<path d="M66 20 A34 34 0 1 1 40 18" stroke-width="7"/><path d="M50 36 C44 44 44 54 50 62 C56 54 56 44 50 36 Z"/><path d="M50 62 C42 58 34 58 30 62 C36 68 44 68 50 62 C56 68 64 68 70 62 C66 58 58 58 50 62"/>',
  wanderer: '<path d="M50 12 L56 44 L88 50 L56 56 L50 88 L44 56 L12 50 L44 44 Z"/><circle cx="50" cy="50" r="7"/><path d="M50 26 L52 48 M74 50 L52 52" stroke-width="1.5"/>',
  // v0.34.7: classes that are still to come
  mimic: '<path d="M20 24 C34 32 66 32 80 24 C82 56 72 78 50 90 C28 78 18 56 20 24 Z"/><path d="M31 47 q9 -9 15 3 M54 50 q6 -12 15 -3 M36 66 q14 13 28 0"/>',
  twinsoul: '<circle cx="50" cy="50" r="27"/><path d="M50 23 C34 36 66 62 50 77"/><path d="M50 23 A27 27 0 0 0 50 77 C66 62 34 36 50 23" fill="currentColor" fill-opacity=".45"/><path d="M16 50 H8 M25 25 L19 19 M25 75 L19 81 M84 40 l4 4 M80 62 l5 1"/>',
  artificer: '<circle cx="50" cy="50" r="25"/><circle cx="50" cy="50" r="9"/><path d="M50 12 V25 M50 75 V88 M12 50 H25 M75 50 H88 M23 23 L32 32 M68 68 L77 77 M77 23 L68 32 M32 68 L23 77" stroke-width="8"/>',
  augur: '<path d="M35 18 H65 V82 H35 Z"/><path d="M41 50 q9 -12 18 0 q-9 12 -18 0"/><circle cx="50" cy="50" r="2.5"/><path d="M27 26 L15 78 L29 82 M73 26 L85 78 L71 82"/>',
  hourkeeper: '<path d="M28 14 H72 M28 86 H72 M34 14 C34 38 49 42 50 50 C51 42 66 38 66 14 M34 86 C34 62 49 58 50 50 C51 58 66 62 66 86"/><path d="M42 78 H58 M50 58 V68"/>',
  deathless: '<path d="M28 84 V42 C28 12 72 12 72 42 V84"/><path d="M16 86 H84"/><path d="M44 72 V56 H56 V72 Z"/><path d="M50 50 C42 43 47 36 50 27 C53 36 58 43 50 50 Z" fill="currentColor" fill-opacity=".45"/><path d="M36 36 l-5 -3 M64 36 l5 -3" stroke-width="2.5"/>',
  tidecaller: '<path d="M50 88 V34"/><path d="M50 14 V34 M30 18 V34 C30 46 70 46 70 34 V18"/><path d="M50 12 l-5 8 h10 z M30 14 l-5 8 h10 z M70 14 l-5 8 h10 z" fill="currentColor"/><path d="M8 66 C16 56 25 56 33 66 S50 76 58 66 S75 56 83 66 S92 72 95 68" /><path d="M14 80 C21 72 28 72 35 80 S50 88 57 80 S71 72 78 80 S86 85 90 82" stroke-width="3" opacity=".7"/>',
  unwritten: '<path d="M84 10 C56 12 40 26 36 52 C62 50 78 36 84 10 Z"/><path d="M84 10 C64 24 48 42 26 80"/><path d="M26 80 l-4 8 8 -4" fill="currentColor"/><path d="M40 88 H52 M60 88 H66 M74 88 H76" stroke-dasharray="none" opacity=".75"/><path d="M14 22 H26 M14 34 H22" stroke-width="3" opacity=".45"/>',
  oathsworn: '<circle cx="50" cy="42" r="21"/><path d="M50 10 V90 M36 70 H64 M44 18 L50 10 L56 18"/>',
  marshal: '<path d="M32 10 V90 M32 16 H78 L67 32 L78 48 H32 M25 90 H39"/><path d="M52 23 l3 6 6 .6 -4.5 4.5 1.4 6 -5.9 -3.2 -5.9 3.2 1.4 -6 -4.5 -4.5 6 -.6z" stroke-width="2.5"/>',
};

/** <symbol> defs for every crest, ids `crest-<class>`. */
export const CREST_DEFS = Object.entries(CRESTS)
  .map(([k, v]) => `<symbol id="crest-${k}" viewBox="0 0 100 100"><g fill="none" stroke="currentColor" stroke-width="4" stroke-linecap="round" stroke-linejoin="round">${v}</g></symbol>`)
  .join('');
