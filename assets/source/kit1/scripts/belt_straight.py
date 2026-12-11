import math
from kit import *


def conveyor(name, corner):
    a=Kit(name,[4,4],None)
    # Both pieces share this end profile, including the tops of the guard rails.
    section=[(-1.82,0),(1.82,0),(1.98,.15),(1.98,.75),(1.94,.93),
             (1.82,1.01),(1.61,1.01),(1.51,.93),(1.51,.74),
             (-1.51,.74),(-1.51,.93),(-1.61,1.01),(-1.82,1.01),
             (-1.94,.93),(-1.98,.75),(-1.98,.15)]
    colors=[FRAME,FRAME,FRAME,TEAL,TEAL,TEAL,TEAL,FRAME,BELT,FRAME,TEAL,TEAL,TEAL,TEAL,FRAME,FRAME]
    def track(t,x,z):
        if corner:
            angle=t*math.pi/2
            return (2-(2-x)*math.cos(angle),2-(2-x)*math.sin(angle),z)
        return (x,2-4*t,z)
    count=7 if corner else 1
    a.solid([[track(i/count,x,z) for x,z in section] for i in range(count+1)],
            [colors]*count,cap=FRAME)
    # One broad enamel arrow, curved with the deck on the elbow.
    arrow=[(-.92,-.42),(0,-.99),(.92,-.42),(.92,.17),(0,-.39),(-.92,.17)]
    fraction=math.pi if corner else 4
    coords=[track(.46-y/fraction,x,0)[:2] for x,y in arrow]
    a.profile([(.736,coords),(.766,coords)],[YELLOW])
    return a.finish()


def build():
    return conveyor('belt_straight',False)

