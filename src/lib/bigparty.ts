// v0.38.4: parties of more than four heroes. The rules are party_share, group_hp, group_strikes and group_atk in
// supabase/migrations/0292_big_parties.sql (docs/DEVELOPMENT.md "Big parties"); tests/db/big_parties.test.mjs compares the numbers.
export const PARTY = { max: 20, full: 4, eff: 0.95, gold: 0.75, hp: 0.75, hpMore: 1.5, atkMore: 0.05, turns: 5 };

const past = (n: number) => Math.max(0, n - PARTY.full);
/** What a hero gets of a win in a party of n, as a part of what four heroes or fewer get each: XP, gold, spoils, chances to find something. */
export const partyShare = (n: number) => Math.round(PARTY.eff ** past(n) * 1e4) / 1e4;
/** The health of a monster against n heroes, in parts of its own. */
export const partyHp = (n: number) => 1 + PARTY.hp * (Math.min(n, PARTY.full) - 1) + PARTY.hpMore * past(n);
/** Its strikes in a turn while n of the heroes still stand. */
export const strikesNow = (strikes: number, standing: number) => (strikes > 2 ? Math.max(2, Math.min(strikes, Math.trunc((standing + 1) / 2))) : strikes);
/** How much harder its blows are, in percent, while n heroes stand. */
export const harderBlows = (standing: number) => Math.round(PARTY.atkMore * past(standing) * 100);
/** How many turns more a monster stays for a party of n (v0.38.6; party_turns() in 0294). */
export const moreTurns = (n: number) => PARTY.turns * past(n);
/** From this many heroes on the fight window shows the others as small tiles. */
export const CROWD = 7;
