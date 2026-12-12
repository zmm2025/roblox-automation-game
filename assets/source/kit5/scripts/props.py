"""Deepbelt event meshes in studs. Run build.py in Blender 4.3."""
from pathlib import Path
from math import pi, sin, cos, tau
from random import Random
import sys
sys.dont_write_bytecode=True
ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT.parents[2]/'assets/source'
sys.path.insert(1,str(SOURCE/'kit3/scripts'))
from mesh import Model, ring, grey, Vector as V, reset, bpy, kit

B,G,T,S,D='Body','Glow','Tint','Spin','Bob'
white='#FFFFFF'
from kit import GOLD as gold, WHITE, CYAN as cyan, FRAME as navy
from core import STEEL, SHADOW, HONEY as honey, CREAM as cream
ice='#BEFFF1'

def polar(t,r,z):
    return V((cos(t)*r,sin(t)*r,z))

def average(seq):
    return sum(seq,V())/len(seq)

def shard(m,role,p,q,r,colors,n=5,angle=.3):
    p,q=V(p),V(q)
    rot=(q-p).to_track_quat('Z','Y')
    def section(t,w):
        return [p.lerp(q,t)+rot@polar(a,r*w,r*.19*cos(a)) for a in (tau*i/n+angle for i in range(n))]
    m.loft(role,[section(0,.75),section(.67,1),[q]], [colors,[colors[-1],colors[1],colors[-2],colors[-1],colors[0]]])

def diamond(m,role,p,q,r,colors,n=4):
    p,q=V(p),V(q)
    rot=(q-p).to_track_quat('Z','Y')
    m.loft(role,[[p],[p.lerp(q,.44)+rot@polar(i*tau/n+.27,r,0) for i in range(n)],[q]],[colors,colors[::-1]])

def meteor(index):
    falling=index==3
    width=[3,5,8,5][index]
    m=Model('meteor_'+('s','m','l','falling')[index],400,white,footprint_studs=[width,width])
    rng=Random(45)
    center=V((0,0,1.02 if falling else .48))
    # Cut the main fault through the crown. A short fork runs off across one shoulder.
    # Each coloured strip is part of the rock surface and follows the plane of its facet.
    shell={}
    for j,(z,r,bend) in enumerate([(-.83,.51,.05),(-.28,1.01,-.29),(.18,1.09,.07),
                                    (.63,.94,-.27),(.96,.55,.16)]):
        for i in range(9):
            t=-pi/2-.10+tau*i/9+bend+rng.uniform(-.14,.14)
            shell[j,i]=center+polar(t,r*rng.uniform(.87,1.12),z+rng.uniform(-.10,.10))
    crown=(5,0)
    foot=(-1,0)
    shell[crown]=center+V((-.18,.06,1.14))
    shell[foot]=center+V((.02,.04,-1.05))
    width_at={}
    def seam(path):
        for (a,w),(b,v) in zip(path,path[1:]):
            width_at[a,b]=(w,v)
            width_at[b,a]=(v,w)
    seam([((0,0),.04),((1,0),.10),((2,0),.145),((3,0),.068),((4,0),.13),
          (crown,.085),((4,4),.10),((3,4),.05),((2,4),.13),((1,4),.08),((0,4),.02)])
    seam([((3,0),.062),((3,1),.09),((2,1),.043),((2,2),.006)])
    seam([((2,0),.093),((2,8),.061),((3,8),.012)])
    seam([((4,6),.012),((3,6),.074),((2,6),.031),((1,6),.005)])
    rock=['#513448','#65253B','#86324B','#632D47','#763048','#684259']
    def facet(a,b,c):
        ids=[a,b,c]
        cuts=[k for k in range(3) if (ids[k],ids[(k+1)%3]) in width_at]
        paint=rng.choice(rock)
        if not cuts:
            m.face(B,[shell[v] for v in ids],paint)
            return
        for k in (range(3) if len(cuts)>1 else cuts):
            u,v,w=ids[k:]+ids[:k]
            p,q=shell[u],shell[v]
            tip=average([shell[i] for i in ids]) if len(cuts)>1 else shell[w]
            if k not in cuts:
                m.face(B,[p,q,tip],paint)
                continue
            a1,a2=width_at[u,v]
            def row(f):
                return [x.lerp(tip,min(.85,f*d/(tip-x).length)) for x,d in ((p,a1),(q,a2))]
            inner,outer=row(.37),row(1)
            m.face(G,[p,q,*inner[::-1]],'#FFDE58')
            m.face(G,[*inner,*outer[::-1]],rng.choice(['#FF5229','#FF851E','#FF6821']))
            m.face(B,[*outer,tip],paint)
    for i in range(9):
        k=(i+1)%9
        facet(foot,(0,k),(0,i))
        for j in range(4):
            a,b,c,d=(j,i),(j,k),(j+1,k),(j+1,i)
            if (i+j)%2:
                facet(a,b,d)
                facet(b,c,d)
            else:
                facet(a,b,c)
                facet(a,c,d)
        facet((4,i),(4,k),crown)
    # The ore sticks out of one side of the incandescent seam, away from the trail.
    for p,q,r in [((.31,-.44,.48),(.66,-.97,1.10),.25),((.29,-.53,.44),(.35,-1.19,.86),.18),((.51,-.40,.34),(.99,-.86,.69),.17)]:
        shard(m,T,center+V(p),center+V(q),r,[grey(i) for i in (172,255,212,240)],4)
    if falling:
        # Up is the tail. The offset tips leave dark gaps between flame tongues.
        for j,(x,y,z,w,dx) in enumerate([(0,.04,3.32,.83,.20),(-.52,.01,2.71,.49,-.17),(.55,.04,2.34,.46,.30)]):
            rings=[ring(4,w*f,h+center.z,x+off,y,angle=.31*j) for f,h,off in [(1,.35,0),(.54,.55*z,dx*.23)]]
            m.loft(G,rings+[[center+V((x+dx,y,z))]],[['#FFDE30','#FFF389','#FFCF21'],['#FF3120','#FF5B17','#FF8212']],bottom=False)
        for x,y,z in [(.73,-.31,3.35),(-.27,-.43,3.67)]:
            diamond(m,G,(x,y,z),(x+.06,y,z+.53),.105,['#FF6312','#FFDD56'],3)
    else:
        rng=Random(37+index)
        # A ragged raised lip and a pool close the underside of the embedded rock.
        angles=[tau*i/12 for i in range(12)]
        rim=[[polar(t,r*rng.uniform(.86,1.02),rng.uniform(*heights)) for t in angles] for r,heights in
             [(1.58,(0,0)),(1.30,(.17,.34)),(1.15,(.055,.12))]]
        m.loft(B,rim[:2],[['#633149','#4B2C42','#843742','#3A2947']],bottom=False,top=False)
        m.loft(B,rim[1:],[['#B84443','#86324B','#763048']],bottom=False,top=False)
        m.loft(G,[rim[2],ring(12,.76,.09)], [['#FF5229','#FFAA28','#FF6821']],bottom=False,cap='#FF851E')
        for i in range(5):
            t=tau*i/5+rng.uniform(-.25,.25)
            pos=polar(t,rng.uniform(1.40,1.60),0)
            r=rng.uniform(.12,.24)
            m.loft(B,[[pos+polar(t+j*tau/3,r,0) for j in range(3)],[pos+polar(t,.062,r*1.68)]],
                   [['#3D2337','#753040','#592D3A','#A54435']])
    points=[v for polys in m.faces.values() for face,col in polys for v in face]
    radius=max(abs(v[i]) for v in points for i in (0,1))
    low=min(v[2] for v in points)
    def fit(v):
        return V((v[0],v[1],v[2]-low if falling else max(0,v[2])))*(.5*width/radius)
    for role,polys in m.faces.items():
        m.faces[role]=[([fit(v) for v in f],c) for f,c in polys]
    return m


def stage():
    m=Model('event_stage',1500,white,footprint_studs=[30,30])
    n=32
    # Each inlay meets its neighbour edge to edge at the walking height.
    levels=[(14.73,0),(15,.19),(15,.46),(14.78,.60),(14.53,.72),
            (14.05,.72),(13.45,.72),(13.14,.72),(12.30,.72),(9.71,.72),
            (9.48,.72),(9.04,.72),(8.72,.72),(4.84,.72)]
    bands=[(B,SHADOW),(B,gold),(B,gold),(B,WHITE),(B,WHITE),(B,gold),
           (B,SHADOW),(T,[grey(235),grey(255),grey(255),grey(235)]),(B,STEEL),
           (B,navy),(G,cyan),(B,SHADOW),(B,STEEL)]
    rings=[ring(n,r,z) for r,z in levels]
    m.face(B,rings[0][::-1],navy)
    for j,(role,col) in enumerate(bands):
        if j==8:continue
        m.loft(role,rings[j:j+2],[col],bottom=False,top=False)
    # Recess the outer wall of each insert below the walking plane.
    for role,j,col in [(T,7,grey(186)),(G,10,cyan)]:
        m.loft(role,[ring(n,levels[j][0],.56),rings[j]],[col],bottom=False,top=False)
    # Alternate the belt chevron with pairs of flush steel inserts.
    for i in range(n):
        def between(t,u):
            outer=V(rings[8][i]).lerp(V(rings[8][(i+1)%n]),t)
            inner=V(rings[9][i]).lerp(V(rings[9][(i+1)%n]),t)
            return outer.lerp(inner,u)
        if i%4 in (0,3):
            rev=i%4==3
            def line(u,v):
                return [between(0,v if rev else u),between(1,u if rev else v)]
            marks=[line(0,0),line(.42,.07),line(.80,.45),line(1,1)]
            for k,col in enumerate([SHADOW,gold,SHADOW]):
                m.face(B,marks[k]+marks[k+1][::-1],col)
        else:
            def panel(u,v):return [between(u,u),between(v,u),between(v,v),between(u,v)]
            m.loft(B,[panel(0,1),panel(.06,.94)], [navy],bottom=False,cap=STEEL)
    star=[polar(tau*i/n,4.38 if i%4==0 else (2.2 if i%2 else 2.43),.72) for i in range(n)]
    core=[polar(tau*i/n,1.60,.72) for i in range(n)]
    m.loft(B,[rings[-1],star,core], [navy,[gold,cream,honey,gold]],bottom=False,cap=SHADOW)
    return m

def marker():
    m=Model('hyper_vein_fx',300,white,footprint_studs=[10,10])
    m.pivots[S]=(0,0,.30)
    m.pivots[D]=(0,0,4.73)
    # Three swept segments turn around the foot of the node.
    for k in range(3):
        arcs=[]
        for i in range(5):
            t=tau*k/3+i*.425
            w=.06+i*.042
            arcs.append([polar(t,4.16+w,.20),polar(t,4.16-w,.20),polar(t,4.16,.20+w*1.5)])
        arcs.append([polar(t+.26,4.16,.34)])
        m.loft(S,arcs,[[honey,cream,gold]]*5)
    # Alternating heights keep the negative spaces between the crystal points.
    for i in range(7):
        t=i*tau/7+pi/2
        h=[2.16,1.36,1.92,1.13,1.13,1.92,1.36][i]
        p=polar(t,1.38,4.64)
        tip=polar(t,1.38+h*.47,4.64+h)
        shard(m,G,p,tip,.42,[cyan,ice,'#4DE8FF','#5AF9CF',WHITE],4,t)
        diamond(m,T,polar(t,1.67,4.18),polar(t,1.85,4.98),.25,[grey(j) for j in (180,255,234,207)])
    m.loft(D,[ring(7,r,z,angle=pi/2) for z,r in [(4.2,1.34),(4.31,1.55),(4.78,1.66),(4.88,1.51),(4.2,1.34)]],
           [honey,gold,cream,SHADOW],bottom=False,top=False)
    return m

