from forms import *


def parts():
    a=Kit('cash_portal',[8,8],'#49FF93',{'Spin':(0,.16,1.98)})
    a.case([(0,6.65,5.42,.95),(.21,7.29,5.98,1.11),(.61,7.29,5.98,1.11),
            (.83,7.05,5.74,1.08),(1.38,6.93,5.56,1.05),(1.69,6.39,5.10,1.01)],
           [FRAME,GOLD,GOLD,WHITE,WHITE])
    a.case([(1.61,4.70,2.03,.48),(1.90,4.90,2.15,.53),(2.38,4.24,1.70,.44)],
           [FRAME,GOLD],mat=transform(0,.42))
    m=transform(0,.48,4.75,rx=FRONT)
    ring(a,[(-.58,2.83),(-.37,3.11),(-.13,3.20),(.32,3.20),(.52,3.06),
            (.63,2.90),(.63,2.46),(.46,2.29),(-.44,2.29),(-.58,2.43)],
         [WHITE,WHITE,GOLD,WHITE,WHITE,GOLD,GOLD,FRAME,FRAME,WHITE],20,mat=m)
    # A recessed, funnel-shaped field leads into a small central vanishing point.
    field=[]
    for depth,r,twist,relief in ((-.60,2.31,0,0),(.35,2.31,0,0),(.22,1.97,.12,.25),
                                 (.01,1.40,.46,.31),(-.12,.76,.98,.20),(-.28,.15,1.51,.02)):
        field.append([(x,y,depth+relief*(1 if i%5==0 else -.6 if i%5==4 else 0))
                      for i,(x,y) in enumerate(circle(20,r,phase=twist))])
    a.solid(field,[a.tint]*5,'Glow',m)
    for s in (-1,1):
        enamel(a,[(-.38,0),(0,-.40),(.38,0),(0,.49)],[(0,1),(.13,.89)],
               [GOLD],m @ transform(s*2.77,0,.59))
    # Coins follow one horizontal orbit. The uprights turn with the orbit.
    for ang in (-1.74,.30,2.58):
        coin=transform(0,.16,1.98,rz=ang) @ transform(3.02,0,.59,ry=FRONT-.20)
        a.drum([(-.16,.50),(-.08,.57),(.10,.57),(.18,.49)],[GOLD,GOLD,GOLD],
               'Spin',coin,10,cap=GOLD)
        enamel(a,[(-.22,0),(0,-.30),(.22,0),(0,.30)],[(.16,1),(.24,.91)],
               [WHITE],coin,'Spin')
    return a


def build():
    a=parts()
    tray(a,3.85,2.20,transform(0,-2.89),GOLD)
    return a.finish()
