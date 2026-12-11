from trinkets import *


def build():
    a=Kit('item_gem_round',[1.8,1.8],'#FF6E91')
    rings=[]
    for z,r,phase in ((0,.055,.20),(.68,.89,0),(.78,.89,0),(1.05,.56,math.pi/8)):
        rings.append([(x,y,z) for x,y in circle(8,r,phase=phase)])
    a.solid(rings,[a.tint]*3,'Glow')
    return ready(a)
