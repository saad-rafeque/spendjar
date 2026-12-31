"""Draws SpendJar's scene backgrounds from noise. Original artwork, no source pictures.
usage: python3 tool/scenes.py magma|eclipse|aurora|frost assets/scenes [scale]
needs numpy, scipy and pillow"""
import sys, numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter as blur
name, out = sys.argv[1], sys.argv[2]; S = float(sys.argv[3]) if len(sys.argv) > 3 else 1
W, H = int(1200*S), int(2100*S)
rng = np.random.default_rng({'magma':7,'eclipse':21,'aurora':5,'frost':12}[name])
P = rng.permutation(256); P = np.concatenate([P,P,P]); G = rng.normal(size=(256,3)); G /= np.linalg.norm(G,axis=1,keepdims=True); G=G.astype('f4')
def noise(x,y,z):
    xi,yi,zi=[np.floor(a).astype(int) for a in (x,y,z)]; xf,yf,zf=x-xi,y-yi,z-zi
    xi&=255; yi&=255; zi&=255
    u,v,w=[t*t*t*(t*(t*6-15)+10) for t in (xf,yf,zf)]; r=0
    for i in (0,1):
        for j in (0,1):
            for k in (0,1):
                g=G[P[P[P[xi+i]+yi+j]+zi+k]]
                d=g[...,0]*(xf-i)+g[...,1]*(yf-j)+g[...,2]*(zf-k)
                r=r+d*(u if i else 1-u)*(v if j else 1-v)*(w if k else 1-w)
    return r*1.6
def fbm(x,y,z,o=5,g=.5):
    s=0;a=1;n=0
    for _ in range(o): s=s+a*noise(x,y,z); n+=a; a*=g; x,y,z=x*2.03+7.1,y*2.03+3.7,z*2.03+1.3
    return s/n
def ridge(x,y,z,o=4):
    s=0;a=1;n=0
    for _ in range(o): s=s+a*(1-np.abs(noise(x,y,z))*2.2).clip(0,1)**5; n+=a; a*=.55; x,y,z=x*2.1+5.2,y*2.1+1.3,z*2.1+8.4
    return s/n
sm=lambda a,b,x:(lambda t:t*t*(3-2*t))(((x-a)/(b-a)).clip(0,1))
c=lambda h:np.array([int(h[i:i+2],16)/255 for i in (0,2,4)],'f4')
yy,xx=np.mgrid[0:H,0:W].astype('f4'); X,Y=xx/W,yy/W   # units of width
R=H/W
img=np.zeros((H,W,3),'f4')
def add(m,col): img[...]+=m[...,None]*c(col)
def over(m,col): img[...]=img*(1-m[...,None])+m[...,None]*(c(col) if isinstance(col,str) else col)
def stars(n,maxb=1.0,mask=None):
    lay=np.zeros((H,W),'f4'); n=n//2; b=rng.random(n)**6*maxb+.07
    lay[rng.integers(0,H,n),rng.integers(0,W,n)]=b
    big=blur(np.where(lay>.55,lay,0),2.2*S)*14; s=blur(lay,.7*S)*2.6+big
    if mask is not None: s=s*mask
    img[...]+=s[...,None]*np.array([1,.95,.93])
def nebula(cols,f=1.6,z=0,thr=.0,amp=.5,mask=1):
    q=fbm(X*f+3,Y*f,0*X+z,4); 
    for i,h in enumerate(cols):
        n=fbm(X*f+q*1.6+i*4.1,Y*f+q*1.2+i*2.3,0*X+z+i,6)
        add(sm(thr,.62,n)*amp*mask,h)
def sphere(cx,cy,r):
    dx,dy=(X-cx)/r,(Y-cy)/r; d2=dx*dx+dy*dy; ins=d2<1
    z=np.sqrt((1-d2).clip(0)); d=np.sqrt(d2); aa=sm(1+1.4/(r*W),1-1.4/(r*W),d)
    return dx,dy,z,d,aa
def light(dx,dy,z,l): l=np.array(l)/np.linalg.norm(l); return dx*l[0]+dy*l[1]+z*l[2]
if name=='magma':
    img+=c('07050a'); nebula(['5a0d1c','2a0d38','3a0a10'],1.3,2,.02,.75)
    img*=(0.45+.55*sm(-.2,1.2,Y))[...,None]; stars(int(1500))
    # distant dark world with city-like embers
    dx,dy,z,d,aa=sphere(.02,1.36,.62); L=light(dx,dy,z,(-.8,.5,-.15))
    e=ridge(dx*2.6+2,dy*2.6,z*2.6,4); m=sm(.1,.45,fbm(dx*2,dy*2,z*2+4,4))
    t=c('08060b')+ (e**3*1.6*m)[...,None]*c('c04a12')+ (L.clip(0)**.8*.35)[...,None]*c('8b5a72'); over(aa,t)
    # the burning planet
    dx,dy,z,d,aa=sphere(.88,.36,.40); add(np.exp(-((d-1).clip(0)*5.5))*.33*(1-aa),'e04a14')
    f=2.1; wq=fbm(dx*f+9,dy*f,z*f,5); a,b,k=dx*f+wq*1.1,dy*f+wq*1.1,z*f+wq
    rock=fbm(dx*7,dy*7,z*7+3,6); rid=ridge(a,b,k,5); reg=sm(-.28,.32,fbm(dx*1.5+1,dy*1.5+5,z*1.5,4))
    lava=(sm(.26,.72,rid)*1.0+sm(.12,.42,rid)*.34)*(.18+.82*sm(-.45,.12,fbm(dx*1.5+1,dy*1.5+5,z*1.5,4)))
    L=light(dx,dy,z,(.85,-.45,.12)); h=.5+.5*rock
    base=(.028+.03*h)[...,None]*c('ffb0a0')+(sm(-.05,.95,L)*(.35+.65*h))[...,None]*c('a08890')
    glow=blur(lava*aa,9*S)
    t=base+(lava**1.15)[...,None]*c('ff5210')*1.7+(sm(.55,1.1,lava))[...,None]*c('ffb648')*1.1+glow[...,None]*c('d8380a')*.95
    t*=(.55+.45*z**.4)[...,None]; over(aa,t); add(sm(.90,1,d)*aa*(L.clip(0)**.7)*.7,'ffd9d0')
    # rubble belt
    for _ in range(150):
        u=rng.random(); px=u*1.15-.05; py=1.18-px*.55+rng.normal()*.055; r=(rng.random()**4*.013+.0015)
        x0,x1=int((px-r*2)*W),int((px+r*2)*W)+2; y0,y1=int((py-r*2)*W),int((py+r*2)*W)+2
        if x0<0 or y0<0 or x1>W or y1>H: continue
        sx,sy=(X[y0:y1,x0:x1]-px)/r,(Y[y0:y1,x0:x1]-py)/r; q=np.sqrt(sx*sx+sy*sy); an=np.arctan2(sy,sx); ed=1+.22*np.sin(an*3+u*40)+.12*np.sin(an*7+u*9)
        m=sm(1.05,.9,q/ed)[...,None]; l=(sx*.8-sy*.5)*.5+.35; img[y0:y1,x0:x1]=img[y0:y1,x0:x1]*(1-m)+m*(l.clip(.05,1)[...,None]*c('9a8688')*.75)
if name=='eclipse':
    img+=c('05040c'); nebula(['35105e','101a5a','5a0f4c'],1.2,6,.0,.75); stars(1700)
    cx,cy,r=.74,.42,.30; dx,dy=(X-cx)/r,(Y-cy)/r; d=np.sqrt(dx*dx+dy*dy); an=np.arctan2(dy,dx)
    ray=fbm(np.cos(an)*2.2,np.sin(an)*2.2,d*.35,5); st=.75+1.1*ray
    o=(d-1).clip(0); add(np.exp(-o*3.2)*.55*st,'8a4bff'); add(np.exp(-o*9)*.9*(st*.5+.5),'e78bff'); add(np.exp(-o*40)*1.0,'fff0ff')
    aa=sm(1.006,.994,d); over(aa,'020106'); 
    spot=np.exp(-(((X-cx-r*.72)**2+(Y-cy+r*.72)**2)/.0011)); add(spot*1.1,'ffffff'); add(np.exp(-(((X-cx-r*.72)**2+(Y-cy+r*.72)**2)/.02))*.35,'d9a0ff')
if name=='aurora':
    img+=(c('02060d')[None,None]+(sm(1.75,.5,Y)[...,None])*c('03101a')); stars(1500,mask=sm(1.45,.9,Y))
    for i,(h1,h2,y0,am) in enumerate([('19f0a0','1a6bff',.62,.75),('38ffc8','8a3cff',.86,.55),('0fd68a','16a0c8',1.12,.42)]):
        w=fbm(X*1.1+i*5,0*X+i*3.3,0*X+.5,4)*.42; base=y0+w+.10*np.sin(X*4+i*2)
        up=(base-Y); str_=.42+.9*fbm(X*16+w*22+i*9,Y*.35,0*X+i,4); str_=str_.clip(0)
        big=sm(-.35,.4,fbm(X*1.7+i*8,Y*.4,0*X+7,3))
        env=sm(-.05,.05,up)*np.exp(-up.clip(0)*3.4)*str_*big*am
        hi=sm(.05,.55,up); add(env*(1-hi)*1.25,h1); add(env*hi*1.7,h2);
    img[...]=img*.85+.35*np.stack([blur(img[...,k],22*S) for k in range(3)],-1)
    for i,(yb,h,a) in enumerate([(1.38,'071c25',.20),(1.48,'04121a',.24),(1.60,'02090e',.16)]):
        rd=yb-(1-np.abs(fbm(X[0]*(1.7+i)+i*9,0*X[0]+i,0*X[0]+2,7))*2.1)*a; m=sm(-.0012,.0012,Y-rd[None]); lit=np.exp(-(Y-rd[None]).clip(0)*16)
        over(m,c(h)*(1+1.6*lit[...,None]))
if name=='frost':
    img+=c('03060e'); nebula(['0b2a6a','0a4a6a','1b1450'],1.2,9,.0,.75); stars(1700)
    cx,cy,r=.80,.40,.36; dx,dy,z,d,aa=sphere(cx,cy,r); add(np.exp(-((d-1).clip(0)*5))*.38*(1-aa),'2a8cff')
    t0=.38; ax,ay=dx*np.cos(t0)+dy*np.sin(t0),-dx*np.sin(t0)+dy*np.cos(t0)
    q=fbm(ax*1.6,ay*3,z*1.6,4); q2=fbm(ax*2+q*2.2,ay*7+q*2.2,z*2,6); b=.5+.5*np.sin(ay*13+q*5+q2*4)
    col=c('0c3a86')*(1-b[...,None])+c('8fd0ff')*b[...,None]; col=col+(sm(.15,.6,q2))[...,None]*.35
    L=light(dx,dy,z,(.75,-.6,.22)); sh=sm(-.12,.95,L)
    fr=np.sqrt((ax)**2+(ay*4.2)**2); ringm=lambda q:sm(1.28,1.36,q)*sm(2.25,2.1,q)*(.5+.5*np.sin(q*34+np.sin(q*13)*2))*(1-.85*sm(.03,.0,np.abs(q-1.78)))
    rg=ringm(fr); back=(ay<0); 
    lit=(.35+.65*sm(-1.2,1.2,dx*.75-dy*.6)); add(np.where(back,rg,0)*.42*lit*(1-aa),'a9d4ff')
    shadow=1-.55*ringm(np.sqrt(ax**2+((ay-.10)*4.2)**2))
    over(aa,col*(sh*shadow)[...,None]*.95+c('02050c')); add(sm(.86,1,d)*aa*L.clip(0)*.75,'bfe6ff')
    add(np.where(~back,rg,0)*.5*lit,'c5e3ff')
    dx,dy,z,d,aa=sphere(.16,1.22,.075); L=light(dx,dy,z,(.75,-.6,.22)); over(aa,(sm(0,1,L)*(.6+.4*fbm(dx*4,dy*4,z*4,5)))[...,None]*c('b6c4d8')+c('04070e'))
img=1-np.exp(-img*1.35) if name!='aurora' else 1-np.exp(-img*1.25)
img=np.clip(img,0,1)**(1/1.12)
img+=(rng.random(img.shape[:2])[...,None]-.5)/170   # hides banding
Image.fromarray((img.clip(0,1)*255).astype('u1')).save(f'{out}/{name}.webp',quality=86,method=6)
# The part that breathes: bright, coloured light only, added on top in the app at half size.
im=img.clip(0,1); lum=im.max(-1); sat=lum-im.min(-1); k={'magma':sm(.30,.8,sat),'eclipse':sm(.45,.95,lum),'aurora':sm(.18,.6,sat),'frost':sm(.35,.8,sat)}[name]
g=im*k[...,None]; g=np.stack([blur(g[...,i],5*S) for i in range(3)],-1)*.9
Image.fromarray((g.clip(0,1)*255).astype('u1')).resize((W//2,H//2)).save(f'{out}/{name}_glow.webp',quality=80,method=6)
