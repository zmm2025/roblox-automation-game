import math
from kit import *


def build():
    pivot=(.45,-.12,5.83)
    a=Kit('forge',[8,8],FIRE,{'Spin':pivot})
    a.case([(0,6.40,5.10,.96),(.22,6.87,5.49,1.04),(.64,6.87,5.49,1.04),
            (.89,6.40,5.16,1.00),(1.26,6.75,5.39,1.05),(1.75,7.18,5.51,1.20),
            (3.74,7.05,5.44,1.25),(4.78,6.65,5.18,1.28),(5.08,6.42,4.94,1.25),
            (5.33,6.35,4.89,1.22),(5.60,5.93,4.58,1.16),(5.83,5.32,4.14,1.1)],
           [FRAME,FRAME,FRAME,ROSE,ROSE,ROSE,ROSE,ROSE,YELLOW,ROSE,ROSE],steps=2)
    # The arched door has a raised reveal and a deep black border.
    arch=[(-.82,0),(.82,0),(1,.19),(1,.65),(.86,.84),(.52,.98),(.29,1.02),
          (-.29,1.02),(-.52,.98),(-.86,.84),(-1,.65),(-1,.19)]
    def door(w,h,levels,colors,role,base):
        a.profile([(d,[(x*w*s,y*h*s) for x,y in arch]) for d,s in levels],
                  colors,role,transform(0,-2.52,base,rx=math.pi/2))
    door(2.35,3.06,[(0,.95),(.24,1),(.53,.96),(.65,.90)],[ROSE,YELLOW,FRAME],'Body',1.22)
    flame=[(-1.66,0),(1.66,0),(1.78,.22),(1.72,.81),(1.43,1.20),
           (1.30,.86),(.99,.65),(.86,1.32),(.46,1.78),(.15,2.16),
           (.21,1.58),(-.13,1.19),(-.48,.94),(-.63,1.25),(-.84,1.54),
           (-.98,1.06),(-1.32,.76),(-1.51,1.03),(-1.69,.84),(-1.78,.25)]
    a.profile([(.64,flame),(.74,flame),(.80,[(x*.97,y*.97) for x,y in flame])],
              [FIRE,FIRE],'Glow',transform(0,-2.52,1.55,rx=math.pi/2))
    # Recessed side vents carry the same arched shape around the casting.
    for side in (-1,1):
        for y in (-.78,.72):
            m=transform(side*3.31,y,2.77,ry=side*math.pi/2)
            a.case([(0,1.48,.62,.28),(.25,1.39,.54,.25),(.29,1.18,.38,.17)],
                   [ROSE,FRAME],mat=m,steps=1,cap=FRAME)
    # A sill projects below the door to meet a conveyor.
    a.case([(0,3.64,1.86,.28),(.18,3.92,2.04,.33),(.73,3.92,2.04,.33),
            (.91,3.64,1.89,.27)],[FRAME,ROSE,YELLOW],mat=transform(0,-2.96),cap=BELT)
    for x in (-1.78,1.78):
        a.block(.28,1.64,.39,.10,YELLOW,transform(x,-3.04,.86))
    # The flared charging hopper has a recessed bowl and an open rim.
    bowl=[]
    for z,w,d,r,slope in ((.14,3.10,1.10,.24,0),(.60,3.33,1.30,.30,.25),
            (1.69,4.32,2.11,.43,.96),(1.86,4.43,2.22,.46,1.00),
            (1.92,4.30,2.09,.41,1.03),(1.92,3.76,1.61,.35,1.03),
            (.74,2.84,.86,.20,.30)):
        bowl.append([(x,y,z-slope*y) for x,y in rounded(w,d,r,1)])
    a.solid(bowl,[FRAME,ROSE,YELLOW,YELLOW,YELLOW,FRAME],mat=transform(0,2.85),cap=BELT)
    a.drum([(5.34,.73),(6.47,.65),(6.55,.89),(6.87,.89),(7.00,.78),
            (7.00,.51),(6.50,.47)],[FRAME,FRAME,YELLOW,YELLOW,YELLOW,FRAME],
           mat=transform(-1.85,.97),n=10,cap=FRAME)
    m=transform(*pivot)
    a.drum([(0,1.42),(.12,1.53),(.22,1.46)],[FRAME,FRAME],mat=m,n=12)
    blade=[(.25,-.22),(.88,-.49),(1.32,-.32),(1.24,.09),(.55,.30)]
    for i in range(4):
        a.profile([(.215,blade),(.37,[(x*.98,y*.98) for x,y in blade])],[YELLOW],
                  'Spin',m@transform(rz=i*math.pi/2))
    a.drum([(.22,.49),(.42,.51),(.55,.37)],[FRAME,ROSE],'Spin',m,10)
    return a.finish()

