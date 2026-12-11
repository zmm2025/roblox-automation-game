from pathlib import Path
import sys
import json
from math import sin, cos, pi, tau, ceil
from random import Random
sys.dont_write_bytecode=True
ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT.parents[2]/'assets/source'
sys.path.insert(1,str(SOURCE/'kit3/scripts'))
import mesh, kit, stone
from mesh import Model, grey, ring, reset, bpy, Vector
from mathutils import Matrix
from kit import transform, rounded
B='Body'
G='Glow'
S='Spin'
T='Tint'
F='#302642'
EDGE='#514665'
DECK='#3A3358'
TEAL='#19D3C5'
BLUE='#187BA1'
GOLD='#FFBF32'
PALE='#FFF19C'
ICE='#BEFFF1'
WHITE='#F5FBFF'
MAG='#FA4FC7'
RED='#A52746'
FIRE='#FF562B'
VIO='#8151DC'
MINT='#5AF9CF'
Z=Matrix.Identity(4)
def xf(points,m):
    return [tuple(m@Vector(p)) for p in points]
def lathe(a,levels,paints,m=Z,role=B,n=12,cap=None):
    a.loft(role,[xf(ring(n,r,z,angle=pi/n),m) for z,r in levels],paints,cap=cap)
def prism(a,loop,levels,paints,m=Z,role=B,cap=None):
    # Profiles are wound counterclockwise as viewed down the local extrusion axis.
    if sum(x*v-y*u for (x,y),(u,v) in zip(loop,loop[1:]+loop[:1]))<0:
        loop=loop[::-1]
    a.loft(role,[xf([(x*s,y*s,z) for x,y in loop],m) for z,s in levels],paints,cap=cap)
def box(a,w,d,h,bevel,color,m=Z,role=B,cap=None):
    b=min(bevel,h*.30)
    base=rounded(w,d,min(.30*w,.30*d,bevel*1.65),1)
    prism(a,base,[(0,.94),(b,1),(h-b,1),(h,.94)],[color]*3,m,role,cap)
def band(a,profile,paints,m=Z,role=B,n=14):
    loops=[xf(ring(n,r,z,angle=pi/n),m) for z,r in profile]
    a.loft(role,loops+[loops[0]],paints,bottom=False,top=False)
def tube(a,r,inner,z,h,color,m=Z,role=B,n=12):
    band(a,[(z,r),(z+h,r),(z+h,inner),(z,inner)],[color]*4,m,role,n)
def beam(a,p,q,r,color,role=B,n=6):
    v=Vector(q)-Vector(p)
    mat=Matrix.Translation(Vector(p))@v.to_track_quat('Z','Y').to_matrix().to_4x4()
    lathe(a,[(0,r),(v.length,r)],[color],mat,role,n)
def jewel(a,p,r,h,colors,role=G,n=5,lean=0,turn=0):
    m=transform(*p,rz=turn,ry=lean)
    a.loft(role,[xf(ring(n,rr,z,angle=.15),m) for rr,z in ((r*.50,0),(r,h*.28),(r*.76,h*.69),(0,h))],
           [colors,colors,colors])
def starloop(r=1,spikes=5,inner=.43):
    return [(cos(pi/2+i*pi/spikes)*r*(inner if i%2 else 1),sin(pi/2+i*pi/spikes)*r*(inner if i%2 else 1)) for i in range(spikes*2)]
def cutstar(a,r,thick,colors,m=Z,role=B,spikes=5,inner=.44):
    loop=starloop(r,spikes,inner)
    a.loft(role,[xf([(0,0,-thick)],m),xf([(x,y,0) for x,y in loop],m),xf([(0,0,thick)],m)],[colors,colors])
BOLT=[(-.09,.96),(.62,.96),(.19,.25),(.62,.25),(-.53,-.97),(-.22,-.14),(-.61,-.14)]
def badge(a,loop,r,m,color,role=B,depth=.08):
    prism(a,[(x*r,y*r) for x,y in loop],[(0,1),(depth,1)],[color],m,role)
def absorb(a,other,m=Z):
    for role,faces in other.faces.items():
        for pts,col in faces:
            a.face(role,xf(pts,m),col)
def kit_part(a,src):
    for role,(vs,fs,cs) in src.parts.items():
        for f,c in zip(fs,cs):
            a.face(role,[vs[k] for k in f],c)
def rocky(a,x,y,z,w,h,seed,col=None,role=T):
    stone.rock(a,role,x,y,z,w,h,7,seed,col)
PALETTES=[
 dict(rock='#884B76',wall='#613855',floor='#A06379',glow='#FF7328',accent='#FFD452',accent2='#FF5036'),
 dict(rock='#39766C',wall='#294F4D',floor='#56877C',glow='#FFE846',accent='#F2FFF8',accent2='#899AFF'),
 dict(rock='#695DA6',wall='#403C72',floor='#8277AB',glow='#FF5ACB',accent='#B8FFEB',accent2='#AF8CFF')]
def entries(folder):
    return json.loads((folder/'manifest.json').read_text())['assets']

