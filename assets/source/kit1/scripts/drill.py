import math
from trays import *


def parts():
    a = Kit('drill',[8,8],TEAL,{'Spin':(0,0,4.5)})
    # Three splayed runners leave the stone and the auger visible between them.
    for angle in (-math.pi/6,7*math.pi/6,math.pi/2):
        m = transform(rz=angle)
        levels = [(0,3.05,1.8,1.78),(.58,3.03,1.9,1.9),
                  (.78,3.00,1.62,1.64),(1.06,2.98,1.62,1.64),
                  (5.20,1.99,1.35,1.35),
                  (6.72,1.60,1.46,1.5),(6.91,1.55,1.15,1.2)]
        loops=[[(x+r,y,z) for x,y in rounded(w,d,.30,1)] for z,r,w,d in levels]
        # Tuck the boots away from the side sockets and the two output lanes.
        # Leave the head-end attachment of each runner at its original coordinates.
        for layer, (z, *_rest) in zip(loops, levels):
            amount=max(0, 1-z/5.2)
            for i, point in enumerate(layer):
                world=m @ Vector(point)
                world.x -= .22*math.cos(angle)*amount
                world.y += (.55 if angle!=math.pi/2 else -.48)*amount
                layer[i]=tuple(m.inverted() @ world)
        a.solid(loops,[FRAME,FRAME,YELLOW,ORANGE,YELLOW,ORANGE],mat=m)
    # Head casting and the contrasting compression band share one surface.
    a.case([(5.72,3.82,3.58,.84),(5.95,4.38,4.08,1.02),(6.22,4.68,4.35,1.08),
            (6.55,4.68,4.35,1.08),(6.67,4.54,4.21,1.02),(7.80,4.54,4.21,1.02),
            (8.19,4.16,3.85,1.0),(8.35,3.72,3.42,.92)],
           [FRAME,FRAME,YELLOW,ORANGE,ORANGE,ORANGE,ORANGE],steps=2)
    a.drum([(8.35,1.52),(8.46,1.55),(8.72,1.44),(8.92,1.19)],
           [FRAME,YELLOW,ORANGE],n=12)
    # A circular glass lens sits in a projecting black socket.
    m = transform(0,-2.06,7.20,rx=math.pi/2)
    a.drum([(0,.91),(.18,1.00),(.38,.90),(.43,.73)],[ORANGE,FRAME,FRAME],mat=m,n=12)
    a.drum([(.43,.7),(.51,.66),(.56,.52)],[TEAL,TEAL],'Glow',m,n=12)
    a.drum([(5.08,.82),(5.22,1.15),(5.62,1.15),(5.75,1.02)],
           [FRAME,YELLOW,FRAME],'Spin',n=12)
    # Two helical cutting edges wind into a downward-facing central point.
    rings=[]
    for j in range(13):
        t=j/12
        radius=.08+1.25*min(t*1.7,1)
        loop=[]
        for i in range(10):
            ang=TAU*i/10+t*TAU*1.10
            r=radius*(1,.76,.47,.51,.64)[i%5]
            loop.append((r*math.cos(ang),r*math.sin(ang),1.06+t*4.04))
        rings.append(loop)
    a.solid(rings,[([SILVER,SILVER,FRAME,SILVER,SILVER]*2)]*12,'Spin')
    return a


def build():
    a=parts()
    output_apron(a, open_centre=True)
    return a.finish()
