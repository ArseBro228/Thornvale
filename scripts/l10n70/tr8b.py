import json, re, sys, importlib.util
D = '/home/user/gen/l10n/'
sys.path.insert(0, D)
from eng import World, G
import common
exec(open(D + 'loot.py').read())
def load(f):
    ns = {}; exec(open(D + f).read(), ns); return ns
cont, vf = sys.argv[1], sys.argv[2]
V = load(vf)
W = World(V)
wd = json.load(open(D + 'world.json'))
todo = {x[1]: x for x in json.load(open(D + 'todo8b.json'))}
OUT = {}; MISS = []
def put(en, uk, ru):
    if en in OUT and OUT[en] != (uk, ru): print('CONFLICT', en, OUT[en], (uk, ru))
    OUT[en] = (uk, ru)
def text(en):
    for src in (V.get('TEXT', {}), common.TEXT):
        if en in src: put(en, *src[en]); return True
    MISS.append(en); return False
strip = lambda s: s[4:] if s.startswith('The ') else s
lands = {l['id']: l for l in wd['lands'] if l['cont'] == cont}
LT = {}
for l in lands.values():
    t = W.land(l['name'])
    if not t: MISS.append('LAND ' + l['name']); continue
    LT[l['id']] = t
    put(l['name'], t[0][0], t[1][0])
    for k, (u, r) in V['DESC'].items():
        if k.replace('%', l['name']) == l['desc']:
            put(l['desc'], u.format(t[0][0], t[0][1]), r.format(t[1][0], t[1][1])); break
    else: MISS.append('DESC ' + l['desc'])
zones = {z['id']: z for z in wd['zones'] if z['region'] in lands}
ZT = {}
for z in zones.values():
    l = lands[z['region']]; t = LT.get(l['id'])
    if not t: continue
    if z['id'].startswith('g_'):
        nm = strip(l['name'])
        suf = z['name'][len(nm) + 1:] if z['name'].startswith(nm + ' ') else None
        if suf in common.SPOT:
            u, r = common.SPOT[suf]; put(z['name'], u + ' ' + t[0][1], r + ' ' + t[1][1]); ZT[z['id']] = OUT[z['name']]
        else: MISS.append('SPOT ' + z['name'])
    else:
        p = W.place(z['name'], l['name'])
        if p: put(z['name'], *p); ZT[z['id']] = p
        else: MISS.append('PLACE ' + z['name'] + ' | ' + l['name'])
    text(z['desc'])
mons = {m['id']: m for m in wd['mons'] if m['zone'] in zones}
MG = {}
PEOPLE = V['PEOPLE']
for m in mons.values():
    z = zones[m['zone']]; l = lands[z['region']]; t = LT.get(l['id'])
    if m['kind'] == 'guard':
        g = (t[0][1], t[1][1])
        put(m['name'], common.GARRISON[0].format(g=g[0]), common.GARRISON[1].format(g=g[1]))
        put(m['flavor'], common.GARRISON_FL[0].format(g=g[0]), common.GARRISON_FL[1].format(g=g[1]))
        continue
    if m['kind'] == 'boss':
        for tpl, (u, r) in V['BOSS'].items():
            rx = '^' + re.escape(tpl).replace('%', '(.+)') + '$'
            mm = re.match(rx, m['name'])
            if mm and mm.group(1) in PEOPLE:
                pu, pr, pg = PEOPLE[mm.group(1)]; i = 0 if pg == 'm' else 1
                put(m['name'], u[i].format(p=pu), r[i].format(p=pr)); break
        else: MISS.append('BOSS ' + m['name'])
        if m['flavor']: text(m['flavor'])
        continue
    if m['name'] in V['MON']:
        (un, ug), (rn, rg) = V['MON'][m['name']]
        put(m['name'], un, rn); MG[m['id']] = (ug, rg)
    else: MISS.append('MON ' + m['name'])
    if m['flavor']: text(m['flavor'])
nouns = sorted(LOOT, key=len, reverse=True)
for it in wd['items']:
    iid = it['id']
    if iid.startswith('loc_'):
        zid = re.sub(r'_\d$', '', iid[4:])
        if zid not in ZT: continue
        z = zones[zid]; zt = ZT[zid]
        noun = it['name'][len(strip(z['name'])) + 1:]
        if noun not in LOOT: MISS.append('LOOT ' + it['name']); continue
        u, r = LOOT[noun]
        put(it['name'], f'{u} ({zt[0]})', f'{r} ({zt[1]})')
        fl = common.LOC1_FL if iid.endswith('_2') else common.LOC0_FL
        put(it['flavor'], fl[0].format(z=zt[0]), fl[1].format(z=zt[1]))
    elif iid.startswith('sig_'):
        mid = iid[4:]
        if mid not in mons: continue
        m = mons[mid]; z = zones[m['zone']]; zt = ZT.get(m['zone'])
        if mid not in MG or not zt: MISS.append('SIG ' + it['name']); continue
        nm = it['name']; pref = ''
        if nm.startswith(strip(z['name']) + ' '): nm = nm[len(strip(z['name'])) + 1:]; pref = 'z'
        for n in nouns:
            if nm.endswith(' ' + n): break
        else: MISS.append('LOOTN ' + it['name']); continue
        u, r = LOOT[n]; ug, rg = MG[mid]
        uk, ru = f'{u} {ug}', f'{r} {rg}'
        if pref: uk, ru = f'{uk} ({zt[0]})', f'{ru} ({zt[1]})'
        put(it['name'], uk, ru)
        put(it['flavor'], common.SIG_FL[0].format(m=ug, z=zt[0]), common.SIG_FL[1].format(m=rg, z=zt[1]))
for k,(u,r) in V.get('EXTRA',{}).items(): put(k,u,r)
for k in list(common.TEXT):
    if k in todo: put(k,*common.TEXT[k])
inside = [k for k in OUT if k in todo]
print('translated', len(OUT), 'in todo', len(inside), 'miss', len(MISS))
for x in sorted(set(MISS))[:80]: print('  ', x)
json.dump(OUT, open(D + f'out_{cont}.json', 'w'), ensure_ascii=False, indent=0)
