from tracks import *


def build():
    a=Kit('bridge',[4,4],None)
    lane(a,[(2,0),(-2,0)])
    belt_arrow(a,transform(0,-.80),.48)
    # The transverse line is elevated at both ends. Flatten its underside over
    # the lower lane while its deck gently crests. Piers sit on the rail edges.
    lane(a,[(2,3.21),(0,3.39),(-2,3.21)],transform(rz=FRONT))
    arrow=[(.22-.67*y,.67*x) for x,y in ARROW]
    a.solid([[(x,y,3.39-.09*x+z) for x,y in arrow] for z in (.738,.767)],[YELLOW])
    for x in (-1.74,1.74):
        for y in (-1.56,1.56):
            post(a,x,y,1.0,3.32,.32,.41,TEAL)
    return a.finish()
