from minerals import *


def build():
    a=Kit('node_geode',[8,8],MINT)
    mound(a,HOLLOW)
    for x,y,s,ang in ((2.16,1.20,1.18,-.61),
                      (-1.43,-2.00,.85,-.23)):
        shale(a,transform(x,y,.71,rz=ang,ry=.14*ang),s,6)
    # One split stone exposes a polygonal pocket of mint crystal.
    m=transform(-1.78,1.64,1.94,rz=-.20,rx=1.08)
    ring(a,[(-.86,.53),(-.45,.98),(.08,1.10),(.40,.89),(.40,.66),(.08,.58),(-.86,.42)],
         [HOLLOW,HOLLOW,HOLLOW,HOLLOW,SPORE,HOLLOW,HOLLOW],8,mat=m)
    a.drum([(-.35,.61),(.12,.61),(-.06,.32)],[MINT,MINT],'Glow',m,8)
    return flat(a.finish())
