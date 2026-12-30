// v0.39.0: how a piece of gear looks: its drawing, its colors, how ornate it is. One answer for the bag, the shops, the auction, the workshops and the mannequin.
import { inked, mixed, type Ink, type Picture } from './artkit';
import type { Dressed } from './dollart';
import { artHere, drawing } from './gearart.svelte';
import { heartOf } from './hearts';
import { baseId, plainKey } from './plainkey';
import { SHAPES } from './shapesdata';
import { artColors, bodyFamily, GEM_COLOR, isJewel, matColor, temperOf } from './temper';
import { itemTier, type ItemTemplate } from './types';

type Piece = Pick<ItemTemplate, 'id' | 'slot' | 'name'> & Partial<ItemTemplate>;
/** Anything that has a piece in it: a row of the bag, an offer of the auction, a gift in a letter. */
export interface Owned { item: Piece; temper?: string | null; heart?: string | null; rarity?: string | null }

const has = (id: string) => SHAPES.some((s) => s.id === id);
const FAMILY: Record<string, string[]> = {};
for (const s of SHAPES) (FAMILY[s.family] ??= []).push(s.id);

/** Named pieces (finds, relics, the gear of a monster) are not made in a shape, but their names speak of one. By kind; the first word that fits wins. A list means: one of these, always the same for the same piece. */
const SAYS: Record<string, [RegExp, string | string[]][]> = {
  slash1: [[/sabre|scimitar|shashka/, 'sabre'], [/cutlass|machete/, 'cutlass'], [/axe|hatchet/, 'axe'], [/falchion|cleaver|chopper/, 'falchion'], [/broad|backsword/, 'broadsword'], [/./, ['slash1', 'broadsword', 'slash1', 'falchion']]],
  slash2: [[/axe|cleaver/, 'greataxe'], [/claymore/, 'claymore'], [/flam|wave|tongue/, 'flamberge'], [/zweih|two-hand/, 'zweihander'], [/./, ['slash2', 'claymore', 'zweihander', 'slash2']]],
  blunt1: [[/flail/, 'flail'], [/star/, 'morningstar'], [/hammer|mallet/, 'warhammer'], [/flang/, 'flanged'], [/./, ['blunt1', 'morningstar', 'flanged']]],
  blunt2: [[/flail/, 'greatflail'], [/club|cudgel|branch|log|bone|tree|mast/, 'spikedclub'], [/stone|rock|boulder|slab/, 'stonebreaker'], [/hammer/, 'greathammer'], [/./, ['blunt2', 'greathammer', 'stonebreaker']]],
  pierce1: [[/stiletto|pin\b|needle|sting|spike|awl|thorn/, 'stiletto'], [/dirk|knife|shiv/, 'dirk'], [/rapier|foil/, 'rapier'], [/kris|fang|tooth/, 'kris'], [/parry/, 'parrying'], [/./, ['pierce1', 'dirk', 'kris', 'pierce1']]],
  pierce2: [[/estoc|spike\b/, 'estoc'], [/beak|crow|talon/, 'crowbeak'], [/hammer/, 'spikehammer'], [/./, ['pierce2', 'crowbeak', 'pierce2']]],
  pole1: [[/javelin|dart/, 'javelin'], [/harpoon|gig/, 'harpoon'], [/boar/, 'boarspear'], [/wing|fork/, 'wingedspear'], [/./, ['pole1', 'boarspear', 'pole1', 'wingedspear']]],
  pole2: [[/glaive/, 'glaive'], [/pike/, 'pike'], [/bardiche|axe/, 'bardiche'], [/partisan/, 'partisan'], [/./, ['pole2', 'partisan', 'pole2', 'glaive']]],
  knuckles: [[/claw|talon/, 'claws'], [/katar/, 'katar'], [/wrap|strap|cestus/, 'cestus']],
  gauntlet: [[/hammer|fist/, 'hammerfists'], [/bear|paw/, 'bearpaws'], [/shield|ward/, 'shieldfists']],
  chain: [[/whip|lash/, 'bladewhip'], [/sickle/, 'chainsickle'], [/meteor|bell|ball/, 'meteor']],
  scythe: [[/moon|crescent/, 'moonscythe'], [/war/, 'warscythe'], [/twin|two/, 'twinscythe'], [/reaper|scythe/, ['scythe', 'warscythe', 'scythe']]],
  clockhand: [[/second/, 'secondhand'], [/pendul/, 'pendulum'], [/sun|dial|noon/, 'sundial'], [/minute|hour/, 'clockhand']],
  gravespade: [[/pick/, 'gravepick'], [/stone|maul|slab/, 'tombmaul'], [/key/, 'cryptkey'], [/spade|shovel/, 'gravespade']],
  trident: [[/anchor/, 'anchor'], [/gig/, 'fishspear'], [/fork|tide/, 'tidefork']],
  twinblade: [[/sabre/, 'twinsabre'], [/axe/, 'twinaxe'], [/crescent|moon/, 'twincrescent']],
  vowblade: [[/hammer/, 'oathhammer'], [/cross/, 'crossblade'], [/penit|chain/, 'penitent']],
  bannerspear: [[/lance|pennon/, 'pennonlance'], [/horse|mane|tail/, 'horsetail'], [/standard|flag|banner/, ['warstandard', 'bannerspear']]],
  quill: [[/stylus|nib|pen\b/, 'stylus'], [/brush/, 'brush'], [/seal|stamp/, 'sealstaff'], [/quill|feather/, 'quill']],
  bow: [[/longbow/, 'longbow'], [/recurve/, 'recurve'], [/horn/, 'hornbow'], [/composite/, 'composite'], [/short/, 'bow']],
  crossbow: [[/arbalest/, 'arbalest'], [/repeat/, 'repeater'], [/light|hand/, 'lightcrossbow']],
  qstaff: [[/iron|shod|bound/, 'shodstaff'], [/three|chain/, 'threestaff'], [/pole|long/, 'longstaff']],
  staff: [[/crook/, 'crook'], [/orb|eye|star/, 'orbstaff'], [/branch|root|thorn|gnarl|wood/, 'gnarled'], [/moon|crescent/, 'crescentstaff']],
  wand: [[/scept/, 'scepter'], [/bell/, 'bellwand'], [/fork|twig/, 'forkedwand'], [/horn|spiral/, 'spiralwand']],
  totem: [[/wolf|hound|fox/, 'wolftotem'], [/bear/, 'beartotem'], [/raven|crow|bird|wing|vulture/, 'raventotem'], [/owl/, 'owltotem']],
  lute: [[/mandolin/, 'mandolin'], [/fiddle|violin/, 'fiddle'], [/harp|lyre/, 'harp'], [/bandura|kobza/, 'bandura'], [/lute/, ['lute', 'mandolin']]],
  deck: [[/tarot|fate|arcana/, 'tarot'], [/fan\b/, 'bladefan'], [/marked|eye/, 'markeddeck']],
  grimoire: [[/psalt|hymn|prayer|sermon|testament/, 'psalter'], [/herb|leaf|garden/, 'herbal'], [/black|forbid|skin|blood|teeth|dead/, 'blackbook']],
  shield: [[/buckler/, 'buckler'], [/kite/, 'kiteshield'], [/tower|wall|door|pavise/, 'towershield'], [/round|wheel|shell|drum|lid/, 'roundshield']],
  spiked: [[/horn|skull/, 'hornedshield'], [/blade|saw/, 'bladedshield']],
  heavy_chest: [[/lamellar|reed|scale|bark/, 'lamellar'], [/spike|thorn/, 'spikedcuirass'], [/wing|feather/, 'wingedcuirass'], [/harness|plate/, ['chest_heavy', 'fieldharness']]],
  heavy_head: [[/horn/, 'hornedhelm'], [/wing|feather/, 'wingedhelm'], [/bascinet|snout|visor/, 'bascinet'], [/great|bucket|pot/, 'greathelm'], [/plume|crest/, 'plume']],
  medium_head: [[/kettle|hat/, 'kettlehat'], [/wolf|hound|pelt|bear|skull/, 'wolfhead'], [/hood|coif|cowl/, 'hood'], [/veil|mask|face/, 'mask']],
  light_head: [[/skull|bandan|scarf|wrap/, 'bandana'], [/cowl|hood/, ['cowl', 'hood', 'hood']], [/tricorn|captain|pirate/, 'tricorn'], [/fur|ushanka|bearskin/, 'furhat'], [/veil|goggle|blind/, 'band'], [/hat|cap/, ['hat', 'tricorn', 'bandana', 'furhat', 'hat']]],
  robe_head: [[/turban/, 'turban'], [/mitre/, 'mitre'], [/hat/, 'wizardhat'], [/horn/, 'hornedhood'], [/veil/, ['mask', 'hood']], [/hood|cowl/, ['hood', 'hood', 'hornedhood']]],
  medium_chest: [[/byrnie|mail|scale/, 'byrnie'], [/brigand/, 'brigandine'], [/mirror|disc/, 'mirrorarmor'], [/fur|pelt|coat|bearskin/, 'furcoat']],
  light_chest: [[/vest|waistcoat/, 'vest'], [/quilt|gambeson|padded/, 'gambeson'], [/coat|cloak|oilskin/, 'longcoat'], [/harness/, 'knifeharness'], [/jerkin|jack|tunic/, ['chest_soft', 'vest', 'gambeson']]],
  robe_chest: [[/vestment|habit|cassock/, 'vestment'], [/kaftan|coat/, 'kaftan'], [/star|night|moon/, 'starrobe'], [/rune/, 'runerobe'], [/battle|war/, 'battlerobe']],
  heavy_shoulders: [[/lion|beast|maw/, 'lionpauldrons'], [/spik|thorn|horn/, 'spikedpauldrons'], [/great/, 'greatpauldrons']],
  medium_shoulders: [[/fur|pelt|mane/, 'furcollar'], [/mantle|pelerine|cape/, ['pelerine', 'furcollar', 'shoulders_soft']]],
  light_shoulders: [[/cloak|cape/, 'cape'], [/feather|plume|wing/, 'feathermantle'], [/stud/, 'studdedspaulders'], [/mantle/, ['cape', 'feathermantle', 'shoulders_soft', 'cape']]],
  robe_shoulders: [[/cloak|star|night/, 'starcloak'], [/shawl|stole/, 'shawl'], [/collar/, 'highcollar'], [/mantle/, ['starcloak', 'shawl', 'highcollar', 'shoulders_soft']]],
  heavy_hands: [[/claw|talon/, 'clawgauntlets'], [/mitt|fist/, 'mittens'], [/vambrace|bracer/, 'vambraces']],
  medium_hands: [[/bracer|archer/, 'archerbracers'], [/paw|wolf/, 'wolfpaws'], [/splint/, 'splintgloves']],
  light_hands: [[/fingerless|wrap/, 'fingerless'], [/claw|paw|cat/, 'catclaws'], [/long/, 'longgloves']],
  robe_hands: [[/sleeve/, 'widesleeves'], [/cord|bead|prayer/, 'prayercords'], [/rune/, 'runegloves']],
  heavy_legs: [[/fauld|skirt|tasset/, 'fauld'], [/cuisse|legguard/, ['cuisses', 'fullgreaves']]],
  medium_legs: [[/skirt|kilt/, 'warskirt'], [/splint/, 'splinted'], [/knee/, 'kneecops']],
  light_legs: [[/chaps/, 'chaps'], [/strap/, 'strapped'], [/sharovar|baggy|pantaloon/, 'sharovary']],
  robe_legs: [[/skirt/, 'longskirt'], [/trouser|pants/, 'widetrousers'], [/quilt/, 'quilted']],
  heavy_feet: [[/spik|crampon/, 'spikedboots'], [/spur|rider/, 'spurredboots']],
  medium_feet: [[/fur|pelt/, 'furboots'], [/rid/, 'ridingboots'], [/splint/, 'splintboots']],
  light_feet: [[/sandal/, 'sandals'], [/thigh|wader/, 'thighboots'], [/shoe|slipper|moccasin|strider/, 'softshoes']],
  robe_feet: [[/wrap/, 'footwraps'], [/felt/, 'feltboots'], [/slipper|shoe/, 'pointedshoes']],
  ring: [[/signet|seal/, 'signet'], [/spike|thorn/, 'spikedring'], [/twist|knot|root/, 'twistedring'], [/feather/, 'featherring'], [/serpent|snake|eel/, 'serpentring'], [/eye/, 'eyering'], [/star/, 'starring'], [/rune/, 'runering'], [/halo|sun/, 'haloring'], [/bear|beast/, 'bearring'],
    [/./, ['swift', 'might', 'sage', 'signet', 'catseye', 'haloring', 'twistedring', 'starring', 'archerring']]],
  necklace: [[/torc/, 'torc'], [/skull/, 'skullpendant'], [/tusk|collar|noose/, 'tuskcollar'], [/claw|tooth|teeth|talon/, 'clawnecklace'], [/locket/, 'locket'], [/bead|string|rosary/, ['beadnecklace', 'prayerbeads']], [/gorget/, 'gorget'], [/shield/, 'shieldamulet'], [/moon/, 'moonpendant'], [/tear|drop|pearl/, 'teardrop'], [/key/, 'keypendant'],
    [/fang/, 'fang'], [/./, ['focus', 'ward', 'teardrop', 'moonpendant', 'locket', 'focus']]],
  artifact: [[/doll|motanka/, 'motanka'], [/turtle|shell/, 'turtleidol'], [/horn/, 'warhorn'], [/spirit|house/, 'housespirit'], [/hedgehog/, 'hedgehog'], [/compass/, 'compass'], [/hourglass|clock|watch/, 'hourglass'], [/music|box|bell/, 'musicbox'], [/lantern|lamp|candle|light/, 'lantern'], [/orb|ball|eye|egg|geode|crystal|essence|heart|apple|nugget/, 'crystalball'], [/lens|glass|mirror/, 'lens'], [/idol|totem|figur/, 'idol'],
    [/./, ['idol', 'crystalball', 'lens', 'musicbox', 'hourglass', 'motanka', 'compass']]],
  belt: [], pack: [],
};
/** The same number for the same words, on every device. */
const seed = (s: string) => { let h = 7; for (const c of s) h = (h * 31 + c.charCodeAt(0)) >>> 0; return h; };
const pick = (list: string[], by: string) => list[seed(by) % list.length];

/** The family of shapes a piece belongs to by its place, whether or not a workshop makes it in shapes. */
const kin = (t: Piece): string => (t.slot === 'weapon' ? t.wtype ?? '' : t.slot === 'shield' ? (Number(t.spikes ?? 0) > 0 ? 'spiked' : 'shield') : t.slot === 'backpack' ? 'pack' : ['ring', 'necklace', 'artifact', 'belt'].includes(t.slot) ? t.slot : `${t.armor_type ?? ''}_${t.slot}`);
const known = new Map<string, string>();
/** The key of the drawing of a piece (forgeart.ts: drawing()). */
export function lookKey(t: Piece): string {
  // v0.44.3: a design of the Free Forge can be changed while it is worn, so its answer is not remembered.
  if (t.forge) return t.forge.look ?? lookOf({ ...t, id: baseId(t), forge: null });
  const at = known.get(t.id); if (at) return at;
  const key = lookOf(t);
  known.set(t.id, key);
  return key;
}
function lookOf(t: Piece): string {
  const [base, shape] = t.id.split('~');
  let key = shape && has(shape) ? shape : plainKey(t);
  if (key !== shape && !/^(craft|shop|camp|arrows|bolts|shot)_/.test(base) && t.slot !== 'tool' && t.slot !== 'mount') {
    const k = kin(t), name = (t.name_en ?? t.name ?? '').toLowerCase(), own = k in SAYS && !['band', 'crown', 'mask', 'plume'].includes(key) ? SAYS[k] : null;
    if (own) { const hit = own.find(([re]) => re.test(name))?.[1]; key = Array.isArray(hit) ? pick(hit, base) : hit ?? pick([key, key, ...(FAMILY[k] ?? [])], base); }
    if (t.slot === 'head' && /crown|diadem|circlet|antler/.test(name)) key = 'crown';
  }
  return key;
}

/** v0.44.3: every drawing a piece of this place can have, for the Free Forge: the plain one of its base, its shapes, and those that names pick among. */
export function looksFor(t: Piece): string[] {
  const k = kin(t), said = (SAYS[k] ?? []).flatMap(([, v]) => v);
  const all = [lookKey(t), plainKey(t), ...(FAMILY[k] ?? []), ...said];
  if (t.slot === 'head') all.push('crown', 'mask', 'band', 'plume');
  return [...new Set(all)];
}

/** v0.42.4: what hides the face of whoever wears it: closed helmets and deep hoods (the mannequin has no face under them, dollart.ts), masks, and the goggles, veils and blindfolds of the shops. */
export const OVER_FACE = ['helm', 'plume', 'bascinet', 'greathelm', 'hornedhelm', 'wingedhelm', 'cowl', 'hornedhood', 'mask', 'band'];

/** The drawing of any piece, made in a shape or found. */
export const pictureFor = (t: Piece): Picture => drawing(lookKey(t));

const TRIM: Record<string, string> = { uncommon: '#62ad66', rare: '#4f93d6', epic: '#aa6ddb', legendary: '#ef9a35', mythical: '#ee4f52', secret: '#ff86cf' };
/** Of the tier, and of a rare find: 0 plain, 1 engraved from tier 6, 2 with a gilded edge from tier 11, 3 shining from tier 15. */
export const richOf = (tier: number, rarity?: string | null): number => Math.max(tier >= 15 ? 3 : tier >= 11 ? 2 : tier >= 6 ? 1 : 0, rarity === 'mythical' || rarity === 'secret' ? 3 : rarity === 'legendary' ? 2 : 0);
export function dressed(e: Owned): Dressed {
  const own = e.item as ItemTemplate, forge = own.forge, t = forge ? { ...own, id: baseId(own) } : own;
  const tier = itemTier(t), m = temperOf(e.temper), c = artColors(t, tier, m), rarity = e.rarity ?? t.rarity;
  const found = isJewel(t) && !t.id.startsWith('craft_');
  const b = forge?.color ?? (found ? GEM_COLOR[seed(t.id) % GEM_COLOR.length] : c.body);
  // the trim shows the temper; without one it shows how rare the piece is
  const trim = forge?.trim ?? (m || ['tool', 'camp', 'arrows'].includes(t.slot) ? c.trim : TRIM[rarity ?? ''] ?? c.trim);
  const ink: Ink = { b, t: trim ?? mixed(b, '#1a1410', 0.72), w: found ? matColor('ingot', tier) : c.wood, metal: bodyFamily(t) === 'ingot' };
  return { key: lookKey(own), slot: t.slot, wtype: t.wtype, ink, heart: heartOf(e.heart)?.color ?? forge?.glow ?? null, rich: richOf(tier, rarity) };
}

const made = new Map<string, string>();
/** A drawing as a picture for <img>, '' while the drawings are on their way. It is worked out once for every look; the small ones leave out the fine lines nobody would see. */
export function gearUrl(d: Dressed, small = false): string {
  const id = [d.key, d.ink.b, d.ink.t, d.ink.w, d.heart ?? '', d.rich ?? 0, small ? 's' : ''].join();
  const old = made.get(id); if (old) return old;
  if (!artHere()) return '';
  const glow = d.heart ? `<defs><radialGradient id="h"><stop offset="0" stop-color="${d.heart}" stop-opacity=".75"/><stop offset=".45" stop-color="${d.heart}" stop-opacity=".3"/><stop offset="1" stop-color="${d.heart}" stop-opacity="0"/></radialGradient></defs><circle cx="200" cy="200" r="205" fill="url(#h)"/>` : '';
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-12 -12 424 424">${glow}${inked(drawing(d.key), d.ink, { rich: d.rich, uid: 'g', rim: small ? 10 : 7, fine: !small })}</svg>`;
  const url = `data:image/svg+xml,${encodeURIComponent(svg)}`;
  if (made.size > 900) made.clear();
  made.set(id, url);
  return url;
}
/** Does this kind of thing have a drawing? Horses and books of skill keep their sign. */
export const isDrawn = (t: { slot?: string } | null | undefined): boolean => !!t?.slot && !['mount', 'tome'].includes(t.slot);
