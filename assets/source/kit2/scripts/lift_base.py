from tracks import *


def build():
    a=Kit('lift_base',[4,4],MINT)
    lane(a,[(2,0),(-.66,0)])
    a.drum([(0,1.44),(.74,1.44)],[FRAME],n=8,cap=BELT)
    # Side jambs leave a full-height loading mouth on the back.
    for angle in (0,math.pi):
        m=transform(rz=angle) @ transform(1.39,0,.71)
        enamel(a,[(-.15,-.23),(.15,-.23),(.15,.23),(-.15,.23)],[(0,1),(2.28,1)],[TEAL],m)
    lift_ring(a,2.84,3.39)
    lift_ring(a,3.39,3.63,outer=1.53,role='Glow',color=MINT)
    lift_ring(a,3.63,4, color=YELLOW)
    return a.finish()
