// v0.13.1: the game keeps moving on every tab. Timers (walks, long roads, routes, gathering, auto-combat
// rests) are resolved as soon as they run out, whatever tab is open, and auctions you bid on are settled
// and refreshed without the Junk Dealer open.
import { catchUp, game, heroHp, minuteTick, refresh, serverNow } from './game.svelte';
import { junk, loadCity, loadJunk } from './city.svelte';
import { loadTrade, trade } from './trade.svelte';
import { onPulse, pulseLive, setHot } from './pulse';

const TIMED = new Set(['travel', 'hunt', 'gather', 'walk', 'craft', 'group', 'sail']);
let timer: ReturnType<typeof setInterval> | null = null;
let lastAsked = 0;
let askedAt = 0;
let tries = 0;
let lastPoll = 0;
let lastJunk = 0;
let lastTrade = 0;
let lastSky = 0;

async function tick() {
  if (document.visibilityState !== 'visible') return;
  minuteTick();
  const me = game.me;
  if (!me || game.busy) return;
  const c = me.character;
  const now = serverNow();
  const ends = c.action && TIMED.has(c.action) && c.action_ends_at ? new Date(c.action_ends_at).getTime() : 0;
  // 1. A timer ran out: let the server move the hero on (arrive, take the next road of a route, next auto fight...).
  // v0.13.2: if the server still says "not yet" (clocks a little apart, a rest that needs more HP),
  // ask again after 1.5 s, 3 s, 6 s, 10 s and then every 15 s, instead of waiting for the minute poll.
  if (ends !== lastAsked) tries = 0;
  const wait = [0, 1500, 3000, 6000, 10000][tries] ?? 15000;
  // v0.14.5: a gathering run is worked out in one go on the server, so there is no need to ask after
  // every attempt: every 20 s is plenty (the panel's countdown loops on its own meanwhile).
  if (c.action === 'gather' && (c.gather_auto || (c.gather_left ?? 0) > 0) && now - askedAt < 20_000) return;
  if (ends && now >= ends + 300 && now - askedAt >= wait) {
    if (lastAsked === ends) tries++;
    lastAsked = ends;
    askedAt = now;
    lastPoll = now;
    const from = c.location, walked = c.action === 'walk', state = catchUp();
    if (walked) void loadCity(true);   // in the same request, behind the state that moves the hero on
    await state;
    if (!walked && game.me?.character.location !== from) void loadCity();
    return;
  }
  // 2. Something runs on its own (route, auto-combat, gathering): a light refresh now and then keeps the top bar true.
  // A fight of your own tells everything with every turn; the state comes when it is over.
  const busyHero = me.battle?.status !== 'active' && (!!c.action || !!c.auto_monster || (c.route?.length ?? 0) > 0);
  if (busyHero && now - lastPoll > 60_000) {
    lastPoll = now;
    await catchUp();
    return;
  }
  // v0.27.1: the sky. Dusk, dawn or the weather turned; something is on its way to a hero standing idle in the
  // wild at night (the server starts that fight when asked); or the gloom has taken the last of the hero's HP.
  const cl = me.clime;
  if (!cl?.on) setHot('night', 0);
  if (cl?.on && me.battle?.status !== 'active') {
    const turn = Math.min(cl.until ? new Date(cl.until).getTime() : Infinity, cl.weather_until ? new Date(cl.weather_until).getTime() : Infinity);
    const idle = !c.action && !c.auto_monster;
    const felled = (cl.gloom ?? 0) > 0 && (cl.tick ?? 0) > 0 && heroHp().hp <= 0;
    // v0.31.1: while something may come for an idle hero at night, the heartbeat keeps watch (pulse() runs the
    // same night watch as sync() and the hero's stamp tells when a fight began), every 20 s at the latest.
    // The whole state is no longer fetched every 20 s for it. Older databases: as before.
    const watch = idle && !!cl.aggro;
    setHot('night', watch ? 20 : 0);
    if ((now >= turn + 1000 && now - lastSky > 20_000) || (watch && !pulseLive() && now - lastSky > 20_000) || (felled && now - lastSky > 10_000)) {
      lastSky = now;
      lastPoll = now;
      await catchUp();
      return;
    }
  }
  // Trades: quick while a window is open. v0.31.1: new requests no longer need a look every 12 s; the
  // heartbeat's trade stamp and the server's nudge bring them (see startTicker).
  if (trade.current && now - lastTrade > 2_500) {
    lastTrade = now;
    void loadTrade();
  }
  // 3. A Junk Dealer lot you lead has closed: settle it and bring the result in.
  const won = junk.stock.some((o) => o.mine && o.ends_at && new Date(o.ends_at).getTime() <= now);
  const leading = junk.stock.some((o) => o.mine);
  if ((won && now - lastJunk > 5_000) || (leading && now - lastJunk > 60_000)) {
    lastJunk = now;
    await loadJunk();
    if (won) await refresh();
  }
}

export function startTicker() {
  if (timer) return;
  lastPoll = serverNow();   // the state has just come
  timer = setInterval(() => void tick(), 1000);
  onPulse('trade', () => { lastTrade = serverNow(); void loadTrade(); });
  document.addEventListener('visibilitychange', () => {
    // Back from another app or tab: catch up at once.
    if (document.visibilityState === 'visible' && game.me) {
      lastPoll = serverNow();
      void catchUp();
    }
  });
}
