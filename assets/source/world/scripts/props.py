"""World props, in studs. Uses the same exporter and round-trip checks as the cave landmarks."""
import sys
from pathlib import Path
sys.dont_write_bytecode = True
WORLD = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(WORLD.parent/'kit6/scripts'))
import build as exporter
from forms6 import *
exporter.ROOT = WORLD

def geode():
    a = Model('node_crystal_hollow', 660, WHITE)
    # One continuous broken shell. Match the lip and basin to CrackPaths.geodeTop.
    shell = ['#205677','#296689','#1F5F73','#234769']
    loops = []
    for z,r in [(0,2.96),(.48,3.6),(1.32,3.8),(1.5,3.8),(2,3.56),
                (2.55,3.05),(2.8,2.45),(2.72,2.14),(1.36,1.62),(1.04,1.08)]:
        pts = ring(16,r,z)
        if z in (1.32,1.5):
            pts = [(x,y,h+(.32 if i%2 else -.28)+.13*sin(i*2)) for i,(x,y,h) in enumerate(pts)]
        loops.append(pts)
    for i,paint in enumerate([F,shell,'#5BFFB0',shell,shell,['#38849B','#3E7495'],
                              '#FF83DC',['#662F98','#543488','#3F247F'],'#361D65']):
        a.loft(G if i==2 else B, loops[i:i+2], [paint], bottom=i==0, top=i==8)
    for i in range(9):
        t = tau*i/9
        h = [1.9,1.35,1.65,2.04,1.48,1.8,1.31,1.42,1.6][i]
        m = transform(1.52*cos(t),1.52*sin(t),1.04,rz=t,ry=-.23)
        lathe(a,[(0,.36),(.52,.52),(h-.42,.45),(h,0)],
              ['#8736D0',['#CC48FF','#FD56D7','#8D4DF5'],['#FFABF5','#FA74ED','#C574FF']],m,G,5)
    lathe(a,[(1,.35),(1.65,.62),(2.12,.54),(2.75,0)],
          ['#7434CB','#B339FF',['#EA9EFF','#FFEDFF','#D965FF']],role=G,n=5)
    return a

def cap(a,x,y,z,s,turn,small=False):
    m = transform(x,y,z,rz=turn) @ Matrix.Diagonal((s,s,s if small else s*.84,1))
    # Flared stem, gills, luminous edge, round spotted crown.
    lathe(a,[(0,.38),(.2,.44),(1,.26),(1.19,.49)],['#157C7D','#84DEB8','#E2FFBC'],m,B,6)
    lathe(a,[(1.02,.36),(1.19,1.14),(1.31,1.18)],
          [['#FFD391','#FFA58E'],'#FFF1CA'],m,B,8)
    lathe(a,[(1.305,1.18),(1.46,1.21)],['#7DFFD1' if not small else '#FF85BF'],m,G,8)
    lathe(a,[(1.455,1.21),(1.82,.99),(2.06,.58),(2.12,.29)],
          ['#079B87','#16D78F','#5BFFB0'] if not small else ['#BF2D76','#EB448D','#FF72A3'],m,B,8)
    for t in (0,2.1,4.2):
        spot = m @ transform(.79*cos(t),.79*sin(t),1.925,rz=t,ry=.53)
        lathe(a,[(-.115,.21),(.045,.185)],['#FFF298'],spot,G if not small else B,5)
    lathe(a,[(2.09,.23),(2.15,.19)],['#F8FFD6'],m,G,5)

def grove():
    a = Model('node_mint_caps', 840, WHITE)
    for x,y,s,t in [(-1.5,.87,1.61,.2),(1.64,.44,1.32,-.3),(-.16,-1.94,1.02,.8)]:
        lathe(a,[(0,1.44),(.27,1.6),(.62,.98)],['#14585B','#228866'],transform(x,y),B,6)
        cap(a,x,y,.4,s,t)
    return a

def moss():
    a = Model('moss_bank', 200)
    for x,y,r,h,t in [(-1,.55,2.98,.4,.29),(2.1,-1.31,1.84,.34,-.2),(-1.66,-2.46,1.45,.31,.56),
                       (2.52,2.11,1.37,.33,-.32)]:
        loops = [ring(6,r*k,z,x,y,angle=t) for k,z in [(1,0),(.93,h-.145),(.67,h-.035),(.36,h)]]
        a.loft(T,loops,[grey(134),[grey(199),grey(183),grey(219)],grey(239)],cap=grey(253))
    return a

def buttons():
    a = Model('moss_glowcaps', 540, WHITE)
    for x,y,z,s,t in [(-.35,.18,0,.78,.1),(.68,-.55,0,.43,.7)]:
        cap(a,x,y,z,s,t,True)
    return a

def crust():
    a = Model('basalt_crust', 210, WHITE)
    # Three torn plates fit together around a fork, with a tapered hot vein in the gap.
    chunks = [
        [(-3.9,-1.4),(-2.5,-3.65),(-.34,-3.85),(.24,-1.86),(-.8,-1.2),(-.18,.33),(-3.67,1.57)],
        [(-3.6,1.82),(-.11,.59),(1.01,1.52),(2.74,3.04),(.04,3.9),(-2.26,3.34)],
        [(-.11,-3.86),(2.1,-3.43),(3.88,-1.02),(3.36,2.73),(1.2,1.36),(.12,.36),(-.49,-1.13),(.54,-1.71)]
    ]
    for i,points in enumerate(chunks):
        x,y = (sum(p[j] for p in points)/len(points) for j in [0,1])
        h = [.39,.32,.4][i]
        prism(a,[(px-x,py-y) for px,py in points],[(0,1),(.19,.98),(h,.84)],
              [grey(100),[grey(225),grey(172),grey(198)]],transform(x,y),T,grey([182,167,195][i]))
    for line in [[(-.22,-3.63),(.4,-1.8),(-.65,-1.16),(-.03,.45),(2.94,2.93)],
                 [(-.1,.46),(-3.5,1.63)]]:
        for p,q in zip(line,line[1:]):
            beam(a,(*p,.16),(*q,.16),.102,'#FF7022',G,5)
    return a

def pointer():
    a = Model('guide_pointer', 360, WHITE)
    # Continuous profile, from the centre of the tip to the centre of the crown.
    half = [(0,0),(.18,.055),(.32,.16),(2.27,2.11),(2.4,2.38),(2.35,2.68),
            (2.17,2.86),(1.93,2.92),(1.69,2.85),(1.04,2.22),(1.04,4.34),
            (.94,4.57),(.72,4.7)]
    outline = half + [(-x,z) for x,z in reversed(half[1:])]
    def profile(d,b):
        # Slide each edge in along its normal, intersecting the neighbours at each corner.
        points = []
        for i,p in enumerate(outline):
            v = Vector(p)
            u = (v-Vector(outline[i-1])).normalized()
            w = (Vector(outline[(i+1)%len(outline)])-v).normalized()
            x,z = v + Vector((-u.y-w.y,u.x+w.x))*b/(1+u.dot(w))
            points.append((x,-d,z))
        return points
    rim = [profile(d,b) for d,b in [(-.66,.17),(-.49,0),(.33,0),(.42,.14),(.56,.18),(.78,.37)]]
    bevel = []
    for p,q in zip(outline,outline[1:]+outline[:1]):
        bevel.append('#FFE999' if q[0]<p[0] else '#FF9C18' if q[1]>p[1] else '#E66E12')
    a.loft(B,rim,['#301542','#461D50','#150A2B','#FF8D17',bevel],cap='#FFC931')
    # Inlaid highlight on the left of the shaft.
    prism(a,rounded(.3,1.27,.14,2),[(0,1),(.07,.94)],['#FFF7AD'],transform(-.36,-.76,3.41,rx=pi/2),G)
    return a

def conveyor():
    a = Model('title_conveyor', 1600)
    # Front bearings sit proud of the rail, with a recessed tyre and a bright hub.
    box(a,31.6,2.64,.68,.1,F,transform(0,0,.11))
    box(a,31.3,2.24,.39,.06,EDGE,transform(0,0,.63),cap=DECK)
    for side in (-1,1):
        box(a,31.75,.29,.48,.06,BLUE,transform(0,side*1.26,.55),cap=TEAL)
        box(a,31.7,.3,.115,.03,TEAL,transform(0,side*1.26,.97),cap='#69FFEC')
    for i in range(13):
        end = i in (0,12)
        r = .54 if end else .405
        m = transform((i-6)*2.56,0,.54,rx=pi/2)
        lathe(a,[(-1.43,r),(1.43,r),(1.5,r*.83),(1.53,r*.52),(1.58,r*.42)],
              [F,'#87A0C9','#342549',GOLD],m,B,10 if end else 8,PALE)
    return a

def cleat():
    a = Model('title_cleat', 96)
    prism(a,[(-.5,-.94),(-.02,-.94),(.54,0),(-.02,.94),(-.5,.94),(.06,0)],
          [(0,1),(.19,1),(.26,.91)],['#B85C17',PALE],cap='#FFD23D')
    return a

if __name__=='__main__':
    path = WORLD/'manifest.json'
    if 'verify' not in sys.argv:
        records = [exporter.export(make()) for make in (geode,grove,moss,buttons,crust,pointer,conveyor,cleat)]
        for record in records:
            if record['id'].startswith('node_'):
                record['footprint_studs'] = [8,8]
        path.write_text(json.dumps(dict(units='studs',front='-Y',up='+Z',assets=records),indent=2)+'\n')
    exporter.verify(json.loads(path.read_text())['assets'])
