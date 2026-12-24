// v0.41.0: a number as a player reads it: 18284 is "18,284". Every amount of gold, XP, damage or goods on a screen goes
// through here: `Buy {num(price)}g`, not `Buy {price}g`. A number that is not there yet reads as 0.
export const num = (n: number | string | null | undefined): string => Math.round(Number(n) || 0).toLocaleString();
