from mesh import *
from random import Random
from math import pi

def clip(poly, distance):
    out=[]
    for a,b in zip(poly,poly[1:]+poly[:1]):
        da,db=distance(a),distance(b)
        if da>=-1e-8:
            out.append(a)
        if da*db < -1e-10:
            t=da/(da-db)
            out.append(tuple(u+(v-u)*t for u,v in zip(a,b)))
    return out

def wall(variant):
    a=Model('rock_wall_'+variant,260,tile_studs=[24,0,21])
    # Clip a repeating field of stone plates, so a stone can straddle a panel joint.
    seeds=[(-7.3,3.5),(4.4,6.1),(-2.6,14.6),(9.3,16.8)]
    field=[(x+24*i,z+21*j,k) for i in range(-2,3) for j in range(-2,3)
           for k,(x,z) in enumerate(seeds)]
    perimeter={}
    def deposit(face,value):
        for axis,edge,sgn in ((0,-12,1),(0,12,-1),(2,0,1),(2,21,-1)):
            face=clip(face,lambda p:(p[axis]-edge)*sgn)
            if len(face)<3:
                return
        def shape(p):
            x,y,z=p
            w=sin(pi*(x+12)/24)*sin(pi*z/21)
            if variant=='b':
                x+=2.1*w*sin(z*.24+.3)
                z+=2.4*w*cos(x*.21)
                y+=w*(.54*sin(x*.48)-.22)
                y+=max(0,-y-2.8)*.72*w
            return (round(x,5),round(y,5),round(z,5))
        face=[shape(p) for p in face]
        a.face('Tint',face,grey(value))
        for p,q in zip(face,face[1:]+face[:1]):
            if any(abs(p[k]-v)<1e-5 and abs(q[k]-v)<1e-5 for k,v in ((0,-12),(0,12),(2,0),(2,21))):
                perimeter[tuple(sorted((p,q)))]=(p,q)
    for x,z,k in field:
        if not (-22<x<22 and -11<z<32):
            continue
        poly=[(x-20,z-20),(x+20,z-20),(x+20,z+20),(x-20,z+20)]
        for u,v,_ in field:
            if (x,z)==(u,v) or (u-x)**2+(v-z)**2>37**2:
                continue
            poly=clip(poly,lambda p:((u+x)/2-p[0])*(u-x)+((v+z)/2-p[1])*(v-z))
        outer=[(px,-.52,pz) for px,pz in poly]
        inset=[(x+.81*(px-x),-(2.0+.35*sin(tau*px/24+tau*pz/21)),z+.79*(pz-z)) for px,pz in poly]
        peak=(x-.9,-(2.64+.13*k),z+.9)
        split=variant=='b' and k in (1,2)
        if split:
            # Two interior stones break on different diagonals. All perimeter cuts stay fixed.
            shift=k-1
            outer=outer[shift:]+outer[:shift]
            inset=inset[shift:]+inset[:shift]

        for i,p in enumerate(outer):
            j=(i+1)%len(outer)
            q=outer[j]
            elevation=((p[2]+q[2])/2-z)/7
            val=175+elevation*49+(i*3+k*5)%14
            deposit([p,q,inset[j],inset[i]],val)
            if not split:
                deposit([inset[i],inset[j],peak],203+elevation*17+(i*7+k*9)%15)
        if split:
            for border in (inset[:4],inset[3:]+[inset[0]]):
                cx=sum(p[0] for p in border)/4
                cz=sum(p[2] for p in border)/4
                shelf=[(.80*px+.20*cx,-2.72-.16*sin(px),.80*pz+.20*cz) for px,_,pz in border]
                for j,p in enumerate(border):
                    n=(j+1)%4
                    deposit([p,border[n],shelf[n],shelf[j]],155+18*j)
                    deposit([shelf[j],shelf[n],(cx,-3.1,cz)],194+9*j)
    for axis,level,t in ((0,-12,2),(0,12,2),(2,0,0),(2,21,0)):
        edges=[(p,q) for p,q in perimeter.values() if abs(p[axis]-level)<1e-5 and abs(q[axis]-level)<1e-5]
        start=min((p for seg in edges for p in seg),key=lambda p:p[t])
        end=max((p for seg in edges for p in seg),key=lambda p:p[t])
        bp,bq=(start[0],0,start[2]),(end[0],0,end[2])
        profile=sorted({p for seg in edges for p in seg},key=lambda p:p[t])+[bq,bp]
        if edges[0][1][t]>edges[0][0][t]:
            profile.reverse()
        a.face('Tint',profile,grey(145))
    a.face('Tint',[(-12,0,21),(12,0,21),(12,0,0),(-12,0,0)],grey(150))
    return a

def rock(a,role,x,y,z,width,height,n,seed,colors=None,depth=.74):
    rng=Random(seed)
    shape=[rng.uniform(.77,1.1) for i in range(n)]
    angles=[tau*(i+rng.uniform(-.13,.13))/n for i in range(n)]
    rows=[]
    for lev,(zfrac,scale,shift) in enumerate(((0,.79,0),(.38,1,0),(.89,.71,.08))):
        row=[]
        for i,(r,ang) in enumerate(zip(shape,angles)):
            dz=0 if lev==0 else rng.uniform(-.1,.1)
            row.append(((r*scale*cos(ang)+shift)*width/2+x,r*scale*sin(ang)*depth*width/2+y,z+(zfrac+dz)*height))
        rows.append(row)
    rows.append([(x+width*.07,y-height*.05,z+height)])
    paints=[[grey(rng.randrange(low,high)) for i in range(n)] for low,high in ((146,171),(183,215),(216,246))] if colors is None else colors
    a.loft(role,rows,paints)
    
def boulder(i):
    size=(3,6,10)[i]
    a=Model('boulder_'+'abc'[i],(60,90,120)[i])
    rock(a,'Tint',0,0,0,11.2 if i==2 else size,size*(.60,.53,.48)[i],(7,8,9)[i],(23,42,87)[i],depth=(.83,.9,.77)[i])
    if i==2:
        rock(a,'Tint',-2.8,-1.2,0,4,1.8,6,31)
    return a

def pillar():
    a=Model('rock_pillar',220)
    rows=[]
    levels=[(0,3.6,0), (1.7,3.65,.03),(5.6,2.75,-.07),(13,2.26,-.13),
            (16.7,2.38,-.10),(17.5,2.02,-.07),(28.7,2.20,.04),
            (34.3,2.63,.13),(39.2,3.48,.06),(42,3.78,0)]
    for j,(z,r,rot) in enumerate(levels):
        row=[]
        for i in range(9):
            ang=tau*i/9+rot
            zz=z if j in (0,len(levels)-1) else z+.61*sin(ang+1)+.21*cos(2*ang)
            rr=r*(.79 if i in (1,4,7) else 1)
            row.append((rr*cos(ang)+.25*sin(z*.23),.93*rr*sin(ang)+.35*sin(z*.17),zz))
        rows.append(row)
    a.loft('Tint',rows,[[grey(base+(i*17)%33-(17 if i in (1,4,7) else 0)) for i in range(9)]
        for base in (163,199,175,189,208,159,180,172,151)],cap=grey(240))
    for end in (0,42):
        sign=1 if end==0 else -1
        for i in range(3):
            theta=tau*(i/3+.10)+(0 if end==0 else .37)
            def rib(rad,offset,z):
                return (rad*cos(theta)-offset*sin(theta),rad*sin(theta)+offset*cos(theta),end+sign*z)
            base=[rib(2.6,-.72,.05),rib(3.77,0,.05),rib(2.6,.77,.05),rib(1.70,0,.05)]
            apex=rib(2.05,.17,8.9+i*1.1)
            if sign<0:
                base.reverse()
            a.loft('Tint',[base,[apex]],[[grey(191),grey(224),grey(176),grey(158)]])
    return a

def stalactites():
    a=Model('stalactites',160)
    a.loft('Tint',[ring(8,3.6,-.72,aspect=.59),ring(8,5,0,aspect=.64)],
            [[grey(155),grey(171),grey(160)]],cap=grey(226))
    for i,(x,y,r,h) in enumerate(((-2.9,.12,1,4.8),(-.85,.74,1.68,9),(1.52,.38,1.24,6.3),(3.31,-.1,.77,2.6),(-.56,-1.3,.79,3.9))):
        n=5
        a.loft('Tint',[ring(n,0,-h,x-.23,y-.1),ring(n,r*.63,-h*.43,x+.12,y,angle=i),
                ring(n,r,-.38,x,y,angle=i+.1)],[[grey(185),grey(224),grey(166),grey(198),grey(215)],
                [grey(164),grey(190),grey(148),grey(177),grey(182)]],cap=grey(155))
    return a

def ledge():
    a=Model('ledge_trim',40,'#FFFFFF',tile_studs=[4,0,0])
    def extrusion(role,loop,colors):
        rings=[[(x,y,z) for y,z in loop] for x in (-2,2)]
        a.loft(role,rings,[colors],cap=vary(colors,0))
    extrusion('Tint',[(-.57,0),(.61,0),(.75,.19),(.75,1.02),(.51,1.2),(-.54,1.2),(-.75,.91),(-.75,.28)],
              [grey(v) for v in (135,166,175,210,243,216,180,152)])
    extrusion('Glow',[(-.745,.904),(-.539,1.188),(-.554,1.20),(-.75,.930)],['#FFFFFF'])
    return a
