from tracks import *


def build():
    a=Kit('lift_segment',[4,4],MINT)
    lift_ring(a,0,.40,color=YELLOW)
    for i in range(4):
        m=transform(rz=(i+.5)*FRONT) @ transform(1.38,0,.36)
        enamel(a,[(-.15,-.22),(.15,-.22),(.15,.22),(-.15,.22)],[(0,1),(3.12,1)],[TEAL],m)
    lift_ring(a,3.40,3.62)
    lift_ring(a,3.62,3.78,outer=1.53,role='Glow',color=MINT)
    lift_ring(a,3.78,4,color=YELLOW)
    return a.finish()
