from tracks import *


def build():
    a=Kit('belt_corner_left',[4,4],None)
    def point(t,x,z):
        angle=t*FRONT
        return (-2+(2+x)*math.cos(angle),2-(2+x)*math.sin(angle),z)
    a.solid([[point(i/7,x,z) for x,z in SECTION] for i in range(8)],[PAINT]*7,cap=FRAME)
    loop=[point(.46-y/math.pi,-x,0)[:2] for x,y in ARROW]
    enamel(a,loop,[(.736,1),(.766,1)],[YELLOW])
    return a.finish()
