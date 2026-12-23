"""Measures the climb and descent graphs (Figs. 5-15, 5-17, 5-37) and writes them to the dataset.

Usage (Windows, about a minute): python -X utf8 Tools/digitize_climb.py <POH pdf> <empty work folder>

Same idea as digitize_charts.py: every printed line is measured against the graph's own grid. The numbers in G are rough
readings by eye that only tell the search where to look. "h" is the graph's middle scale, counted in heavy grid
squares from the bottom. It has no name in the POH and cancels out in the result.
"""
import json, math, sys
from concurrent.futures import ProcessPoolExecutor
from statistics import median
import digitize_charts as dc

F = sys.argv[2]
# grid: name -> (first value, last value, step, preview position of the first and last line at one end, tilt to the other end)
# across: lines of constant rate or h, measured left/right. along: the scales on the other axis, top/bottom.
ISA = lambda a: 15 - a / 500
G = {
'rate': dict(obj=660, top=163, bot=1846, left=221, right=1353,
  across=[(0, 700, 100, 1349, 292, 8)], along={'t': (-20, 50, 10, 1737, 166, -6)}, edge={'t': (-25, 1851, -7)},
  # altitude: (cold end, ISA, hot end)
  alt={a: (735 - 43 * a / 1000, None, 600 - 44.6 * a / 1000) for a in range(0, 14000, 1000)}, curves={}),
'climb': dict(obj=664, top=55, bot=1915, left=337, right=1383,
  across=[(0, 13, 1, 1379, 333, 7)], along={'t': (-25, 50, 5, 1917, 1226, -5), 'min': (0, 80, 10, 1178, 796, -5), 'gal': (0, 21, 3, 796, 454, -4), 'nm': (0, 120, 10, 454, 56, -3)},
  alt={a: tuple((1383 - x) / 80.4 for x in p) for a, p in {1000: (1334, 1322, 1301), 2000: (1276, 1260, 1219), 3000: (1219, 1198, 1132), 4000: (1162, 1136, 1050), 5000: (1107, 1072, 968), 6000: (1049, 1008, 883),
       7000: (992, 943, 802), 8000: (938, 880, 720), 9000: (880, 820, 635), 10000: (822, 750, 553), 11000: (764, 690, 469), 12000: (706, 626, 387)}.items()},
  curves={'min': [(1380, 1174), (980, 1120), (820, 1084), (735, 1062), (655, 1035), (575, 1002), (495, 948), (413, 857), (387, 794)],
          'gal': [(1380, 769), (980, 723), (820, 694), (735, 676), (655, 657), (575, 628), (495, 584), (413, 504), (387, 454)],
          'nm': [(1380, 449), (980, 397), (820, 366), (735, 342), (655, 314), (575, 276), (495, 219), (413, 122), (380, 56)]}),
'descent': dict(obj=700, top=45, bot=1917, left=328, right=1373,
  across=[(0, 11, 1, 1369, 324, 8)], along={'t': (-20, 50, 10, 1919, 1209, -5), 'min': (0, 30, 10, 1149, 794, -5), 'gal': (0, 6, 1, 792, 454, -4), 'nm': (0, 60, 10, 454, 46, -3)},
  alt={a: tuple((1373 - x) / 95 for x in p) for a, p in {1000: (1279, 1282, 1292), 2000: (1177, 1187, 1205), 3000: (1078, 1092, 1123), 4000: (977, 997, 1037), 5000: (878, 902, 953), 6000: (777, 808, 868),
       7000: (678, 713, 785), 8000: (577, 617, 700), 9000: (478, 522, 615), 10000: (377, 428, 534)}.items()},
  # these three end just above the heavy line h = 10, read off the enlarged scan
  curves={'min': [(1373, 1143), (420, 827)], 'gal': [(1373, 787), (418, 487)], 'nm': [(1373, 448), (415, 63)]}),
}
PAGES = {'rate': ('Fig. 5-15', '5-18', 162), 'climb': ('Fig. 5-17', '5-19', 163), 'descent': ('Fig. 5-37', '5-30', 174)}
CONDITIONS = {
'rate': ["2550 lb.", "Full throttle, flaps up, 76 KIAS.", "Mixture full rich above 300 ft/min, leaned 100 °F rich of peak below."],
'climb': ["2550 lb.", "Full throttle, flaps up, 76 KIAS."],
'descent': ["2550 lb.", "2500 RPM, flaps up, 122 KIAS."]}

def run(name):
    g = G[name]; m = dc.Img(f'{F}/{name}.bmp'); k = m.k; rep = [name]
    def line(vert, a, b, lo, hi):
        """The grid line running from a (at lo) to b (at hi), in preview pixels."""
        pts = []
        for i in range(400):
            s = lo + (hi - lo) * (i + .5) / 400; c = (a + (b - a) * (s - lo) / (hi - lo)) * k
            for p, q in (m.runs if vert else m.vruns)(int(s * k), c - 6 * k, c + 6 * k):
                if q - p + 1 <= 7 * k and p > c - 6 * k and q < c + 6 * k: pts.append((s * k, (p + q) / 2 - c))
        best = max(pts, key=lambda p: sum(abs(p[1] - z[1]) < 2.5 for z in pts))[1]
        near = [(s, d + (a + (b - a) * (s / k - lo) / (hi - lo)) * k) for s, d in pts if abs(d - best) < 5]
        f, q = dc.rfit(near, 2, 1.6, (lo + hi) / 2 * k, (hi - lo) / 2 * k)
        if len(q) < 120: rep.append(f'  weak grid line at {a:.0f}: n={len(q)}')
        return f
    def lines(vert, spec, lo, hi):
        v0, v1, step, p0, p1, tilt = spec; n = round((v1 - v0) / step)
        return {v0 + step * i: line(vert, p0 + (p1 - p0) * i / n, p0 + (p1 - p0) * i / n + tilt, lo, hi) for i in range(n + 1)}
    V = lines(True, g['across'][0], g['top'], g['bot'])
    H = {s: lines(False, spec, g['left'], g['right']) for s, spec in g['along'].items()}
    for s, (v, p, tilt) in g.get('edge', {}).items(): H[s][v] = line(False, p, p + tilt, g['left'], g['right'])
    for label, S, at in [('across', V, (g['top'] + g['bot']) / 2 * k)] + [(s, T, 800 * k) for s, T in H.items()]:
        vs = sorted(S); gap = [abs(S[b](at) - S[a](at)) / (b - a) for a, b in zip(vs, vs[1:])]
        rep.append(f'  scale {label}: {min(gap):.2f}..{max(gap):.2f} px per unit')
    def value(S, at, p): return dc.interp(p, [(f(at), v) for v, f in S.items()])
    def place(S, at, v): return dc.interp(v, [(q, f(at)) for q, f in S.items()])
    def follow(seed, columns, ua, ub, S, deg):
        """Centres of the printed line near the seed (u -> v). columns: u is h and is stepped along x."""
        f = seed; mid = [800 * k, 800 * k]
        for corridor in (8, 5, 3, 3):
            pts = []
            for i in range(601):
                u = ua + (ub - ua) * i / 600; v = f(u)
                if columns:
                    x = place(V, 800 * k, u); y = place(S, x, v); x = place(V, y, u); y = place(S, x, v)
                    du = (ub - ua) / 200; slope = abs((place(S, x, f(min(ub, u + du))) - place(S, x, f(max(ua, u - du)))) / (place(V, y, min(ub, u + du)) - place(V, y, max(ua, u - du))))
                    R = [(p, q) for p, q in m.vruns(int(x + .5), y - 30 * k, y + 30 * k)]; c = y
                else:
                    y = place(S, 800 * k, u); x = place(V, y, v); y = place(S, x, u); x = place(V, y, v)
                    du = (ub - ua) / 200; slope = abs((place(V, y, f(min(ub, u + du))) - place(V, y, f(max(ua, u - du)))) / (place(S, x, min(ub, u + du)) - place(S, x, max(ua, u - du))))
                    R = m.runs(int(y + .5), x - 30 * k, x + 30 * k); c = x
                want = WIDTH * math.sqrt(1 + slope * slope)
                for p, q in R:
                    if .6 * want <= q - p + 1 <= 1.4 * want and abs((p + q) / 2 - c) < corridor * k:
                        if columns: pts.append((value(V, (p + q) / 2, int(x + .5)), value(S, x, (p + q) / 2)))
                        else: pts.append((value(S, (p + q) / 2, int(y + .5)), value(V, y, (p + q) / 2)))
            if len(pts) < 40: return None, pts, 0
            f, q = local(pts, ua, ub) if deg is None else fit(pts, ua, ub, deg)
        return f, q, (sum((f(u) - v) ** 2 for u, v in q) / len(q)) ** .5
    def fit(pts, ua, ub, deg):
        c, h = (ua + ub) / 2, (ub - ua) / 2; f = dc.poly(pts, deg, c, h); q = pts
        for _ in range(8):
            r = [abs(f(u) - v) for u, v in q]; t = max(3 * median(r), 1e-9); q2 = [p for p, e in zip(q, r) if e <= t]
            if len(q2) == len(q): break
            q = q2; f = dc.poly(q, deg, c, h)
        return f, q
    def local(pts, ua, ub):
        """A small parabola around every point, for curves that no single formula fits."""
        nodes = []; used = set()
        for i in range(201):
            u = ua + (ub - ua) * i / 200; w = .4
            while len(near := [p for p in pts if abs(p[0] - u) <= w]) < 16: w += .1
            f, q = fit(near, u - w, u + w, 2); nodes.append((u, f(u))); used.update(q)
        return (lambda v: dc.interp(v, nodes)), sorted(used)
    # printed curves are as wide as the heavy grid lines or a little wider: take the width from the lines themselves
    WIDTH = 5 * k
    out = {'altitude': {}, 'curves': {}}; overlay = []
    for a, (cold, mid, hot) in g['alt'].items():
        ta, tb = max(ISA(a) - 15, -25), ISA(a) + 35
        three = [(ISA(a) - 15, cold), (ISA(a) + 35, hot)] + ([(ISA(a), mid)] if mid is not None else [])
        f, q, r = follow(dc.poly(three, len(three) - 1, ISA(a), 25), False, ta, tb, H['t'], 3)
        if not f: rep.append(f'  {a} ft: FAILED n={len(q)}'); continue
        us = [u for u, _ in q]; rep.append(f'  {a:5} ft: n={len(q):3} rms {r:.3f} data {min(us):.1f}..{max(us):.1f} of {ta:.0f}..{tb:.0f}, cold {f(ta):.3f} ISA {f(ISA(a)):.3f} hot {f(tb):.3f}')
        nodes = [ta] + [t for t in range(-20, 50, 5) if ta < t < tb] + [tb]
        out['altitude'][a] = [(t, f(t)) for t in nodes]; overlay.append(('t', [(ta + (tb - ta) * i / 80, f(ta + (tb - ta) * i / 80)) for i in range(81)]))
    for s, eye in g['curves'].items():
        eye = [(value(V, y * k, x * k), value(H[s], x * k, y * k)) for x, y in eye]
        ua, ub = 0, max(u for u, _ in eye); seed = lambda u, e=eye: dc.interp(u, e)
        f, q, r = follow(seed, True, ua, ub, H[s], None if len(eye) > 2 else 2)
        if not f: rep.append(f'  {s}: FAILED n={len(q)}'); continue
        us = [u for u, _ in q]; rep.append(f'  {s}: n={len(q)} rms {r:.3f} data {min(us):.2f}..{max(us):.2f} of 0..{ub:.2f}, ends {f(0):.2f} and {f(ub):.2f}')
        out['curves'][s] = [(i / 4, f(i / 4)) for i in range(int(ub * 4) + 1)] + ([(ub, f(ub))] if ub * 4 % 1 > .05 else [])
        overlay.append((s, [(f(ub * i / 200), ub * i / 200) for i in range(201)]))
    pix = []
    for s, L in overlay:
        P = []
        for u, v in L:
            y = place(H[s], 800 * k, u); x = place(V, y, v); y = place(H[s], x, u); P.append((place(V, y, v), y))
        pix.append(P)
    json.dump(dict(data=out, overlay=pix), open(f'{F}/{name}.json', 'w'))
    return '\n'.join(rep)

def write():
    js = lambda v: json.dumps(v, ensure_ascii=False)
    def num(v, n): return round(v, n) + 0.0 if abs(v) >= .06 else 0  # the printed curves start at exactly 0
    def head(name):
        fig, page, pdf = PAGES[name]
        return [f'"source": {js(dict(item=fig, page=page, pdfPage=pdf))}', f'"conditions": {js(CONDITIONS[name])}']
    def altitudes(d, n, sea=()):
        rows = [*sea] + [dict(pressureAltitudeFt=int(a), oatC=[round(u) for u, _ in q], values=[round(v, n) if n else round(v) for _, v in q]) for a, q in d['altitude'].items()]
        return '"altitudes": [\n' + ',\n'.join('    ' + js(r) for r in rows) + '\n   ]'
    load = lambda name: json.load(open(f'{F}/{name}.json'))['data']
    block = lambda L: '{\n   ' + ',\n   '.join(L) + '\n  }'
    travel = []
    for name in ('climb', 'descent'):
        d = load(name); c = d['curves']; top = min(q[-1][0] for q in c.values())
        at = [i / 4 for i in range(int(top * 4) + 1)]
        if top - at[-1] > .02: at.append(math.floor(top * 1000) / 1000)
        travel.append('  ' + block([f'"phase": {js(name)}'] + head(name) + [altitudes(d, 3, [dict(pressureAltitudeFt=0, oatC=[0, 50], values=[0, 0])]), f'"scale": {js(at)}'] +
            [f'"{key}": {js([num(dc.interp(h, c[s]), n) for h in at])}' for key, s, n in (('minutes', 'min', 2), ('fuelGal', 'gal', 3), ('distanceNm', 'nm', 2))]))
    text = '\n "climbRate": ' + block(head('rate') + [altitudes(load('rate'), 0)]) + ',\n "travelCharts": [\n' + ',\n'.join(travel) + '\n ],'
    raw = dc.DATASET.read_text(encoding='utf-8'); a = raw.find('\n "climbRate": {'); b = raw.index('\n "distanceCharts": [')
    raw = raw[:a if a >= 0 else b] + text + raw[b:]
    json.loads(raw); dc.DATASET.write_bytes(raw.encode('utf-8'))

if __name__ == '__main__':
    dc.extract(sys.argv[1], [(g['obj'], n) for n, g in G.items()])
    with ProcessPoolExecutor(3) as pool: print('\n'.join(pool.map(run, G)))
    write()
