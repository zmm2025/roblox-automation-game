from forms import *


def build():
    a=Kit('pickaxe',[3.6,1.2],ICE)
    a.drum([(-.33,.19),(-.24,.255),(-.10,.25),(.06,.21),(2.68,.17),
            (2.86,.24),(3.02,.23)],[WOOD,FRAME,WOOD,WOOD,WOOD,FRAME],n=8)
    # Cross sections follow the forged head. The stripe replaces the surface
    # around the narrow end so the tint remains visible from either side.
    rings=[]
    for x,z,h,d in ((-1.72,2.21,.025,.025),(-1.58,2.43,.12,.105),
                    (-1.28,2.76,.18,.17),(-.87,2.97,.23,.21),
                    (-.28,3.12,.25,.26),(.38,3.08,.26,.25),
                    (1.04,2.82,.21,.20),(1.52,2.48,.14,.12),(1.74,2.22,.028,.025)):
        rings.append([(x,y,z+zz) for y,zz in rounded(2*d,2*h,min(d,h)*.45,1)])
    a.solid(rings[:2],[SILVER])
    a.solid(rings[1:3],[ICE],'Glow')
    a.solid(rings[2:],[SILVER]*(len(rings)-3))
    m=transform(0,0,3.02,rx=FRONT)
    a.case([(-.27,.65,.61,.13),(-.18,.77,.71,.17),(.20,.77,.71,.17),
            (.31,.60,.57,.13)],[FRAME,WOOD,FRAME],mat=m,steps=1)
    a.drum([(.31,.15),(.36,.12)],[SILVER],mat=m,n=6)
    return a.finish()
