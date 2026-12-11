from forms6 import *
from cargo import slag, boltgem, VOLT, COSMIC, AMETHYST, EMBER
MOLT=['#FF4925','#FF751F','#FFA32B','#FFDA53']
CHARGE=['#8A79E4','#889AFF','#C9DEFF','#766ACD']
STAR=['#B658C5','#EB63C4','#E397F6','#93FFE0','#F3CEFF']
def fallen(a,m):
    small=Model('mineral',100)
    slag(small)
    absorb(a,small,m)
def node(k):
    a=Model(('node_emberstone','node_storm_vein','node_stardust')[k],660,'#FFFFFF')
    base=[['#513448','#684259','#7A4C61'],['#465D56','#324E51','#536B5E'],['#53456F','#64547F','#725B8D']][k]
    rocky(a,0,0,0,7.9,1.30,78,[base,base,base],B)
    for j,(x,y,r,h) in enumerate([(-1.87,.42,.91,2.21),(.15,.72,1.2,2.93),(1.65,-.13,.96,2.23),(-.6,-1.12,.82,1.76)]):
        z=.61 if j!=1 else .77
        if k==0:
            fallen(a,transform(x,y,z,rz=j*.97)@Matrix.Diagonal(Vector((r,r,h/1.29,1))))
        elif k==1:
            if j==2:
                gem=transform(x,y,z+.86,rz=-.20,rx=1.29,ry=.11)@Matrix.Scale(1.22,4)
                boltgem(a,gem)
            else:
                levels=[(z,r*.83),(z+h*.32,r*1.14),(z+h*.44,r*.98),(z+h*.65,r),(z+h,r*.54)]
                ribs=[ring(5,rr,zz,x+(zz-z)*.15,y,aspect=.74,angle=j*.48) for zz,rr in levels]
                for n,paint in enumerate([VOLT,VOLT,['#FFE846','#F2FFF8','#FFDA31'],VOLT]):
                    a.loft(G if n==2 else B,ribs[n:n+2],[paint],bottom=n==0,top=False)
                a.face(G,ribs[-1],'#FFF7A3')
            if j==0:
                jewel(a,(x-.42,y-.11,z+.9),.42,.95,AMETHYST,G,5,-.4)
        else:
            rocky(a,x,y,z,r*2.33,h*.65,33+j,[COSMIC,COSMIC,COSMIC],B)
            cutstar(a,r*.66,.21,[ICE,'#FFD8FF','#FF9DF0'],transform(x,y-.04,z+h*.74,rx=.63,rz=.22*j),G,4,.3)
    return a
def river(a,x,y,s,w,points):
    # Each cross section has a bright central current and two darker banks.
    rows=[]
    for dx,dy,z,width in points:
        rows.append([(x+dx*s+offset*w*width,y+dy*s,z*s+lift*s) for offset,lift in
                     [(-1,0),(-.64,.035),(-.18,.10),(.20,.13),(.70,.055),(1,0)]])
    for i,(u,v) in enumerate(zip(rows,rows[1:])):
        for j,c in enumerate(['#FF5229','#FF851E','#FFDE58','#FFAA28','#FF6821']):
            a.face(G,[u[j],v[j],v[j+1],u[j+1]],c)
        for j in (0,5):
            p,q=u[j],v[j]
            a.face(G,[p,q,(q[0],q[1],q[2]-.09*s),(p[0],p[1],p[2]-.09*s)],'#F64B2A')
def lava(i):
    a=Model('magma_falls_'+'sml'[i],650,'#FFFFFF')
    factor=(.54,.95,1.79)[i]
    # Basalt ledges are wider at the base. The lava spills over two different lips.
    def cliff(x,y,w,d,h,base,seed):
        rng=Random(seed)
        loop=rounded(w,d,.35*min(w,d),1)
        a.loft(T,[[(x+px*f+shift,y+py*f,base+z+dz*(.27*sin(k*2+seed))) for k,(px,py) in enumerate(loop)] for z,f,shift,dz in
                  [(0,.83,0,0),(.35*h,1,.04,1),(.86*h,.89,-.06,1),(h,.72,.04,0)]],
               [[grey(rng.randint(low,high)) for k in loop] for low,high in [(138,185),(184,224),(203,245)]],cap=grey(229))
    cliff(-.25,.96,6.0,3.25,9.5,0,13)
    cliff(-.25,-.63,5,3.3,3.78,0,71)
    river(a,-.25,0,1,1.15,[(.03,1.52,9.56,.74),(0,-.31,9.56,.88),(.10,-.77,9.12,.96),(.10,-.93,4.14,.86),(-.05,-1.42,3.84,.94),(.03,-2.08,3.82,1),(.21,-2.40,3.08,.94),(.24,-2.50,.38,.96),(.33,-3.21,.16,1.38),(.54,-4.0,.06,.70)])
    if i>0:
        cliff(2.15,1.05,2.65,2.65,6.77,0,41)
        river(a,2.17,0,1,.42,[(0,1.2,6.79,1),(0,-.06,6.85,1),(.08,-.51,6.32,.9),(.1,-.71,.68,1),(.03,-1.55,.09,1.4)])
    for j in range(2+i):
        rocky(a,-2.55+j*1.60,-2.35+(j%2)*.30,0,1.64,1.2+(j%2)*.44,44+j)
    # Cuts in exposed basalt at either side of the waterfall.
    for x,h,sg in [(-2.05,7.6,-1),(1.42,3.15,1)]:
        pts=[(x,-.48 if h>4 else -2.01,h),(x+sg*.23,-.56 if h>4 else -2.20,h-.74),(x-sg*.18,-.64 if h>4 else -2.29,h-1.16)]
        for p,q in zip(pts,pts[1:]): beam(a,p,q,.11,'#FFC636',G,5)
    rescale(a,factor)
    return a
def rescale(a,factor):
    for role,faces in a.faces.items():
        a.faces[role]=[([tuple(v*factor for v in p) for p in pts],col) for pts,col in faces]
    a.pivots={role:tuple(v*factor for v in p) for role,p in a.pivots.items()}
def storm(i):
    a=Model('storm_rod_'+'sml'[i],1200,'#FFFFFF')
    rocky(a,0,.06,0,6.3,1.56,51)
    def mast(x,y,h):
        f=h/8
        m=transform(x,y,1.12)@Matrix.Scale(f,4)
        lathe(a,[(0,1.14),(.28,1.23),(.64,.96),(.80,.55),(5.64,.35),(6.28,.26),(7.65,.08)],
              [EDGE,GOLD,BLUE,'#507C81',GOLD,PALE],m,n=8)
        for j in range(3):
            z=2.1+j*.83
            profile=[(z,.36),(z+.10,1.08-j*.1),(z+.40,1.13-j*.1),(z+.54,.51),(z+.54,.32)]
            ribs=[xf(ring(10,rr,zz,angle=pi/10),m) for zz,rr in profile]
            for k,paint in enumerate([BLUE,'#FFE846','#F2FFF8',BLUE,F]):
                a.loft(G if k in (1,2) else B,[ribs[k],ribs[(k+1)%5]],[paint],bottom=False,top=False)
        jewel(a,(x,y,1.12+5.76*f),.72*f,1.83*f,['#FFE846','#F2FFF8','#FFE12F'],G,5)
    mast(-.37,.51,8.6)
    if i>0:
        mast(1.78,-.21,4.5)
        pts=[(-.30,.54,7.62),(.78,.30,6.29),(.47,.26,6.28),(1.77,-.18,4.82)]
        for p,q in zip(pts,pts[1:]): beam(a,p,q,.17,'#F2FFF8',G,5)
    for j in range(2+i):
        x,y=(-2.02+j*.93,-.87+(j%2)*.25)
        jewel(a,(x,y,.60),.52+.11*(j%2),2.40+.55*(j%2),CHARGE,G,5,(j-1.4)*.24,j*.53)
    rescale(a,(.54,1.02,1.89)[i])
    return a
def starhero(i):
    a=Model('star_shards_'+'sml'[i],750,'#FFFFFF')
    rocky(a,0,.18,0,6.38,1.66,37)
    # The broken socket remains on the rock while its star and nearby splinters bob together.
    for j in range(4+i):
        t=j*tau/(4+i)+.31
        jewel(a,(1.75*cos(t),.95*sin(t),.62),.36,1.50+.46*(j%2),STAR,G,5,.33*cos(t),t)
    m=transform(0,0,5.12,rz=.05,rx=1.20)
    cutstar(a,2.74,.76,STAR,m,'Bob',5,.48)
    cutstar(a,1.35,.36,[ICE,WHITE,'#FFE2FF'],m@transform(z=.51),'Bob',5,.47)
    for j in range(3+i):
        t=-.50+j*tau/(3+i)
        x,y=2.88*cos(t),.70*sin(t)
        jewel(a,(x,y,3.4+1.65*sin(t)),.32,1.42,STAR,'Bob',4,.43*cos(t),t)
    a.pivots['Bob']=(0,0,5.12)
    rescale(a,(.65,1.20,2.34)[i])
    return a

