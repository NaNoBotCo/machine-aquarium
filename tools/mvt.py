"""Reads vector tiles out of a .pmtiles archive with the pmtiles command, for tools/places.py."""
import subprocess,gzip,math,os,pickle
CACHE=os.environ.get('PLACES_CACHE','/tmp/places-cache');os.makedirs(CACHE,exist_ok=True)
def vi(b,i):
    r=s=0
    while True:
        x=b[i]; i+=1; r|=(x&127)<<s; s+=7
        if x<128: return r,i
def msg(b):
    i=0;n=len(b)
    while i<n:
        k,i=vi(b,i); f,w=k>>3,k&7
        if w==0: v,i=vi(b,i)
        elif w==2: l,i=vi(b,i); v=b[i:i+l]; i+=l
        elif w==5: v=b[i:i+4]; i+=4
        else: v=b[i:i+8]; i+=8
        yield f,w,v
def pk(b):
    i=0;o=[]
    while i<len(b): v,i=vi(b,i); o.append(v)
    return o
zz=lambda n:(n>>1)^-(n&1)
def tile(path,z,x,y,want):
    r=subprocess.run(['pmtiles','tile',path,str(z),str(x),str(y)],capture_output=True)
    b=r.stdout
    if not b: return {}
    if b[:2]==b'\x1f\x8b': b=gzip.decompress(b)
    out={}
    for f,w,L in msg(b):
        if f!=3: continue
        name='';ext=4096;keys=[];vals=[];fe=[]
        for g,_,v in msg(L):
            if g==1: name=v.decode()
            elif g==2: fe.append(v)
            elif g==3: keys.append(v.decode())
            elif g==4:
                for h,ww,u in msg(v): vals.append(u.decode('utf8','replace') if h==1 else (zz(u) if h==6 else u))
            elif g==5: ext=v
        if name not in want: continue
        for q in fe:
            tg=[];ty=0;geo=[]
            for g,_,v in msg(q):
                if g==2: tg=pk(v)
                elif g==3: ty=v
                elif g==4: geo=pk(v)
            pr={keys[tg[i]]:vals[tg[i+1]] for i in range(0,len(tg),2)}
            i=0;X=Y=0;ps=[];cur=[]
            while i<len(geo):
                c=geo[i];i+=1;op,n=c&7,c>>3
                if op==7: cur and cur.append(cur[0]); continue
                for _ in range(n):
                    X+=zz(geo[i]);Y+=zz(geo[i+1]);i+=2
                    if op==1: cur=[];ps.append(cur)
                    lon=(x+X/ext)/2**z*360-180; lat=math.degrees(math.atan(math.sinh(math.pi*(1-2*(y+Y/ext)/2**z)))); cur.append((lon,lat))
            out.setdefault(name,[]).append((ty,pr,ps))
    return out
def tx(lon,lat,z): n=2**z; return int((lon+180)/360*n),int((1-math.asinh(math.tan(math.radians(lat)))/math.pi)/2*n)
def box(path,z,w,s,e,n,want,tag):
    f=os.path.join(CACHE,f'{tag}-{z}.pkl')
    if os.path.exists(f): return pickle.load(open(f,'rb'))
    x0,y1=tx(w,s,z);x1,y0=tx(e,n,z);o={}
    for x in range(x0,x1+1):
        for y in range(y0,y1+1):
            for k,v in tile(path,z,x,y,want).items(): o.setdefault(k,[]).extend(v)
    pickle.dump(o,open(f,'wb')); return o
