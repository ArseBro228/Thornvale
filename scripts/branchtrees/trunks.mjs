// v0.34.9: what grows on the trunk and among the roots of the sixteen subclass trees (the crowns are in crowns.mjs).
//
// fork   [name, effects, flavor, name, effects, flavor]   changes how the subclass's own mechanic works
// combo  [name, effects, flavor]                          among the roots, from level 40
// curse  [name, effects, flavor]                          among the roots, from level 50
// dark   the mastery on the trunk that gives a lot and takes something (drawn as a cursed node)
export const TRUNKS = {
  guardian: {
    fork: ['Bedrock', { 'grit:cap': 2 }, 'There was always more of you underneath.', 'Slow to Cool', { 'grit:keep': 2 }, 'You have forgiven them. Your shield has not.'],
    combo: ['Answering Bell', { 'ans:pow': 0.30, 'combo:shield': 0.03 }, 'It rings once for every blow.'],
    curse: ['Weight of the Wall', { 'any:taken': -0.14, 'any:dmg': -0.05 }, 'You carry it with you. Some days it carries you.'] },
  warlord: {
    fork: ['Steady Feet', { 'momentum:hold': 1 }, 'You slid back three steps. You counted them. You took them back.', 'Headlong', { 'momentum:per': 0.02 }, 'Stopping is a thing for walls.'],
    combo: ['Follow Through', { 'combo:crack': 1, 'combo:dmg': 0.06 }, 'The first blow opens the door.'],
    curse: ['Red Mist', { 'any:dmg': 0.18, 'any:taken': 0.12 }, 'You wake up standing. Everyone else is lying down.'] },
  elementalist: {
    fork: ['Third Element', { 'react:triad': 0.30 }, 'Two of them argue. Three of them riot.', 'Same Again', { 'react:same': 0.12 }, 'You were told fire does not react with fire. You were told wrong.'],
    combo: ['Elemental Memory', { 'combo:keep': 1 }, 'The air remembers the last spell.'],
    curse: ['Buried Spark', { 'skill:hp': 0.02, spell_pct: 0.24 }, 'It has been burning down there all along.'] },
  occultist: {
    fork: ['Seven Nails', { 'hex:cap': 2 }, 'Five would do. You are thorough.', 'Old Grudge', { 'hex:keep': 3 }, 'It did not die with them.'],
    combo: ['Tied in a Knot', { 'state:turns': 1, 'combo:mana': 0.03 }, 'Pull either end.'],
    curse: ['Price of Knowing', { spell_pct: 0.26, hp_pct: -0.15 }, 'You read the last page. You were asked not to.'] },
  marksman: {
    fork: ['Unshaken Hand', { 'aim:hold': 1 }, 'It is only blood, and there is plenty more.', 'Long Breath', { 'aim:cap': 1 }, 'In. Hold. Hold. Hold.'],
    combo: ['Called Shot', { 'start:mark': 1, 'state:dmg': 0.05 }, 'You told them where. They still looked surprised.'],
    curse: ['Never Look Back', { 'far:dmg': 0.22, 'near:dmg': -0.15, 'near:taken': 0.12 }, 'Whatever is behind you is somebody else\'s job.'] },
  stalker: {
    fork: ['First Cut', { 'opening:start': 2 }, 'You were already inside when they locked the door.', 'Deep Cut', { 'opening:per': 0.20 }, 'One is enough, if it is deep.'],
    combo: ['Opportunist', { 'combo:mana': 0.05, 'combo:dmg': 0.05 }, 'Somebody dropped it. You picked it up.'],
    curse: ['Nothing to Lose', { 'any:dmg': 0.18, 'any:taken': 0.12 }, 'You checked. Both pockets.'] },
  shepherd: {
    fork: ['Overflowing Cup', { 'grace:spare': 0.30 }, 'You stopped wiping the table years ago.', 'Righteous Light', { 'grace:strike': 0.50 }, 'It warms some. It does not warm others.'],
    combo: ['Two-Part Choir', { 'combo:heal': 0.04, 'combo:mana': 0.03 }, 'The second voice comes from nowhere in particular.'],
    curse: ['Other People\'s Wounds', { heal_power: 0.32, 'any:taken': 0.10 }, 'They have to go somewhere.'] },
  purifier: {
    fork: ['Short Fuse', { 'zeal:need': 1 }, 'You count to three.', 'Great Purge', { 'zeal:burst': 0.80 }, 'You count to four, and then it counts you.'],
    combo: ['Burn It Twice', { 'combo:keep': 1 }, 'The first time was for show.'],
    curse: ['Fanatic', { 'any:dmg': 0.18, heal_power: -0.40 }, 'There is only one kind of mercy, and it is quick.'] },
  striker: {
    fork: ['Deeper Breath', { 'chi:cap': 2 }, 'Down past the belt, past the knees, into the ground.', 'Breath Between', { 'chi:keep': 2 }, 'Never empty. Not even at the end.'],
    combo: ['One, Two, Three', { 'combo:dmg': 0.12 }, 'They always forget the three.'],
    curse: ['Open Guard', { double_strike: 0.12, crit: 0.03, def_pct: -0.22 }, 'Both hands are busy.'] },
  sage: {
    fork: ['Turning Wheel', { 'harmony:rise': 0.10 }, 'Push it a little every time it comes by.', 'Soft Answer', { 'harmony:sup': 0.25 }, 'The hand that struck is the hand that mends.'],
    combo: ['Still Water Answers', { 'ans:pow': 0.30, 'ans:shield': 0.05 }, 'Throw a stone and see.'],
    curse: ['Vow of Silence', { hp_pct: 0.12, heal_power: 0.25, skill_pct: -0.12 }, 'You have not said a word since. It has been very restful.'] },
  bonelord: {
    fork: ['Fourth Grave', { 'bone:cap': 1 }, 'You always dig one more than you need.', 'Fat Souls', { 'bone:soul': 0.08 }, 'You only take from those who ate well.'],
    combo: ['Bone Rattle', { 'combo:mana': 0.04, 'combo:heal': 0.02 }, 'Shake it and they come.'],
    curse: ['Let Them Fight', { pet: 0.36, 'any:dmg': -0.12 }, 'You brought a chair.'] },
  plaguebringer: {
    fork: ['Deep Rot', { 'blight:cap': 3 }, 'It goes all the way down. You looked.', 'Slow Rot', { 'blight:turns': 3 }, 'There is no hurry. There never was.'],
    combo: ['Open Wound', { 'state:turns': 1, 'state:dmg': 0.05 }, 'You could have closed it.'],
    curse: ['Carrier', { dmg_poison: 0.22, dmg_shadow: 0.16, hp_pct: -0.10, regen: -0.01 }, 'You feel fine. You feel wonderful, in fact.'] },
  wildshaper: {
    fork: ['Restless Shape', { 'shape:lock': 1, 'shape:heal': 0.06 }, 'Four legs, two legs, four legs before breakfast.', 'True Shape', { 'shape:power': 0.20 }, 'One of them is not a disguise.'],
    combo: ['Pounce', { 'combo:crack': 1, 'combo:heal': 0.02 }, 'The waiting is most of it.'],
    curse: ['More Beast Than Not', { skill_pct: 0.22, heal_power: -0.40 }, 'You found a shoe in your den. It might have been yours.'] },
  grovewarden: {
    fork: ['Walking Tree', { 'tree:walk': 1 }, 'Slowly. But it does get there.', 'Rooted Tree', { 'tree:deep': 0.02 }, 'Try to move it. Take your time.'],
    combo: ['Pollen and Spark', { 'combo:heal': 0.03, 'combo:mana': 0.03 }, 'In the right wind the whole meadow goes up.'],
    curse: ['Slow as Wood', { hp_pct: 0.16, def_pct: 0.16, dodge: -0.10, 'early:dmg': -0.20 }, 'You will answer. Next spring, perhaps.'] },
  skald: {
    fork: ['Louder', { 'song:cap': 2 }, 'The roof was old anyway.', 'One More', { 'song:encore': 1 }, 'You were hoping they would ask.'],
    combo: ['On the Beat', { 'combo:dmg': 0.07, 'combo:mana': 0.03 }, 'Even the enemy taps a foot.'],
    curse: ['Burn the Stage', { crit_dmg: 0.40, 'any:taken': 0.12 }, 'They paid for a show.'] },
  trickster: {
    fork: ['Cruel Joke', { 'trick:charm': 0.10 }, 'It is only funny if it hurts.', 'Double Meaning', { 'trick:pulse': 0.25 }, 'They understood it on the way home.'],
    combo: ['Wait for It', { 'ans:rest': 1, 'ans:pow': 0.15 }, 'Timing.'],
    curse: ['Bad Penny', { crit: 0.08, crit_dmg: 0.15, 'day:dmg': -0.12 }, 'It keeps coming back. So do you.'] },
};
/** The mastery on each trunk that has a price: it is drawn as a cursed node. */
export const DARK = ['glass_cannon', 'black_sacrament', 'moonkin', 'way_of_the_tiger', 'rockstar'];
export const GRAFT = ['Graft', 'Lets you take one named node from another crown of this tree, for a point of its own. It gives its full effect. Give it back to choose another.', 'A cut, a splint, a little wax. By summer nobody can tell.'];
