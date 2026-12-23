"""Measures the takeoff and landing graphs in the POH and writes them to the dataset.

Usage (Windows, about a minute): python Tools/digitize_charts.py <POH pdf> <empty work folder>

How: takes the six 1-bit scans out of the PDF, finds each graph's own grid lines, and measures every printed
line at up to 400 places against that grid, so tilt and stretch of the scan cancel out. C and ENDS are rough readings
by eye that only tell the search where to look. Look at the "rms" and "n" figures it prints, and compare the result
with the printed examples: python Tools/check_maths.py
"""
import json, math, pathlib, re, struct, subprocess, sys
from concurrent.futures import ProcessPoolExecutor
from statistics import median
F = sys.argv[2] if len(sys.argv) > 2 else sys.exit(__doc__)
DATASET = pathlib.Path(__file__).parent.parent / "Core/Sources/Resources/pa28-181-vb2960r1.json"
def rng(a,b,s): return list(range(a,b,s))
T8=[-20,-10,0,10,20,30,40,50]
# rows: preview y of the major lines (temperature, weight, wind); d: axis left/right values and preview x
C={
'to50f0':dict(t=(1892,1131),w={2550:1083,2500:1037,2400:943,2300:851,2200:758,2100:664},w0=None,k=(574,172),d=(5000,1000,500),x=(340,1376),
  alt={0:(1719,2775),2000:(1946,3170),4000:(2215,3623),6000:(2530,4158),8000:(2877,4770)},dt=35,g=rng(5000,1400,-500),head=rng(5000,1400,-500),tail=rng(4500,900,-500)),
'to50f25':dict(t=(1883,1131),w={2550:1083,2500:1037,2400:945,2300:853,2200:761,2100:669},w0=None,k=(580,181),d=(4500,500,500),x=(338,1377),
  alt={0:(1377,2231),2000:(1570,2554),4000:(1788,2923),6000:(2038,3362),8000:(2327,3873)},dt=35,g=rng(4000,900,-500),head=rng(4500,900,-500),tail=rng(4000,400,-500)),
'gr0':dict(t=(1909,1147),w={2550:1101,2500:1054,2400:961,2300:867,2200:774,2100:682},w0=None,k=(590,190),d=(2800,400,200),x=(354,1391),
  alt={0:(908,1483),2000:(1037,1700),4000:(1188,1961),6000:(1363,2260),8000:(1563,2614)},dt=35,g=rng(2600,700,-200),head=rng(2600,500,-200),tail=rng(2200,500,-200)),
'gr25':dict(t=(1884,1128),w={2550:1081,2500:1037,2400:945,2300:853,2200:760,2100:668},w0=None,k=(578,175),d=(3000,600,200),x=(332,1377),
  alt={0:(970,1575),2000:(1104,1807),4000:(1264,2083),6000:(1450,2405),8000:(1667,2784)},dt=35,g=rng(2800,700,-200),head=rng(2800,700,-200),tail=rng(2600,500,-200)),
'ld50':dict(t=(1923,1158),w={2550:1100,2500:1059,2400:979,2300:899,2200:818,2100:737,2000:657},w0=1,k=(600,199),d=(1800,1200,100),x=(335,1378),
  alt={0:(1356,1520),2000:(1400,1565),4000:(1457,1647),6000:(1513,1740),7000:(1544,1772)},dt=35,g=[1773,1690,1600,1497,1400,1297],head=rng(1800,1200,-100),tail=[1600,1400,1200]),
'ldgr':dict(t=(1859,1116),w={2550:1081,2500:1044,2400:966,2300:888,2200:810,2100:734,2000:656},w0=1,k=(581,193),d=(1300,600,100),x=(326,1335),
  alt={0:(865,1016),1000:(893,1040),2000:(913,1063),3000:(933,1095),4000:(963,1129),5000:(990,1168),6000:(1024,1210),7000:(1063,1255)},dt=30,g=[1289,1210,1141,1071,995,924,860],head=rng(1300,600,-100),tail=rng(1100,600,-100)),
}
ENDS={'to50f0':[2608,2361,2099,1841,1590,1335,1092,850],'to50f25':[2350,2040,1755,1465,1170,880,590],
'gr0':[1472,1363,1256,1138,1025,915,805,687,571,455],'gr25':[1495,1388,1283,1175,1074,962,858,748,643,540,430],
'ld50':[1528,1474,1397,1322,1241,1165],'ldgr':[1035,981,923,863,802,737,673]}
class Img:
    def __init__(s,p):
        b=open(p,'rb').read(); off,=struct.unpack_from('<I',b,10); s.W,s.H=struct.unpack_from('<ii',b,18)
        flip=s.H>0; s.H=abs(s.H); st=(s.W+31)//32*4; pal=b[54]; inv=0 if pal>127 else 0xff   # want black=1
        tr=bytes(v^inv^0xff for v in range(256))
        s.r=[]
        for y in range(s.H):
            i=off+st*(s.H-1-y if flip else y); s.r.append(b[i:i+st].translate(tr))
        if sum(bin(v).count('1') for v in s.r[s.H//2])>s.W/2: s.r=[bytes(v^255 for v in q) for q in s.r]
        s.k=s.W/1500
    def px(s,x,y): return s.r[y][x>>3]>>(7-(x&7))&1 if 0<=x<s.W and 0<=y<s.H else 0
    def runs(s,y,a,b):
        o=[];st=None
        for x in range(int(a),int(b)+2):
            v=x<=b and s.px(x,y)
            if v and st is None: st=x
            if not v and st is not None: o.append((st,x-1)); st=None
        return o
    def vruns(s,x,a,b):
        o=[];st=None
        for y in range(int(a),int(b)+2):
            v=y<=b and s.px(x,y)
            if v and st is None: st=y
            if not v and st is not None: o.append((st,y-1)); st=None
        return o
def solve(A,b):
    n=len(b);M=[r[:]+[v] for r,v in zip(A,b)]
    for i in range(n):
        p=max(range(i,n),key=lambda r:abs(M[r][i])); M[i],M[p]=M[p],M[i]
        for r in range(n):
            if r!=i:
                f=M[r][i]/M[i][i]; M[r]=[u-f*v for u,v in zip(M[r],M[i])]
    return [M[i][n]/M[i][i] for i in range(n)]
def poly(pts,deg,c,h):
    B=[[((x-c)/h)**j for j in range(deg+1)] for x,_ in pts]
    A=[[sum(b[i]*b[j] for b in B) for j in range(deg+1)] for i in range(deg+1)]
    co=solve(A,[sum(b[i]*p[1] for b,p in zip(B,pts)) for i in range(deg+1)])
    return lambda x:sum(a*((x-c)/h)**j for j,a in enumerate(co))
def rfit(pts,deg,tol,c,h,it=8):
    f=poly(pts,deg,c,h)
    for _ in range(it):
        r=[abs(f(x)-y) for x,y in pts]; t=max(tol,2.5*median(r)); q=[p for p,e in zip(pts,r) if e<=t]
        if len(q)<deg+3: break
        f=poly(q,deg,c,h)
    q=[p for p in pts if abs(f(p[0])-p[1])<=tol]
    return f,q
def interp(v,ps):
    ps=sorted(ps)
    for a,b in zip(ps,ps[1:]):
        if v<=b[0] or b is ps[-1]: return a[1]+(b[1]-a[1])*(v-a[0])/(b[0]-a[0])
def run(name):
    c=C[name]; m=Img(f'{F}/{name}.bmp'); k=m.k; rep=[]
    x0,x1=c['x']; dl,dr,ds=c['d']; tol=7*k
    # major horizontal lines -> temperature, weight, wind
    H={}
    for i,t in enumerate(T8): H['t',t]=c['t'][0]+(c['t'][1]-c['t'][0])*i/7
    for w,y in c['w'].items(): H['w',w]=y
    for i,v in enumerate([0,5,10,15]): H['k',v]=c['k'][0]+(c['k'][1]-c['k'][0])*i/3
    thick=[]
    for key,y in H.items():
        for i in range(60):
            x=int((x0+(x1-x0)*(i+.5)/60)*k)
            thick+=[b-a+1 for a,b in m.vruns(x,(y-7)*k,(y+7)*k)]
    # major thickness: the wide group
    T=sorted(thick); big=T[int(len(T)*.6)]
    def line(vert,guess,lo,hi):
        pts=[]
        for i in range(160):
            s=int((lo+(hi-lo)*(i+.5)/160)*k)
            for a,b in (m.runs if vert else m.vruns)(s,(guess-9)*k,(guess+9)*k):
                if .65*big<=b-a+1<=1.5*big and a>(guess-9)*k and b<(guess+9)*k: pts.append((s,(a+b)/2))
        # RANSAC over pairs, then least squares
        best=[]
        for i in range(0,len(pts),max(1,len(pts)//40)):
            for j in range(i+len(pts)//3,len(pts),max(1,len(pts)//40)):
                (p,q),(r,s)=pts[i],pts[j]
                if r==p: continue
                g=(s-q)/(r-p)
                if abs(g)>.02: continue
                inl=[z for z in pts if abs(q+g*(z[0]-p)-z[1])<2.2*k]
                if len(inl)>len(best): best=inl
        f,best=rfit(best,4 if vert else 2,1.5,(lo+hi)/2*k,(hi-lo)/2*k); e=[abs(f(a)-b) for a,b in best]
        return f,len(best),max(e)
    ytop,ybot=c['k'][1],c['t'][0]
    HL={}
    for key,y in H.items():
        HL[key],n,e=line(False,y,x0,x1); 
        if n<40: rep.append(f'  weak line {key} n={n}')
    # skew: vertical line guess shifts with y, use left/right frame tilt equal to horizontal tilt
    VL={}; dv=[dl-ds*i for i in range((dl-dr)//ds+1)]
    L_,nl,_=line(True,x0,ytop,ybot); R_,nr,_=line(True,x1,ytop,ybot); VL[dl],VL[dr]=L_,R_; wob=0
    if min(nl,nr)<100: rep.append(f'  WEAK FRAME {nl} {nr}')
    for i,d in enumerate(dv[1:-1],1):
        g=i/(len(dv)-1); pts=[]
        for q in range(320):
            y=int((ytop+(ybot-ytop)*(q+.5)/320)*k); x=L_(y)+(R_(y)-L_(y))*g
            for a,b in m.runs(y,x-9*k,x+9*k):
                if .65*big<=b-a+1<=1.5*big and a>x-9*k and b<x+9*k: pts.append((y,((a+b)/2-L_(y))/(R_(y)-L_(y))))
        w=R_(800*k)-L_(800*k); hist=max(pts,key=lambda p:sum(abs(p[1]-z[1])*w<1.5 for z in pts))[1]
        pts=[p for p in pts if abs(p[1]-hist)*w<3]; h,q=rfit(pts,1,1.5/w,(ytop+ybot)/2*k,(ybot-ytop)/2*k)
        wob=max(wob,max(abs(h(a)-b)*w for a,b in q)); VL[d]=(lambda h:lambda y:L_(y)+(R_(y)-L_(y))*h(y))(h)
        if len(q)<60: rep.append(f'  weak line d{d} n={len(q)}')
        off=max(abs(h(y*k)-g)*w for y in (ytop,(ytop+ybot)/2,ybot))
        if off>4: rep.append(f'  uneven line d{d}: {off:.1f}px from even spacing')
    spac=[VL[a](800*k)-VL[b](800*k) for a,b in zip(dv[1:],dv)]
    rep.append(f'  line width {big}px, {abs(ds)/(sum(spac)/len(spac)):.2f} ft/px, major spacing {min(spac):.1f}..{max(spac):.1f}px')
    def D(x,y): return interp(x,[(VL[d](y),d) for d in dv])
    def X(d,y): return interp(d,[(d_,VL[d_](y)) for d_ in dv])
    def scale(kind,ex={}):
        s={u:f for (q,u),f in HL.items() if q==kind}; s.update(ex); return s
    TS=scale('t'); KS=scale('k'); WS=scale('w',{} if c['w0'] else {2000:HL['k',0]})
    def Y(S,u,x): return interp(u,[(q,f(x)) for q,f in S.items()])
    def U(S,x,y): return interp(y,[(f(x),q) for q,f in S.items()])
    def score(S,us,ds_):
        g=0;n=0
        for u,d in zip(us,ds_):
            if not dr<=d<=dl: continue
            y=Y(S,u,xm); x=X(d,y); y=Y(S,u,x); n+=1
            if m.px(int(x+.5),int(y+.5)): g+=1
        return g/n if n>=5 else 0
    xm=(x0+x1)/2*k
    def trace(S,ua,ub,da,db,sag,deg,seed=None):
        """collect run centres near the seed curve and refine"""
        f=lambda u:(lambda s:da+(db-da)*s-4*sag*s*(1-s))((u-ua)/(ub-ua)); cor=(5.0 if seed else 3.0)*k; pts=[]; f=seed or f
        for it in range(4):
            pts=[]
            for i in range(1,400):
                u=ua+(ub-ua)*i/400; d=f(u)
                if not dr<d<dl: continue
                y=int(Y(S,u,X(d,Y(S,u,xm)))+.5); x=X(d,y)
                # skip rows on a horizontal grid line
                R=m.runs(y,x-60*k,x+60*k)
                if sum(b-a+1 for a,b in R)>75*k: continue
                sl=abs((X(f(u+(ub-ua)*.01),y)-X(f(u-(ub-ua)*.01),y))/max(1e-6,abs(Y(S,u+(ub-ua)*.01,x)-Y(S,u-(ub-ua)*.01,x))))
                ew=big*math.sqrt(1+sl*sl)
                for a,b in R:
                    w=b-a+1; ce=(a+b)/2
                    if .55*ew<=w<=(1.6 if deg==5 else 1.35)*ew and abs(ce-x)<cor: pts.append((U(S,ce,y),D(ce,y)))
            if len(pts)<12: return None,pts,0
            f,q=rfit(pts,min(deg,2) if it==0 and not seed else deg,(4 if it==0 else 2.5 if deg==5 else 1.2)*fpp,(ua+ub)/2,(ub-ua)/2); cor=(4 if deg==5 else 2.2)*k
        U_=sorted(u for u,_ in q); lo_,hi_=min(ua,ub),max(ua,ub); vis=[lo_+(hi_-lo_)*i/200 for i in range(201)]; vis=[u for u in vis if dr<f(u)<dl]
        gap=max(U_[0]-vis[0],vis[-1]-U_[-1])/(hi_-lo_)
        if gap>.05: rep.append(f'   GAP {gap*100:.0f}% of range at an end, start {f(ua):.0f} end {f(ub):.0f}, data {U_[0]:.1f}..{U_[-1]:.1f}')
        res=[D_-f(u) for u,D_ in q]
        return f,q,(sum(r*r for r in res)/len(res))**.5
    fpp=abs(ds)/(sum(spac)/len(spac)); out={'altitude':{},'weight':{},'head':{},'tail':{}}; curves=[]
    worst=0
    def frange(a,b,s):
        n=int(round((b-a)/s)); return [a+(b-a)*i/n for i in range(n+1)]
    for alt,(ca,cb) in c['alt'].items():
        ta=-alt/500; tb=ta+15+c['dt']; us=frange(ta,tb,(tb-ta)/60); best=(0,)
        w=.006*(dl-dr); 
        for da in frange(ca-w,ca+w,w/2):
            for db in frange(cb-w,cb+w,w/2):
                for sag in frange(-.01*(dl-dr),.05*(dl-dr),.0025*(dl-dr)):
                    s=score(TS,us,[da+(db-da)*(q/60)-4*sag*(q/60)*(1-q/60) for q in range(61)])
                    if s>best[0]: best=(s,da,db,sag)
        f,q,r=trace(TS,ta,tb,*best[1:],5)
        if not f: rep.append(f'  alt {alt}: FAILED {best}'); continue
        nodes=[ta]+[t for t in range(-15,50,5) if ta<t<tb]+[tb]
        out['altitude'][alt]=[(t,round(f(t),1)) for t in nodes]; curves.append((TS,ta,tb,f)); worst=max(worst,r)
        bias=[sum(d-f(u) for u,d in z)/max(1,len(z)) for z in ([p for p in q if ta+(tb-ta)*j/5<=p[0]<ta+(tb-ta)*(j+1)/5] for j in range(5))]; rep.append('     bias by fifth '+' '.join(f'{b:+.1f}' for b in bias)+f'  data {min(q)[0]:.1f}..{max(q)[0]:.1f} of {ta:.0f}..{tb:.0f}')
        rep.append(f'  alt {alt:5}: n={len(q):3} rms={r:4.1f}ft cold {f(ta):.0f} isa {f(ta+15):.0f} hot {f(tb):.0f}')
    G={}
    for g,ge in zip(c['g'],ENDS[name]):
        us=frange(2550,2000,-550/60); best=(0,); span=dl-dr
        for st in ([g] if g%100==0 else frange(g-.004*span,g+.004*span,.002*span)):
            for db in frange(ge-.014*span,ge+.014*span,.002*span):
                if db<dr-.35*span: continue
                for sag in frange(-.01*span,.08*span,.003*span):
                    ds_=[st+(db-st)*(q/60)-4*sag*(q/60)*(1-q/60) for q in range(61)]; s=score(WS,us,ds_)
                    vis=sum(dr<=d<=dl for d in ds_)/61
                    if vis<.3: continue
                    if s>best[0]: best=(s,st,db,sag)
        G[g]=trace(WS,2550,2000,*best[1:],3)
    good={g:v[0] for g,v in G.items() if v[0] and len(v[1])>=180 and abs(v[0](2550)-g)<.004*(dl-dr)}
    for g,ge in zip(c['g'],ENDS[name]):
        f,q,r=G[g]
        if g not in good:
            nb=min(good,key=lambda o:abs(o-g)); f,q,r=trace(WS,2550,2000,g,0,0,3,seed=(lambda h,s:lambda u:h(u)*s)(good[nb],g/nb)); rep.append(f'  guide {g}: re-seeded from {nb}')
            if not f: rep.append(f'  guide {g}: FAILED'); continue
        f5,q5,r5=trace(WS,2550,2000,g,0,0,5,seed=f)
        if f5 and (f5(2000)<dr or abs(f5(2000)-ge)<.014*(dl-dr)): f,q,r=f5,q5,r5
        else: rep.append(f'  guide {g}: kept the stiff fit')
        ws=rng(2550,1950,-50); lo=min(u for u,_ in q)
        out['weight'][g]=[(w,round(f(w),1) if f(w)>=dr and w>=lo-30 else None) for w in ws]; curves.append((WS,2550,max(2000,lo),f)); worst=max(worst,r)
        rep.append(f'  guide {g:5}: n={len(q):3} rms={r:4.1f}ft start {f(2550):.0f} 2300 {f(2300):.0f} end({lo:.0f}) {f(max(2000,lo)):.0f}')
    for kind,kt,lst in(('head',15,c['head']),('tail',5,c['tail'])):
        for g in lst:
            us=frange(0,kt,kt/60); best=(0,); span=dl-dr
            for db in frange(g*(.6 if kind=='head' else 1.1),g*(.99 if kind=='head' else 1.6),.001*span):
                s=score(KS,us,[g+(db-g)*q/60 for q in range(61)])
                if s>best[0]+1e-9: best=(s,g,db,0)
            if len(best)<2: rep.append(f'  {kind} {g}: none'); continue
            f,q,r=trace(KS,0,kt,*best[1:],1)
            if not f: rep.append(f'  {kind} {g}: FAILED {best} n={len(q)}'); continue
            out[kind][g]=(round(f(0),1),round(f(kt),1)); curves.append((KS,0,kt,f)); worst=max(worst,r)
            rep.append(f'  {kind} {g:5}: n={len(q):3} rms={r:4.1f}ft score {best[0]:.2f} at0 {f(0):.0f} at{kt} {f(kt):.0f}')
    # overlay points for the picture check
    ov=[]
    for S,a,b,f in curves:
        L=[]
        for i in range(101):
            u=a+(b-a)*i/100; d=f(u)
            if dr<=d<=dl:
                x=X(d,Y(S,u,xm)); y=Y(S,u,x); x=X(d,y); L.append((x/k,y/k))
        ov.append(L)
    json.dump(dict(data=out,overlay=ov),open(f'{F}/{name}.json','w'))
    return '\n'.join([f'{name} worst rms {worst:.1f} ft']+rep)

SCANS=((644,'to50f0'),(648,'to50f25'),(652,'gr0'),(656,'gr25'),(708,'ld50'),(712,'ldgr'))
def extract(pdf,scans=SCANS):
    """The scans are CCITT G4 images. Wrap them as TIFF and let Windows turn them into plain bitmaps."""
    d=open(pdf,'rb').read()
    for obj,name in scans:
        s=re.search(rb'(?<!\d)%d 0 obj'%obj,d).end(); h=d[s:s+900]
        W,H,L=(int(re.search(rb'/'+key+rb' (\d+)',h)[1]) for key in (b'Width',b'Height',b'Length')); i=s+h.find(b'stream')+6
        i+=2 if d[i:i+2]==b'\r\n' else 1
        tags=[(256,4,1,W),(257,4,1,H),(258,3,1,1),(259,3,1,4),(262,3,1,0),(273,4,1,122),(277,3,1,1),(278,4,1,H),(279,4,1,L)]
        open(f'{F}/{name}.tif','wb').write(b'II*\0'+struct.pack('<IH',8,len(tags))+b''.join(struct.pack('<HHII',*x) for x in tags)+b'\0'*4+d[i:i+L])
    subprocess.run(['powershell','-NoProfile','-Command',"Add-Type -AssemblyName System.Drawing; Get-ChildItem -Filter *.tif | ForEach-Object { $m=[Drawing.Image]::FromFile($_.FullName); $m.Save(($_.FullName -replace 'tif$','bmp'),[Drawing.Imaging.ImageFormat]::Bmp); $m.Dispose() }"],cwd=F,check=True)

TAKEOFF=["Full throttle before brake release.","Paved, level, dry runway."]
LANDING=["Power off approach, flaps 40°, full stall touchdown, maximum braking.","Paved, level, dry runway."]
PAGES=[('to50f0','takeoff',0,True,'Fig. 5-7','5-14',158,TAKEOFF,None),('to50f25','takeoff',25,True,'Fig. 5-9','5-15',159,TAKEOFF,None),
('gr0','takeoff',0,False,'Fig. 5-11','5-16',160,TAKEOFF,None),('gr25','takeoff',25,False,'Fig. 5-13','5-17',161,TAKEOFF,None),
('ld50','landing',40,True,'Fig. 5-41','5-32',176,["Approach at 66 KIAS."]+LANDING,None),
('ldgr','landing',40,False,'Fig. 5-43','5-33',177,LANDING,'This POH page is marked Archer III. Ask your instructor if it applies.')]

def write():
    js=lambda v:json.dumps(v,ensure_ascii=False); ft=lambda v:None if v is None else round(v); out=[]
    for name,phase,flaps,over,fig,page,pdfpage,cond,note in PAGES:
        d=json.load(open(f'{F}/{name}.json'))['data']; hi,lo,_=C[name]['d']; rows=list(d['weight'].values())
        L=[f'"phase": {js(phase)}',f'"flapsDeg": {flaps}',f'"over50Ft": {js(over)}',f'"source": {js(dict(item=fig,page=page,pdfPage=pdfpage))}',f'"conditions": {js(cond)}']
        if note: L.append(f'"note": {js(note)}')
        L+=[f'"minFt": {lo}',f'"maxFt": {hi}',
            '"altitudes": [\n'+',\n'.join('    '+js(dict(pressureAltitudeFt=int(a),oatC=[round(p[0]) for p in q],ft=[ft(p[1]) for p in q])) for a,q in d['altitude'].items())+'\n   ]',
            f'"weightsLb": {js([p[0] for p in rows[0]])}','"weightLines": [\n'+',\n'.join('    '+js([ft(p[1]) for p in q]) for q in rows)+'\n   ]',
            '"headwindMaxKt": 15',f'"headwindLines": {js([[ft(v) for v in p] for p in d["head"].values()])}',
            '"tailwindMaxKt": 5',f'"tailwindLines": {js([[ft(v) for v in p] for p in d["tail"].values()])}']
        out.append('  {\n   '+',\n   '.join(L)+'\n  }')
    raw=DATASET.read_text(encoding='utf-8'); a=raw.find('\n "distanceCharts": ['); b=raw.index('\n "reference": [')
    raw=raw[:a if a>=0 else b]+'\n "distanceCharts": [\n'+',\n'.join(out)+'\n ],'+raw[b:]
    json.loads(raw); DATASET.write_bytes(raw.encode('utf-8'))

if __name__=='__main__':
    extract(sys.argv[1])
    with ProcessPoolExecutor(6) as pool: print('\n'.join(pool.map(run,C)))
    write()
