// /watch: a tiny admin page that tells when a new hero is created and who was online last, on the players'
// (Release) server and on the testers' (Test) server side by side. No framework and no Supabase library:
// two small reads of `characters` per minute and server, so the databases barely notice it.
// v0.31.0: admins only. Each server has its own accounts, so you log in to each with your admin hero there
// (hero name or email + password) and that server's is_admin() decides. The old guest sign-in is gone.

// Publishable keys: the same public keys every player's browser already gets with the game.
const SERVERS = [
  { id: 'release', title: 'Release server', url: 'https://xziudquvqhtipdupznku.supabase.co', key: 'sb_publishable_xVB8P6CjkcV_QpSrRfVYfg_OzLxga2M' },
  { id: 'test', title: 'Test server', url: 'https://lbtgkxpsjhgdwwnicthx.supabase.co', key: 'sb_publishable_pUMNqB799eTHoILorBkibw_ivgEPAwF' },
];
// A local build (npm run dev with its own database) watches that one database instead.
const ENV_URL = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const ENV_KEY = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;
const LIST = ENV_URL && ENV_KEY && !SERVERS.some((s) => s.url === ENV_URL) ? [{ id: 'local', title: 'Local server', url: ENV_URL, key: ENV_KEY }] : SERVERS;

const EVERY_MS = 60_000;
const ONLINE_MS = 5 * 60_000; // the game's own "online" window (nearby_window)

type Session = { access_token: string; refresh_token: string; expires_at: number };
type Hero = { name: string; race: string | null; class: string | null; level: number; created_at: string; seen_at: string | null };

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const statusEl = $('status');
const startBtn = $<HTMLButtonElement>('start');
const testBtn = $<HTMLButtonElement>('test');

let unseen = 0;
let audio: AudioContext | null = null;
let started = false;

function el<K extends keyof HTMLElementTagNameMap>(tag: K, props: Record<string, unknown> = {}, ...kids: (Node | string)[]): HTMLElementTagNameMap[K] {
  const e = document.createElement(tag);
  Object.assign(e, props);
  e.append(...kids);
  return e;
}

const cap = (s: string | null) => (s ? s[0].toUpperCase() + s.slice(1) : '');
const clock = (iso: string) => new Date(iso).toLocaleString([], { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });

/** "online now", "12 min ago", "3 h ago", "2 d ago". */
function ago(iso: string): string {
  const ms = Date.now() - new Date(iso).getTime();
  if (ms < ONLINE_MS) return 'online now';
  const min = Math.floor(ms / 60_000);
  if (min < 60) return `${min} min ago`;
  if (min < 48 * 60) return `${Math.floor(min / 60)} h ago`;
  return `${Math.floor(min / 1440)} d ago`;
}

function beep() {
  if (!audio) return;
  const o = audio.createOscillator();
  const g = audio.createGain();
  o.frequency.value = 880;
  g.gain.setValueAtTime(0.15, audio.currentTime);
  g.gain.exponentialRampToValueAtTime(0.001, audio.currentTime + 0.6);
  o.connect(g).connect(audio.destination);
  o.start();
  o.stop(audio.currentTime + 0.6);
}

function alertNew(server: string, names: string[]) {
  beep();
  if (document.hidden) unseen += names.length;
  document.title = unseen ? `(${unseen}) New players · Thornvale` : 'Thornvale · New players';
  if ('Notification' in window && Notification.permission === 'granted') {
    new Notification(names.length === 1 ? `New player · ${server}` : `${names.length} new players · ${server}`, {
      body: names.join(', '),
      icon: '/icon-192.png',
      tag: `thornvale-new-player-${server}`,
    });
  }
}

/** Thrown when there is no usable session: that server's section goes back to its log-in form. */
class SignedOut extends Error {}

function makeServer(cfg: { id: string; title: string; url: string; key: string }) {
  const store = `tv-watch-${cfg.id}`;
  let session: Session | null = JSON.parse(localStorage.getItem(`${store}-session`) ?? 'null');
  let since: string | null = localStorage.getItem(`${store}-since`);
  let admin = false;
  let loaded = false;

  const note = el('div', { className: 'note' });
  const who = el('input', { placeholder: 'Admin hero name or email', autocomplete: 'username', required: true });
  const pass = el('input', { type: 'password', placeholder: 'Password', autocomplete: 'current-password', required: true });
  const form = el('form', { hidden: true }, who, pass, el('button', {}, 'Log in'));
  const outBtn = el('button', { className: 'ghost', hidden: true, type: 'button' }, 'Log out');
  const newList = el('ul');
  const onTitle = el('h2', {}, 'Last online');
  const onList = el('ul');
  const panel = el('div', { hidden: true }, el('h2', {}, 'New heroes'), newList, onTitle, onList);
  $('servers').append(el('section', {}, el('h2', {}, cfg.title), note, form, panel, outBtn));

  function say(text: string, err = false) {
    note.textContent = text;
    note.className = err ? 'note err' : 'note';
  }

  function keep(s: Session | null) {
    session = s;
    if (s) localStorage.setItem(`${store}-session`, JSON.stringify(s));
    else localStorage.removeItem(`${store}-session`);
  }

  async function post(path: string, body: unknown, bearer?: string) {
    const headers: Record<string, string> = { apikey: cfg.key, 'content-type': 'application/json' };
    if (bearer) headers.authorization = `Bearer ${bearer}`;
    return fetch(`${cfg.url}${path}`, { method: 'POST', headers, body: JSON.stringify(body) });
  }

  async function grant(kind: 'password' | 'refresh_token', body: unknown): Promise<Session> {
    const res = await post(`/auth/v1/token?grant_type=${kind}`, body);
    if (!res.ok) throw new Error(kind === 'password' ? 'Wrong name or password.' : 'Session ended.');
    const j = await res.json();
    return { access_token: j.access_token, refresh_token: j.refresh_token, expires_at: j.expires_at ?? Date.now() / 1000 + j.expires_in };
  }

  async function token(): Promise<string> {
    if (!session) throw new SignedOut();
    if (session.expires_at - 60 > Date.now() / 1000) return session.access_token;
    try {
      keep(await grant('refresh_token', { refresh_token: session.refresh_token }));
    } catch {
      keep(null);
      throw new SignedOut();
    }
    return session!.access_token;
  }

  async function heroes(query: string): Promise<Hero[]> {
    const res = await fetch(`${cfg.url}/rest/v1/characters?select=name,race,class,level,created_at,seen_at&${query}`, {
      headers: { apikey: cfg.key, authorization: `Bearer ${await token()}` },
    });
    if (!res.ok) throw new Error(`read failed (${res.status})`);
    return res.json();
  }

  /** v0.31.5: the test lab's heroes (admin panel, Test lab) are not players: they stay out of both lists. */
  async function testHeroes(): Promise<Set<string>> {
    try {
      const res = await post('/rest/v1/rpc/lab_hero_names', {}, await token());
      const names: unknown = res.ok ? await res.json() : [];
      return new Set(Array.isArray(names) ? (names as string[]) : []);
    } catch {
      return new Set(); // a server without the lab
    }
  }

  const line = (h: Hero, meta: string, cls = '') => el('li', { className: cls }, el('span', { className: 'who' }, h.name), el('span', { className: 'meta' }, meta));

  function addNew(h: Hero, fresh: boolean) {
    newList.prepend(line(h, [cap(h.race), cap(h.class), `lv ${h.level}`, `joined ${clock(h.created_at)}`].filter(Boolean).join(' · '), fresh ? 'new' : ''));
    while (newList.children.length > 50) newList.lastElementChild!.remove();
  }

  function view(v: 'login' | 'in', text = '', err = false) {
    admin = v === 'in';
    if (!admin) loaded = false;
    form.hidden = admin;
    outBtn.hidden = !admin;
    panel.hidden = !(admin && loaded);
    say(text, err);
  }

  /** Lets an admin in; anyone else is logged out again at once. */
  async function enter() {
    try {
      const res = await post('/rest/v1/rpc/is_admin', {}, await token());
      if (res.ok && (await res.json()) === true) {
        view('in', started ? '' : 'Logged in. Press Start watching.');
        if (started) await tick();
        return;
      }
      keep(null);
      view('login', 'This is for admins only: log in with your admin hero of this server.', true);
    } catch (e) {
      view('login', e instanceof SignedOut ? '' : (e as Error).message, !(e instanceof SignedOut));
    }
  }

  /** One round: new heroes since the last look, then who was online last. */
  async function tick() {
    if (!admin) return;
    try {
      const lab = await testHeroes();
      const more = Math.min(lab.size, 300);
      if (!loaded) {
        const recent = (await heroes(`order=created_at.desc&limit=${15 + more}`)).filter((h) => !lab.has(h.name)).slice(0, 15);
        newList.replaceChildren();
        recent.reverse().forEach((h) => addNew(h, false));
        // First run starts from the newest hero; later runs catch up on everyone who joined while the tab was shut.
        if (!since) since = recent.length ? recent[recent.length - 1].created_at : new Date().toISOString();
        loaded = true;
        panel.hidden = false;
      }
      const all = await heroes(`created_at=gt.${encodeURIComponent(since!)}&order=created_at.asc&limit=${50 + more}`);
      if (all.length) {
        since = all[all.length - 1].created_at;
        localStorage.setItem(`${store}-since`, since);
        const fresh = all.filter((h) => !lab.has(h.name));
        fresh.forEach((h) => addNew(h, true));
        if (fresh.length) alertNew(cfg.title, fresh.map((h) => h.name));
      }
      const seen = (await heroes(`seen_at=not.is.null&order=seen_at.desc&limit=${25 + more}`)).filter((h) => !lab.has(h.name)).slice(0, 25);
      const now = seen.filter((h) => ago(h.seen_at!) === 'online now').length;
      onTitle.textContent = `Last online · ${now} online now${lab.size ? ` · ${lab.size} test heroes not shown` : ''}`;
      onList.replaceChildren(
        ...seen.map((h) => {
          const li = line(h, `lv ${h.level} · ${ago(h.seen_at!)}`);
          if (ago(h.seen_at!) === 'online now') li.lastElementChild!.classList.add('on');
          return li;
        }),
      );
      say(`Last check ${new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}`);
    } catch (e) {
      if (e instanceof SignedOut) view('login', 'Log in again.');
      else say(`${(e as Error).message}, retrying in a minute`, true);
    }
  }

  form.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    say('Logging in…');
    try {
      let email = who.value.trim();
      if (!email.includes('@')) {
        // Same as the game's log-in: the server turns a hero name into its account.
        const res = await post('/rest/v1/rpc/login_email', { p_name: email, p_password: pass.value });
        const j = await res.json();
        if (!res.ok || !j?.email) throw new Error(j?.error ?? 'Wrong name or password.');
        email = j.email;
      }
      keep(await grant('password', { email, password: pass.value }));
      pass.value = '';
      await enter();
    } catch (e) {
      say((e as Error).message, true);
    }
  });

  outBtn.addEventListener('click', () => {
    if (session) void post('/auth/v1/logout?scope=local', {}, session.access_token).catch(() => {});
    keep(null);
    view('login');
  });

  if (session) void enter();
  else view('login');
  return { tick, title: cfg.title };
}

const servers = LIST.map(makeServer);

startBtn.addEventListener('click', async () => {
  started = true;
  startBtn.hidden = true;
  testBtn.hidden = false;
  audio = new AudioContext();
  if ('Notification' in window && Notification.permission === 'default') await Notification.requestPermission();
  statusEl.textContent = 'Watching';
  const round = () => servers.forEach((s) => void s.tick());
  round();
  setInterval(round, EVERY_MS);
});
testBtn.addEventListener('click', () => alertNew(servers[0].title, ['TestHero']));

document.addEventListener('visibilitychange', () => {
  if (!document.hidden) {
    unseen = 0;
    document.title = 'Thornvale · New players';
  }
});
