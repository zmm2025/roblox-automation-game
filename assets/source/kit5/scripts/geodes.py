"""Three cuts of the same geode. Local axes follow the tilted crystal pocket."""
from props import *
from collections import defaultdict
X=V((1,0,0))
UP=V((0,.55,.83516465))
OUT=X.cross(UP)
O=V((0,0,6.28))
def station(x,y,z):
    return O+X*x+UP*y+OUT*z

def spoke(t,r,z):
    return station(r*cos(t),r*sin(t),z)
def seat(p):
    # Slightly squat, with a flat resting face at the floor.
    return V((p.x,p.y,max(0,p.z*.95)))

HOLLOW, MINT, SPORE = '#1F5F73', '#5BFFB0', '#FF6BD6'
BASALT=['#154459','#1A5268',HOLLOW,'#21657B','#296D80','#23768A']
QUARTZ=[
    ['#167EA6','#4DE8FF',cyan,'#69F6FA',ice],
    ['#BF1960','#FF3686','#FF6E91','#FF6BD6','#FFDAF7'],
    ['#0B956C','#24DC8D',MINT,'#51FFD7',ice],
    ['#E78A19',gold,'#FF9B2E','#FFD23D',cream],
    ['#6549BD','#A259FF','#8151DC','#E694FF','#FFDDFF']]
def sparkle(m,p,r):
    edge=[p+X*cos(i*pi/4)*(r if i%2==0 else r*.25)+UP*sin(i*pi/4)*(1.35*r if i%2==0 else r*.25) for i in range(8)]
    m.loft(G,[[p-OUT*.16],edge,[p+OUT*.16]],['#FFBA45',['#FFFFDB','#FFF477']])

def pocket(m,rim,seed):
    rng=Random(seed)
    def band(s,h):
        return [O+(p-O)*s+OUT*h for p in rim]
    # Match the pink lip and mint vein of the split stone on the geode node.
    rings=[rim,band(.93,.06),band(.86,.12),band(.76,-.45),
           band(.60,-1.93),band(.34,-3.1),[O-OUT*3.4]]
    for j,col in enumerate([[HOLLOW,'#26758C'],[SPORE,'#FF4FA3'],[MINT,'#24DC8D'],
                            ['#115366','#123E58'],['#19304A','#12384C'],navy]):
        m.loft(G if j==2 else B,rings[j:j+2],[col],bottom=False,top=False)
    # A few broad crystal faces stay distinct when the event is seen across the shaft.
    for i,tint in enumerate([1,1,4,0,2,2,4,1,3,3,1,4]):
        t=i*tau/12
        base=spoke(t,5.48,1.9)
        tip=spoke(t+rng.uniform(-.14,.14),rng.uniform(3.58,4.41),rng.uniform(4.85,6.26))
        shard(m,G,base,tip,rng.uniform(.89,1.26),QUARTZ[tint],5,t)
        if i%2==0:
            a=t+.25
            shard(m,G,spoke(a,5.66,2.55),spoke(a+.07,4.81,5.56),.73,QUARTZ[tint],4,i)
    for x,y,z,tx,ty,tz,r,c in [
        (-2,-2,-.1,-3.3,1.55,5.5,1.12,1),(1.9,-2,.4,3.66,1.26,5.38,1.15,3),
        (-.85,-3.8,.3,-2.33,-1.41,5.68,1.16,4),(1.3,-3,.35,2.24,-.94,6.38,1.1,0)]:
        shard(m,G,station(x,y,z),station(tx,ty,tz),r,QUARTZ[c],6)
    center=station(0,.26,5.28)
    def cut(y,w,turn=0):
        return [center+X*(w*cos(t)+.09*y)-OUT*(w*.81*sin(t))+UP*y for t in (tau*i/6+turn+.28 for i in range(6))]
    m.loft(G,[cut(-3.51,0)[:1],cut(-.94,1.87),cut(.96,1.97),cut(2.27,1.39),cut(3.97,0)[:1]],
           [['#0B956C','#24DC8D','#0FA788'],
            [MINT,'#24DC8D','#51FFD7','#00CD96'],
            ['#51FFD7',MINT,'#24DC8D'],
            [ice,'#DCFFFF',MINT,'#9AF9CE']])
    for x,y,z,r in [(-3.8,2.41,6.43,.49),(2.12,2.06,7,.39),(.86,-1.8,7.3,.34),(-4.5,-.8,6.3,.26)]:
        sparkle(m,station(x,y,z),r)

def geode(stage):
    m=Model('giant_geode_'+str(stage),2500,white,footprint_studs=[18,18])
    rng=Random(157)
    n=16
    shell={}
    for j,theta in enumerate([0,.31,.636,.982,1.34,1.686,2.07,2.46,2.83,pi]):
        for i in range(n if j not in (0,9) else 1):
            a=i*tau/n+rng.uniform(-.071,.071)+(.115 if j%2==0 else -.015)
            p=theta+(rng.uniform(-.10,.10) if j not in (0,9) else 0)
            r=rng.uniform(8.36,9.45)
            shell[j,i]=spoke(a,r*sin(p),r*cos(p))
    def vi(j,i):
        return (j,i%n if j not in (0,9) else 0)
    tris=[]
    # These stepped boundaries turn every few facets, then fork around an intact plate.
    if stage<3:
        shell[0,0]=station(-.41,.27,9.63)
        for i in range(0,16,4):
            a,b,c,d,e=[vi(1,i+j) for j in range(5)]
            for k,tri in enumerate([((0,0),a,e),(a,b,c),(a,c,e),(c,d,e)]):
                tris.append((tri,i//4 if stage==2 else 0))
    for j in range(3 if stage==3 else 1,9):
        for i in range(n):
            a,b,c,d=vi(j,i),vi(j+1,i),vi(j+1,i+1),vi(j,i+1)
            sections=[(a,b,c),(a,c,d)] if (i*7+j*3)%5<3 else [(a,b,d),(b,c,d)]
            for k,f in enumerate(sections):
                if len(set(f))<3: continue
                slot=(i+[1,0,1,-1,0,-1,1,0,1][j]+(k if (i+j)%3==0 else 0))%n
                patch=slot//4
                if j>=5: patch=7+(slot//6) if stage>1 else 7
                if j>=7: patch=10
                if j in (2,3,4) and stage==2 and slot%4<2 and slot//4 in (0,2):patch+=11
                if stage==3 and j==3:patch=15
                tris.append((f,patch))
    around=defaultdict(list)
    edges={}
    for face,k in tris:
        mid=average([shell[v] for v in face])
        for i,v in enumerate(face):
            around[v,k].append(mid)
            edges[v,face[(i+1)%3]]=k
    displacement={}
    closed=set()
    for (u,v),k in edges.items():
        if edges.get((v,u),k)!=k:
            closed.update([u,v])
    def move(v,k):
        return displacement[v,k]
    def bottom(v):
        p=shell[v]
        return p.lerp(O,[0,.014,.049,.055][stage])
    for (v,k),parts in around.items():
        p=shell[v]
        tangent=average(parts)-p
        normal=(p-O).normalized()
        tangent-=normal*tangent.dot(normal)
        if v in closed:
            shift=[0,.175,.715,.24][stage]*(.66+.34*sin(v[1]*1.31+v[0]*5.29)+.21)
            lift=[0,.01,.56,.17][stage]*(.86+.50*cos(k*13.21))
            p=p+tangent.normalized()*min(shift,tangent.length*.79)+normal*lift
        displacement[v,k]=p
    color=Random(42)
    for face,k in tris:
        pts=[move(v,k) for v in face]
        m.face(B,pts,color.choice(BASALT))
        for i,u in enumerate(face):
            v=face[(i+1)%3]
            if edges.get((v,u),k)==k:continue
            a,b=move(u,k),move(v,k)
            c,d=bottom(u),bottom(v)
            t=.16 if stage==2 else .14
            left,right=a.lerp(c,t),b.lerp(d,t)
            m.face(B,[b,a,left,right],color.choice(['#26758C','#288D94',HOLLOW]))
            m.face(G,[right,left,c,d],color.choice([MINT,'#24DC8D',MINT,'#51FFD7'] if stage!=2 else
                                                   [MINT,ice,'#51FFD7','#A7FFCE']))
    if stage==3:
        pocket(m,[shell[3,i] for i in range(n)],46)
    if stage==2:
        for i in (0,3,6,8,10,13,15):
            p=shell[3,i]
            norm=(p-O).normalized()
            diamond(m,B,p+norm*.58,p+norm*2.15,.69,BASALT)
            diamond(m,G,p+norm*2.31,p+norm*3.12,.28,[MINT,ice])
    # Match the outer extents exactly without changing the origin at the centre of the base.
    coords=[seat(v) for v in shell.values()]
    mins=[min(p[i] for p in coords) for i in range(2)]
    maxs=[max(p[i] for p in coords) for i in range(2)]
    def fit(v):
        x,y,z=seat(v)
        def stretch(i,v):
            t=v/(maxs[i] if v>0 else -mins[i])
            return max(-9,min(9,9*t))
        return V((stretch(0,x),stretch(1,y),z))
    for role,polys in m.faces.items():
        m.faces[role]=[([fit(v) for v in f],c) for f,c in polys]
    # Chips at the contact patch remain in place as the lid gives way.
    for i,(x,y,w,h) in enumerate([(-.9,-8.03,.97,1.42),(.84,-7.72,.78,.82),(-5.69,-5.46,1.13,1.48),
                                (-6.98,-4.87,.60,.91),(5.38,-6.17,.89,1.36),(6.44,-5.23,1.16,1.85)]):
        base=ring(5,w,0,x,y,angle=-pi/2)
        shoulder=ring(5,w*.85,h*.48,x,y+.11,angle=-pi/2)
        m.loft(B,[base,shoulder,[(x+.19,y+.22,h)]],
               [BASALT[:3],BASALT[2:]])
    return m

