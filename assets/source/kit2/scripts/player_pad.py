from forms import *


def build():
    a=Kit('player_pad',[8,8],ICE)
    a.drum([(0,3.63),(.12,3.95),(.29,3.95),(.40,3.82),(.48,3.71)],
           [FRAME,FRAME,TEAL,TEAL],n=28)
    for r in (1.28,2.71):
        ring(a,[(.48,r),(.54,r),(.54,r-.14),(.48,r-.14)],[ICE]*4,28,'Glow')
    a.drum([(.48,1.08),(.56,.99)],[TEAL],n=16)
    arrow=[(-.24,-.54),(.24,-.54),(.24,.03),(.51,.03),(0,.56),(-.51,.03),(-.24,.03)]
    for sign in (-1,1):
        enamel(a,arrow,[(.48,1),(.60,.92)],[YELLOW],
               transform(sign*2.26,-sign*2.26,rz=(0 if sign==1 else math.pi)+math.pi/4))
    return a.finish()
