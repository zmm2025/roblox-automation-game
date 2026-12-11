from trinkets import *


def build():
    a=Kit('item_prism_lens',[1.8,1.8],ICE)
    m=transform(rx=1.03)
    ring(a,[(-.15,.88),(.19,.80),(.19,.65),(-.15,.65)],
         [WHITE,GOLD,GOLD,WHITE],8,mat=m)
    a.drum([(-.15,.65),(.16,.65),(.34,.37)],[ICE,ICE],'Glow',m,8)
    return ready(a)
