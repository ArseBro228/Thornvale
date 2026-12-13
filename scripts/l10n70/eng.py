import json, re, sys
D = '/home/user/gen/l10n/'
G = {'m': 0, 'f': 1, 'n': 2, 'p': 3}

def adj_gen(a, lang):
    w = a
    if lang == 0:
        for e, r in (('ій', 'ього'), ('ий', 'ого'), ('я', 'ьої'), ('а', 'ої'), ('є', 'ього'), ('е', 'ого'), ('і', 'их')):
            if w.endswith(e): return w[:-len(e)] + r
    else:
        for e in ('ый', 'ой', 'ий', 'ая', 'яя', 'ое', 'ее', 'ые', 'ие'):
            if w.endswith(e):
                st = w[:-len(e)]; last = st[-1]
                if e in ('ый', 'ой'): return st + 'ого'
                if e == 'ий': return st + ('его' if last in 'жшчщ' or last == 'н' and False else ('ого' if last in 'кгх' else 'его'))
                if e == 'ая': return st + ('ей' if last in 'жшчщ' else 'ой')
                if e == 'яя': return st + 'ей'
                if e == 'ое': return st + 'ого'
                if e == 'ее': return st + 'его'
                if e == 'ые': return st + 'ых'
                if e == 'ие': return st + 'их'
    raise ValueError('adj ' + a)

class World:
    def __init__(self, vocab):
        self.v = vocab
        self.posts = sorted(vocab['POST'], key=len, reverse=True)
    def land(self, name):
        """-> ((uk_nom, uk_gen), (ru_nom, ru_gen)) or None"""
        V = self.v
        if name in V.get('LANDX', {}): return V['LANDX'][name]
        s = name[4:] if name.startswith('The ') else name
        for pre in V['PRE']:
            if not s.startswith(pre): continue
            rest = s[len(pre):]
            if name.startswith('The '):
                if not rest.startswith(' ') or rest not in V['POST']: continue
            elif rest not in V['POST']: continue
            out = []
            for L in (0, 1):
                nom, gen, g = V['POST'][rest][L]
                a = V['PRE'][pre][L][G[g]]
                out.append((a + ' ' + nom, adj_gen(a, L) + ' ' + gen))
            return tuple(out)
        return None
    def stem_of(self, name):
        return name[4:].split(' ')[0] if name.startswith('The ') else name
    def place(self, zname, landname):
        V = self.v; stem = self.stem_of(landname)
        for t, ((ua, ug), (ra, rg)) in V['PLACE'].items():
            if t.replace('%', stem) != zname: continue
            if landname.startswith('The '):
                if stem not in V['PRE']: return None
                return tuple(V['PRE'][stem][L][G[g]] + ' ' + p for L, (p, g) in ((0, (ua, ug)), (1, (ra, rg))))
            ln = self.land(landname)
            return (ua + ' ' + ln[0][1], ra + ' ' + ln[1][1])
        return None
