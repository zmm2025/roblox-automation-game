"""What sets each layer's cave apart: one or two shapes that only that layer has. Built on kit 4's forms."""
import sys
from pathlib import Path
sys.dont_write_bytecode=True
HERE=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(HERE.parent/'kit4/scripts'))
from forms6 import *
# forms6 has a ROOT of its own, kit 4's.
ROOT=HERE

STEEL='#507C81'
VOLT=['#FFE846','#F2FFF8','#FFDA31']
STEM=['#98DBCE','#ACEDD2','#C2F9DB','#8FD0C4']
BULB=['#B6FFDC','#66F7B1','#91FFCD']
CAP=['#FF58A4','#EF389A','#FF67A7','#E83292']
STAR=['#B658C5','#EB63C4','#E397F6','#93FFE0','#F3CEFF']

def volume(faces):
    # Six times the volume inside a closed set of faces. Negative when they face inwards.
    total=0
    for points,_ in faces:
        p=Vector(points[0])
        for q,r in zip(points[1:],points[2:]):
            total+=p.dot(Vector(q).cross(Vector(r)))
    return total

def closed(a,role,build):
    # Runs `build`, then checks that the faces it added to `role` are a solid that faces outwards.
    before=len(a.faces[role])
    build()
    assert volume(a.faces[role][before:])>0,(a.name,role,'faces inwards')

def bar(a,w,d,h,color,m=Z,role=B,cap=None,bevel=.16):
    # A square timber with its ends drawn in, standing on local z.
    loop=[(-w/2,-d/2),(w/2,-d/2),(w/2,d/2),(-w/2,d/2)]
    b=min(bevel,h*.3)
    def scaled(z,inset):
        return xf([(x-inset*(1 if x>0 else -1),y-inset*(1 if y>0 else -1),z) for x,y in loop],m)
    closed(a,role,lambda:a.loft(role,[scaled(0,b),scaled(b,0),scaled(h-b,0),scaled(h,b)],[color]*3,cap=cap))

def strut(a,p,q,r,color,role=B,n=4):
    closed(a,role,lambda:beam(a,p,q,r,color,role,n))

def frame():
    """A gold-banded pit prop: two posts, a lintel and two braces. The cave's lantern hangs from the lintel."""
    a=Model('mine_frame',460,'#FFFFFF')
    half,top=5.2,12.4
    for side in (-1,1):
        x=side*half
        bar(a,2.5,2.5,1.1,EDGE,transform(x,0,0),cap=F)
        bar(a,1.5,1.5,top-1.1,F,transform(x,0,1.1))
        for z in (2.3,9.6):
            bar(a,1.95,1.95,.62,GOLD,transform(x,0,z),cap=PALE,bevel=.12)
        strut(a,(x,0,8.0),(side*2.3,0,top+.2),.46,EDGE)
    bar(a,1.9,13.6,1.7,F,transform(0,0,top,rz=pi/2),cap=EDGE)
    # A pale strip along the top edge catches the light, as the machines' gold bands do.
    bar(a,1.5,13.1,.24,GOLD,transform(0,0,top+1.7,rz=pi/2),cap=PALE,bevel=.08)
    for side in (-1,1):
        bar(a,2.1,.7,1.9,GOLD,transform(side*half,0,top-.1,rz=pi/2),cap=PALE,bevel=.1)
    closed(a,G,lambda:jewel(a,(0,-.95,top+.2),.62,1.3,['#19D3C5','#BEFFF1','#3DE0FF'],G,5))
    return a

def vines():
    """Roots that hang from the rock, each ending in a glowing bulb. Its top is flat, to sit in the ceiling."""
    a=Model('hanging_vines',520,'#FFFFFF')
    closed(a,T,lambda:a.loft(T,[ring(7,2.5,-.8,aspect=.62),ring(7,3.5,0,aspect=.66)],
        [[grey(v) for v in (150,172,160,181,166,158,176)]],cap=grey(226)))
    rng=Random(64)
    strands=[(-2.5,.25,9.5,.62),(-1.35,-.75,15.5,.9),(-.2,.6,6.2,.55),(.75,-.5,17.5,1.02),
             (1.75,.55,11.5,.74),(2.75,-.2,7.4,.6),(.1,-1.2,4.6,.5)]
    for k,(x,y,length,size) in enumerate(strands):
        sway,phase=.42+.05*k,k*1.7
        def at(t,r):
            # t runs from the bulb, 0, up to the rock, 1.
            drop=length*(1-t)
            return ring(4,r,-.5-drop,x+sway*sin(drop*.34+phase),y+sway*.6*cos(drop*.27+phase),angle=k*.5+t)
        closed(a,B,lambda:a.loft(B,[at(0,.24),at(.34,.31),at(.7,.38),at(1,.5)],
            [STEM[k%4:]+STEM[:k%4]]*3,cap=STEM[1]))
        cx,cy,cz=x+sway*sin(length*.34+phase),y+sway*.6*cos(length*.27+phase),-.5-length
        closed(a,G,lambda:a.loft(G,[[(cx,cy,cz-size*1.5)],ring(5,size*.92,cz-size*.86,cx,cy,angle=k),
            ring(5,size,cz-size*.34,cx,cy,angle=k+.2),ring(5,size*.38,cz+.12,cx,cy,angle=k+.3)],
            [BULB,BULB[1:]+BULB[:1],BULB],cap=BULB[0]))
        if k in (1,3,4):
            # A little cap grows part of the way down the long ones.
            t=rng.uniform(.42,.6)
            drop=length*(1-t)
            mx,my,mz=x+sway*sin(drop*.34+phase),y+sway*.6*cos(drop*.27+phase),-.5-drop
            closed(a,B,lambda:a.loft(B,[ring(6,.95*size,mz,mx,my),ring(6,.62*size,mz+.42*size,mx,my),
                [(mx,my,mz+.74*size)]],[CAP,CAP[1:]+CAP[:1]]))
    return a

def basalt():
    """Six-sided columns of cooled lava, stepped like organ pipes, with lava still bright in two of the joints."""
    a=Model('basalt_columns',460,'#FFFFFF')
    rng=Random(18)
    columns=[(0,1.25,1.55,16),(-2.65,.95,1.45,12.4),(2.7,1.05,1.5,13.7),(-1.35,-1.2,1.42,9.1),
             (1.4,-1.3,1.45,7.3),(-4.0,-1.0,1.32,5.3),(4.05,-.9,1.36,4.2),(-5.2,1.15,1.22,7.9)]
    for k,(x,y,r,h) in enumerate(columns):
        tilt=rng.uniform(0,tau)
        def top(radius,z):
            # The broken end slopes a different way on each column.
            return [(px,py,pz+.26*sin(tilt+tau*i/6)) for i,(px,py,pz) in enumerate(ring(6,radius,z,x,y,angle=pi/6))]
        sides=[[grey(rng.randint(low,high)) for _ in range(6)] for low,high in ((132,176),(186,226))]
        closed(a,T,lambda:a.loft(T,[ring(6,r*1.04,0,x,y,angle=pi/6),top(r,h-.34),top(r*.84,h)],sides,cap=grey(236)))
    closed(a,T,lambda:rocky(a,3.3,-3.3,0,2.5,1.5,29))
    # Cuts of bright lava up the fronts of the two columns at the front, as on the falls.
    for x,h,side in [(-1.35,8.2,-1),(1.4,6.3,1)]:
        y=-2.72
        cut=[(x-side*.2,y,h),(x+side*.34,y-.03,h-1.5),(x-side*.3,y-.03,h-3.1),(x+side*.16,y,h-4.6)]
        for p,q in zip(cut,cut[1:]):
            strut(a,p,q,.15,'#FFC636',G,5)
    # A pool at their foot, with a hotter middle.
    pool=[(-1.5+2.9*cos(t)*(1+.12*sin(3*t)),-4.3+1.5*sin(t)*(1+.1*cos(2*t)),.07) for t in (tau*i/9 for i in range(9))]
    inner=[(-1.5+(px+1.5)*.5,-4.3+(py+4.3)*.5,.16) for px,py,_ in pool]
    closed(a,G,lambda:a.loft(G,[[(px,py,0) for px,py,_ in pool],pool,inner],
        [['#F64B2A'],['#FF5229','#FF851E','#FF6821']],cap='#FFDE58'))
    return a

def rib():
    """A machined buttress that stands against the rock and reaches over to the ceiling, as a vault's does."""
    a=Model('vault_rib',420,'#FFFFFF')
    side=Matrix(((0,0,1,0),(1,0,0,0),(0,1,0,0),(0,0,0,1)))
    profile=[(1.2,0),(1.2,42),(-12,42),(-12,41.1),(-7.6,38.9),(-3.3,33.2),(-1.2,26),(-1.2,0)]
    paints=[[STEEL,F,EDGE,STEEL,STEEL,STEEL,EDGE,F]]
    closed(a,B,lambda:prism(a,profile,[(-1.2,1),(1.2,1)],paints,side,cap=STEEL))
    bar(a,4.2,3.7,2.3,F,transform(0,-.1,0),cap=EDGE,bevel=.3)
    for z in (6.2,15.8,25.2):
        bar(a,3.0,3.0,.85,GOLD,transform(0,0,z),cap=PALE,bevel=.14)
    for low,high in ((7.6,15.2),(17.2,24.6)):
        bar(a,.72,.3,high-low,VOLT[0],transform(0,-1.3,low),G,cap=VOLT[1],bevel=.1)
    # A lamp hangs from the end of the arch.
    bar(a,1.5,1.5,.7,GOLD,transform(0,-10.6,40.5),cap=EDGE,bevel=.14)
    closed(a,G,lambda:a.loft(G,[[(0,-10.6,37.9)],ring(5,.86,38.9,0,-10.6,angle=.2),ring(5,.95,39.8,0,-10.6,angle=.2),
        ring(5,.55,40.5,0,-10.6,angle=.2)],[VOLT,VOLT[1:]+VOLT[:1],VOLT],cap=VOLT[0]))
    front=transform(0,-1.95,1.2,rx=pi/2)
    closed(a,G,lambda:badge(a,BOLT,.86,front,VOLT[0],G,.12))
    return a

def cloud():
    """A storm cloud of flat-bottomed puffs. Its top is flat, to sit against the ceiling."""
    a=Model('storm_cloud',420)
    rng=Random(53)
    for x,y,w,h in [(0,0,9.4,5.2),(-5.3,.6,6.6,3.9),(5.5,-.4,7.0,4.2),(-1.9,-2.9,5.2,3.2),(2.5,3.0,5.4,3.4)]:
        shape=[rng.uniform(.84,1.1) for _ in range(8)]
        def row(scale,z):
            return [(x+scale*s*w/2*cos(tau*i/8+.2),y+scale*s*.72*w/2*sin(tau*i/8+.2),z+rng.uniform(-.14,.14))
                    for i,s in enumerate(shape)]
        flat=[(px,py,0) for px,py,_ in row(.82,0)]
        paints=[[grey(rng.randint(low,high)) for _ in range(8)] for low,high in ((118,150),(160,196),(204,236))]
        closed(a,T,lambda:a.loft(T,[[(x+.2,y-.1,-h)],row(.66,-h*.76),row(1,-h*.36),flat],paints,cap=grey(210)))
    return a

def bolt():
    """One stroke of lightning, hanging from its top end."""
    a=Model('storm_bolt',60,'#FFFFFF')
    size=3.0
    # Upright, facing the front, with the top of the stroke at the origin.
    upright=transform(0,0,-.96*size)@Matrix.Rotation(pi/2,4,'X')
    closed(a,G,lambda:prism(a,[(x*size,y*size) for x,y in BOLT],[(-.3,.88),(0,1),(.3,.88)],
        [[VOLT[0],VOLT[2]],[VOLT[2],VOLT[0]]],upright,G,cap=VOLT[1]))
    return a

def orbit():
    """A ring of light that turns about a star, with five small stars riding on it."""
    a=Model('star_ring',320,'#FFFFFF')
    radius,n=8,20
    section=[(-.5,radius),(0,radius+.36),(.5,radius),(0,radius-.36)]
    loops=[ring(n,r,z,angle=pi/n) for z,r in section]
    before=len(a.faces[G])
    a.loft(G,loops+[loops[0]],[[STAR[1],STAR[2]],[STAR[2],STAR[4]],[STAR[3],STAR[4]],[STAR[0],STAR[1]]],bottom=False,top=False)
    assert volume(a.faces[G][before:])>0
    for k in range(5):
        t=tau*k/5+.3
        m=transform(radius*cos(t),radius*sin(t),0,rz=t)@Matrix.Rotation(pi/2,4,'Y')
        closed(a,G,lambda:cutstar(a,1.15,.34,['#BEFFF1','#FFD8FF','#F5FBFF'],m,G,4,.36))
    return a

MODELS=[frame,vines,basalt,rib,cloud,bolt,orbit]
