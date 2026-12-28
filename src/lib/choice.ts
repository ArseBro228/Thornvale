/** One row of a Chooser (components/Chooser.svelte): a people, a side, a class. */
export interface Choice {
  id: string;
  name: string;
  /** What it is good for, in one line. */
  line: string;
  /** Its picture, 48 px in the row; without one its sign stands there. */
  art?: string | null;
  sign?: string;
  /** The left edge, and the ground behind the sign. */
  color?: string;
  /** Green, behind the name: "your people". */
  tag?: string;
  /** At the right end: how many heroes, and the same in words. */
  count?: { n: string; say: string } | null;
  /** Cannot be chosen now. */
  off?: boolean;
}
