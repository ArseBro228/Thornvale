// v0.17.0: a walk inside a land planned by hand on the region map: a destination and the places to pass
// through on the way, in order. Each leg between them is the shortest one.
export const walkPlan = $state<{ on: boolean; dest: string | null; vias: string[] }>({ on: false, dest: null, vias: [] });
export function planStart(dest: string) {
  walkPlan.on = true;
  walkPlan.dest = dest;
  walkPlan.vias = [];
}
export function planEnd() {
  walkPlan.on = false;
  walkPlan.dest = null;
  walkPlan.vias = [];
}
/** Tapping a place while planning: add it as the next place to pass through, or take it out again. */
export function planToggle(zone: string) {
  if (!walkPlan.on || zone === walkPlan.dest) return;
  walkPlan.vias = walkPlan.vias.includes(zone) ? walkPlan.vias.filter((z) => z !== zone) : [...walkPlan.vias, zone];
}
