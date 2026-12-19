// v0.30.9: /watch, a tiny page that tells Arsen when a new hero is created. No framework and no Supabase
// library: one small read of `characters` per minute (any signed-in account may read heroes), so the
// database barely notices it. It signs in as a guest once and keeps that session on this device.

const URL_ = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const KEY = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;
const EVERY_MS = 60_000;
const STORE = 'tv-watch';

type Session = { access_token: string; refresh_token: string; expires_at: number };
type Hero = { name: string; race: string | null; class: string | null; level: number; created_at: string };

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const statusEl = $('status');
const listEl = $('list');
const startBtn = $<HTMLButtonElement>('start');
const testBtn = $<HTMLButtonElement>('test');

let session: Session | null = JSON.parse(localStorage.getItem(`${STORE}-session`) ?? 'null');
let since: string | null = localStorage.getItem(`${STORE}-since`);
let unseen = 0;
let audio: AudioContext | null = null;

function setStatus(text: string, err = false) {
  statusEl.textContent = text;
  statusEl.className = err ? 'err' : '';
}

async function auth(grant: 'refresh_token' | null): Promise<Session> {
  const path = grant ? '/auth/v1/token?grant_type=refresh_token' : '/auth/v1/signup';
  const body = grant ? { refresh_token: session?.refresh_token } : {}; // empty signup = anonymous sign-in
  const res = await fetch(`${URL_}${path}`, {
    method: 'POST',
    headers: { apikey: KEY!, 'content-type': 'application/json' },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`sign-in failed (${res.status})`);
  const j = await res.json();
  const s: Session = { access_token: j.access_token, refresh_token: j.refresh_token, expires_at: j.expires_at ?? Date.now() / 1000 + j.expires_in };
  localStorage.setItem(`${STORE}-session`, JSON.stringify(s));
  return s;
}

async function token(): Promise<string> {
  if (session && session.expires_at - 60 > Date.now() / 1000) return session.access_token;
  if (session) {
    try {
      session = await auth('refresh_token');
      return session.access_token;
    } catch {
      session = null; // refresh token gone: start a fresh guest session below
    }
  }
  session = await auth(null);
  return session.access_token;
}

async function heroes(query: string): Promise<Hero[]> {
  const res = await fetch(`${URL_}/rest/v1/characters?select=name,race,class,level,created_at&${query}`, {
    headers: { apikey: KEY!, authorization: `Bearer ${await token()}` },
  });
  if (res.status === 401) session = null;
  if (!res.ok) throw new Error(`read failed (${res.status})`);
  return res.json();
}

const cap = (s: string | null) => (s ? s[0].toUpperCase() + s.slice(1) : '');

function row(h: Hero, fresh: boolean) {
  const li = document.createElement('li');
  if (fresh) li.className = 'new';
  const who = document.createElement('span');
  who.className = 'who';
  who.textContent = h.name;
  const meta = document.createElement('span');
  meta.className = 'meta';
  const t = new Date(h.created_at);
  meta.textContent = [cap(h.race), cap(h.class), `lv ${h.level}`, t.toLocaleString([], { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })]
    .filter(Boolean)
    .join(' · ');
  li.append(who, meta);
  listEl.prepend(li);
  while (listEl.children.length > 50) listEl.lastElementChild!.remove();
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

function alertNew(list: Hero[]) {
  beep();
  if (document.hidden) unseen += list.length;
  document.title = unseen ? `(${unseen}) New players · Thornvale` : 'Thornvale · New players';
  if ('Notification' in window && Notification.permission === 'granted') {
    const names = list.map((h) => h.name).join(', ');
    new Notification(list.length === 1 ? 'New player joined Thornvale' : `${list.length} new players joined Thornvale`, {
      body: names,
      icon: '/icon-192.png',
      tag: 'thornvale-new-player',
    });
  }
}

async function check() {
  try {
    const list = await heroes(`created_at=gt.${encodeURIComponent(since!)}&order=created_at.asc&limit=50`);
    if (list.length) {
      since = list[list.length - 1].created_at;
      localStorage.setItem(`${STORE}-since`, since);
      list.forEach((h) => row(h, true));
      alertNew(list);
    }
    setStatus(`Watching · last check ${new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}`);
  } catch (e) {
    setStatus(`${(e as Error).message}, retrying in a minute`, true);
  }
}

async function start() {
  startBtn.hidden = true;
  testBtn.hidden = false;
  audio = new AudioContext();
  if ('Notification' in window && Notification.permission === 'default') await Notification.requestPermission();
  localStorage.setItem(`${STORE}-on`, '1');
  setStatus('Loading…');
  try {
    const recent = await heroes('order=created_at.desc&limit=15');
    recent.reverse().forEach((h) => row(h, false));
    // First run starts from the newest hero; later runs catch up on everyone who joined while the tab was shut.
    if (!since) since = recent.length ? recent[recent.length - 1].created_at : new Date().toISOString();
  } catch (e) {
    setStatus((e as Error).message, true);
    since ??= new Date().toISOString();
  }
  await check();
  setInterval(check, EVERY_MS);
}

document.addEventListener('visibilitychange', () => {
  if (!document.hidden) {
    unseen = 0;
    document.title = 'Thornvale · New players';
  }
});
startBtn.addEventListener('click', start);
testBtn.addEventListener('click', () => alertNew([{ name: 'TestHero', race: null, class: null, level: 1, created_at: new Date().toISOString() }]));

if (!URL_ || !KEY) {
  startBtn.disabled = true;
  setStatus('This build has no database settings.', true);
} else if (localStorage.getItem(`${STORE}-on`)) {
  setStatus('Press Start to resume (the browser needs one click before it may play a sound).');
}
