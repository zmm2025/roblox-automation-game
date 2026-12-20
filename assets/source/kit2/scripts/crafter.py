from trays import *


def parts():
    a=Kit('crafter',[12,12],ICE,{'Spin':(0,.30,6.16)})
    a.case([(0,9.58,8.12,1.25),(.25,10.22,8.69,1.44),(.77,10.22,8.69,1.44),
            (1.14,9.68,8.24,1.37),(1.56,9.96,8.34,1.44),
            (4.52,9.75,8.12,1.50),(5.08,9.44,7.90,1.48),
            (5.31,9.44,7.90,1.48),(5.81,8.62,7.16,1.29)],
           [FRAME,FRAME,BLUE,BLUE,BLUE,BLUE,'#FFFFFF',BLUE])
    # A broad visor sits behind two oval eyes, above the output apron.
    m=transform(0,-3.94,3.54,rx=FRONT)
    a.case([(0,6.63,2.98,.88),(.35,6.84,3.00,.88),(.56,6.52,2.70,.78)],
           [BLUE,FRAME],mat=m)
    a.case([(.56,6.02,2.25,.69),(.68,5.85,2.13,.65)],[ICE],'Glow',m)
    for s in (-1,1):
        a.case([(.682,.47,.89,.22),(.76,.43,.82,.20)],[FRAME],
               mat=m @ transform(s*1.61,.09),steps=1)
    a.drum([(5.8,2.79),(6.02,2.91),(6.16,2.68)],[FRAME,'#FFFFFF'],mat=transform(0,.30),n=12)
    m=transform(0,.30)
    a.drum([(6.16,2.58),(6.40,2.71),(6.64,2.46)],[BLUE,BLUE],'Spin',m,12)
    # Paired pincers are integral with the carousel and rotate as one toy.
    arm=[(.70,0),(1.73,0),(2.64,1.64),(3.55,1.51),(3.77,1.95),
         (2.53,2.50),(2.12,2.38)]
    claw=[(-.57,.04),(-.50,-.29),(-.11,-.72),(-.22,-.89),(-.82,-.48),(-.92,-.06)]
    for s in (-1,1):
        mount=m @ transform(z=6.38,rz=0 if s==1 else math.pi)
        face=mount @ transform(0,.33,rx=FRONT)
        enamel(a,arm,[(-.04,.96),(.12,1),(.70,1),(.83,.97)],[BLUE,BLUE,'#FFFFFF'],face,'Spin')
        joint=mount @ transform(2.48,-.50,2.00,rx=FRONT)
        a.drum([(0,.40),(.13,.42),(.23,.31)],['#FFFFFF',FRAME],'Spin',joint,8,cap=ICE)
        for t in (-1,1):
            enamel(a,[(t*x,y) for x,y in claw],[(0,1),(.43,1)],['#FFFFFF'],
                   mount @ transform(3.56,.20,1.72,rx=FRONT),'Spin')
    return a


def build():
    a=parts()
    output_apron(a)
    socket_openings(a)
    return a.finish()
