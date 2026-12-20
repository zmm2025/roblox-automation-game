from forms6 import *
sys.path.append(str(SOURCE/'kit2/scripts'))
import trays

def apron(a,width):
    tray=kit.Kit('generator',[width,width],None)
    trays.output_apron(tray)
    kit_part(a,tray)
def generator():
    a=Model('generator',1800,'#FFFFFF',output_cells_x_studs=[-2,2],tray_deck_z_studs=.74)
    apron(a,8)
    turbine(a)
    return a

def turbine(a):
    # A low open cradle carries the turbine above both output lanes.
    for x in (-2.40,2.40):
        box(a,1.04,4.9,1.47,.18,EDGE,transform(x,.16,.74),cap=BLUE)
    case=transform(0,2.9,3.42,rx=pi/2)
    lathe(a,[(0,1.60),(.25,2.08),(.60,2.05),(.72,1.70),(3.12,1.70),(3.42,2.24),(3.84,2.24)],
          [BLUE,TEAL,BLUE,F,BLUE,TEAL],case,n=16,cap=F)
    for d in (1.15,1.97,2.79):
        lathe(a,[(d,1.74),(d+.08,1.88),(d+.27,1.88),(d+.33,1.74)],[GOLD,'#DC732F',GOLD],case,n=12)
    face=transform(0,-1.08,3.42,rx=pi/2)
    band(a,[(0,2.30),(.24,2.34),(.38,2.16),(.38,1.81),(0,1.84)],[F,TEAL,ICE,BLUE,F],face,n=18)
    a.pivots[S]=(0,-1.43,3.42)
    for i in range(8):
        m=face@transform(z=.26,rz=i*tau/8)
        prism(a,[(.32,-.14),(1.08,-.49),(1.79,-.32),(1.87,.11),(1.38,.13),(.45,.24)],
              [(0,.98),(.14,1)],[[BLUE,BLUE,GOLD,PALE,GOLD,BLUE]],m,S,cap=GOLD if i%2 else '#FFD76A')
    lathe(a,[(.23,.67),(.48,.59),(.62,.37)],[BLUE,TEAL],face,S,12)
    lathe(a,[(.62,.36),(.70,.28)],[ICE],face,G,12)
    # High-voltage bushings and a cast lightning medallion on the right flank.
    for x in (-1.58,1.58):
        m=transform(x,1.72,4.50)
        lathe(a,[(0,.34),(.98,.32),(1.32,.19)],[EDGE,GOLD],m,n=6)
        for z in (.46,.89):
            lathe(a,[(z,.31),(z+.1,.53),(z+.21,.29)],[BLUE,ICE],m,n=8)
        lathe(a,[(1.23,.24),(1.44,.26),(1.53,.14)],[GOLD,PALE],m,n=8)
    flank=transform(2.48,.42,2.60,rz=pi/2,rx=pi/2)
    lathe(a,[(-.32,.94),(0,1.02),(.13,.91)],[BLUE,TEAL],flank,n=8,cap=F)
    badge(a,BOLT,.68,flank@transform(z=.14),PALE,G)
    # Square fill hopper at the rear, with a recessed throat.
    m=transform(-2.63,1.22,2.08)
    band(a,[(0,.50),(.95,1.23),(1.12,1.23),(1.12,.94),(.23,.36)],[BLUE,GOLD,PALE,EDGE,F],m,n=4)

def sorter():
    a=Model('sorter',850,'#FFFFFF',tray_deck_z_studs=.74,output_cells_x_studs=[0])
    apron(a,4)
    # Portals on the sides clear the deck for the reject lanes.
    for x in (-1.49,1.49):
        box(a,.61,.76,2.34,.09,BLUE,transform(x,.35,.74))
        box(a,.67,.81,.29,.06,TEAL,transform(x,.35,1.03))
    loop=[(-1.83,-.28),(-1.45,-.56),(-1.15,-.29),(1.14,-.29),(1.43,-.56),(1.83,-.28),(1.81,.30),(1.48,.55),(-1.47,.55),(-1.82,.28)]
    prism(a,loop,[(0,.97),(.12,1),(.68,1),(.77,.95)],[TEAL,BLUE,TEAL],transform(0,.73,2.85,rx=pi/2))
    m=transform(0,-.075,2.90,rx=pi/2)
    lathe(a,[(0,.66),(.13,.68),(.24,.55)],[F,EDGE],m,n=8)
    lathe(a,[(.24,.50),(.33,.45),(.39,.33)],['#C2C2C2','#FFFFFF'],m,T,8,cap='#F8F8F8')
    for x in (-1,1):
        box(a,.40,.09,.13,.03,ICE,transform(x*.99,-.10,2.82),G)
    return a
CHEV=[(-.8,-.34),(0,.14),(.8,-.34),(.8,.03),(0,.56),(-.8,.03)]
def tube_end(launch):
    a=Model('tube_in' if launch else 'tube_out',1150,'#FFFFFF',tray_deck_z_studs=.74,output_cells_x_studs=[0] if not launch else [])
    apron(a,4)
    cy=.28
    m=transform(0,cy)
    # Feet stay either side of the belt. The open mouth has a real hollow interior.
    for x in (-1.45,1.45):
        box(a,.43,1.12,1.65,.11,BLUE,m@transform(x,0,.74))
    if launch:
        profile=[(1.99,1.63),(2.24,1.67),(3.12,.94),(3.29,.94),(3.29,.76),(3.02,.76),(2.10,1.37),(1.99,1.39)]
        colors=[GOLD,TEAL,BLUE,ICE,EDGE,BLUE,GOLD,F]
    else:
        profile=[(1.85,.67),(2.10,.71),(2.92,1.52),(3.21,1.54),(3.28,.96),(3.28,.76),(2.92,.95),(2.06,.49),(1.85,.48)]
        colors=[PALE,GOLD,BLUE,TEAL,ICE,EDGE,F,BLUE,F]
    band(a,profile,colors,m,n=12)
    # Isolate the continuous glazing so the importer can set its transparency separately.
    tube(a,.91,.885,3.26,3.05,'#CAF4FA',m,'Body2',14)
    for angle in (pi*.17,pi*.83,pi*1.5):
        x,y=.95*cos(angle),.95*sin(angle)
        beam(a,(x,cy+y,3.21),(x,cy+y,6.32),.068,TEAL if launch else GOLD,n=5)
    # Repeated physical arrow plates read from each side. Both ends share a channel colour.
    for theta in (0,pi/2,pi,3*pi/2):
        for z in (4.00,4.62):
            face=m@transform(rz=theta)@transform(0,-.97,z,rx=pi/2)@transform(rz=0 if launch else pi)
            badge(a,CHEV,.52,face,TEAL if launch else GOLD,depth=.075)
    band(a,[(5.18,1.02),(5.25,1.12),(5.72,1.12),(5.79,1.02),(5.79,.89),(5.18,.89)],
         ['#CBCBCB','#FFFFFF','#F3F3F3','#DDDDDD','#D0D0D0','#CCCCCC'],m,T,14)
    if launch:
        lathe(a,[(6.27,.93),(6.35,1.11),(6.54,1.11),(6.72,.75),(7,.35)],[F,TEAL,BLUE,ICE],m,n=12)
        lathe(a,[(6.86,.52),(7.23,.16)],[ICE],m,G,12)
    else:
        lathe(a,[(6.25,1.01),(6.36,1.34),(6.66,1.33),(6.83,.96)],[F,GOLD,BLUE],m,n=10)
        lathe(a,[(6.82,.76),(6.95,.66)],[PALE],m,G,10)
    return a

