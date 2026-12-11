from trinkets import *


def build():
    a=Kit('item_solar_crown',[1.8,1.8],'#FF6594')
    loops=[]
    for j,(r,z) in enumerate(((.69,0),(.77,.28),(.90,.68),(.76,.68),(.57,0))):
        loop=[]
        for i,(x,y) in enumerate(circle(10,r,phase=-FRONT)):
            dz=(.40 if i%2==0 else -.23) if j in (2,3) else 0
            loop.append((x,y,z+dz))
        loops.append(loop)
    loop_band(a,loops,[GOLD,GOLD,PALE,GOLD,GOLD])
    jewel=[(0,-.24),(.20,0),(0,.27),(-.20,0)]
    enamel(a,jewel,[(-.02,1),(.12,.76)],[RUBY],transform(0,-.77,.48,rx=FRONT),'Glow')
    return ready(a)
