import math
from kit import *


def build():
    a=Kit('core_intake',[16,8],PINK,{'Spin':(0,0,8.2)})
    a.case([(0,15,7.15,1.36),(.27,15.72,7.76,1.50),(.65,16,8,1.57),
            (.97,16,8,1.57),(1.18,15.65,7.71,1.49),(1.40,14.75,6.87,1.42),
            (1.55,14.30,6.40,1.25)],[FRAME,FRAME,GOLD,GOLD,WHITE,FRAME],steps=3)
    # The illuminated material wraps around the recessed front and both ends.
    a.case([(1.55,14.25,6.35,1.22),(1.76,13.90,6.02,1.18),
            (3.06,13.90,6.02,1.18),(3.32,14.33,6.43,1.27)],
           [PINK,PINK,PINK],'Glow',steps=3)
    a.case([(3.32,14.36,6.47,1.27),(3.48,15.08,7.12,1.42),
            (3.74,15.87,7.78,1.6),(4.02,15.87,7.78,1.6),
            (4.34,15.55,7.53,1.58),(4.77,14.92,7.09,1.50),(5.38,13.54,6.05,1.50),
            (5.58,12.98,5.68,1.38)],[FRAME,FRAME,GOLD,WHITE,WHITE,WHITE,WHITE],steps=3)
    # Four jambs divide the long mouth and hold its upper shell.
    for x in (-5.17,5.17):
        for sign in (-1,1):
            m=transform(x,2.94*sign)
            a.case([(1.21,.94,.65,.14),(1.56,.87,.67,.16),(2.81,.65,.52,.14),
                    (3.48,.91,.74,.14)],[GOLD,FRAME,GOLD],mat=m,steps=1)
    # Broad upswept ends frame the column. Each contains one inset cyan panel.
    for s in (-1,1):
        loop=[(-1.15,0),(1.05,0),(1.02,2.67),(.62,3.26),(.20,3.06),(-1.13,1.30)]
        coords=[(s*x,z) for x,z in loop]
        if s<0:
            coords.reverse()
        m=transform(s*5.88,1.66,4.39,rx=math.pi/2)
        def scaled(scale):
            return [(x*scale,(z-1.35)*scale+1.35) for x,z in coords]
        a.profile([(-.31,scaled(.87)),(-.08,coords),(1.10,coords),(1.34,scaled(.86))],
                  [GOLD,WHITE,GOLD],mat=m)
        a.profile([(1.34,scaled(.66)),(1.41,scaled(.60))],[CYAN],mat=m)
    # Stepped turntable with an inlaid cyan guide ring.
    a.drum([(5.49,3.56),(5.69,3.65),(6.04,3.65),(6.19,3.51),
            (6.50,3.35),(6.73,3.35),(6.91,3.45),(7.29,3.45),
            (7.58,3.20),(7.86,3.20),(8.20,3.06)],
           [FRAME,GOLD,GOLD,FRAME,CYAN,FRAME,WHITE,WHITE,GOLD,FRAME],n=24)
    # A broad spiral thread carries through to the matching ring at the next segment.
    rings=[]
    for j in range(21):
        t=j/20
        loop=[]
        for i in range(24):
            phase=TAU*(i/24+t/3)
            r=(3,3,2.91,2.66,2.66,2.66,2.78,2.99)[i%8]
            loop.append((r*math.cos(phase),r*math.sin(phase),8.2+5.8*t))
        rings.append(loop)
    # Recess the drive socket into the top so a freestanding segment has a crown.
    for r,z in ((2.22,14),(1.94,13.76),(1.94,13.28)):
        rings.append([(x,y,z) for x,y in circle(24,r,phase=TAU/3)])
    a.solid(rings,[[GOLD,WHITE,WHITE,FRAME,CYAN,FRAME,GOLD,GOLD]*3]*20+
            [GOLD,WHITE,FRAME],'Spin',cap=FRAME)
    # A faceted rose cut set into the front of the hood, above the main intake.
    gem=[(0,-.73),(.98,0),(0,.84),(-.98,0)]
    m=transform(0,-3.16,4.51,rx=math.pi/2)
    a.profile([(-.50,gem),(.50,gem),(.66,[(x*.83,y*.83) for x,y in gem])],
              [GOLD,GOLD],mat=m,cap=FRAME)
    a.profile([(.66,[(x*.66,y*.66) for x,y in gem]),(.84,[(x*.31,y*.31) for x,y in gem])],
              [PINK],'Glow',m)
    # A belt enters at z=.74. Cut a real four-stud throat through the lip and lamp.
    opening=Kit('opening',[],None)
    opening.case([(.74,4.05,4.02,.22),(.89,4.34,4.02,.26),
                  (2.72,4.34,4.02,.26),(2.98,3.83,4.02,.25)],
                 [FRAME]*3,mat=transform(0,-3.55),steps=1)
    verts,faces,_=opening.parts['Body']
    a.cutters={'Body':(verts,faces,FRAME),'Glow':(verts,faces,'#FFFFFF')}
    return a.finish()

