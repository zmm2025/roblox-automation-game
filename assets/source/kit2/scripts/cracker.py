from trays import *


def parts():
    pivot=(0,-.47,4.20)
    a=Kit('cracker',[8,8],MINT,{'Bob':pivot})
    a.travel=2.0
    a.case([(0,6.32,5.64,.92),(.20,6.74,6,.99),(.62,6.74,6,.99),
            (.82,6.54,5.85,.90),(1.28,6.68,5.84,.91),(1.56,6.20,5.37,.86)],
           [FRAME,FRAME,PURPLE,PURPLE,PURPLE],steps=1)
    # Upright C casting keeps the daylight between the hammer and the bowl.
    m=transform(0,1.64)
    a.case([(1.40,4.71,2.32,.67),(1.87,4.54,2.24,.63),(5.89,3.57,1.93,.54),
            (6.71,4.26,2.36,.63)],[PURPLE,PURPLE,PURPLE],mat=m,steps=1)
    a.case([(6.30,4.37,4.08,.69),(6.62,4.92,4.52,.90),(6.90,4.92,4.52,.90),
            (7.65,4.67,4.39,.89),(7.96,4.14,3.92,.81)],
           [FRAME,MINT,PURPLE,PURPLE],mat=transform(0,.65),steps=1)
    a.drum([(1.51,1.73),(1.69,2.10),(1.95,2.23),(2.14,2.12),
            (2.14,1.80),(1.91,1.55)],[FRAME,PURPLE,PURPLE,PURPLE,FRAME],
           n=14,mat=transform(0,-.47),cap=FRAME)
    ring(a,[(2.14,2.10),(2.21,2.11),(2.25,2.04),(2.25,1.84),(2.14,1.80)],
         [MINT]*5,14,'Glow',transform(0,-.47))
    # A big square mallet, with its eyes and mouth on the moving casting.
    m=transform(*pivot)
    a.case([(0,2.82,2.35,.49),(.18,3.51,2.82,.68),(.49,3.63,2.90,.70),
            (.61,3.63,2.90,.70),(1.60,3.48,2.82,.64),(1.83,3.06,2.49,.57)],
           [FRAME,FRAME,MINT,PURPLE,PURPLE],'Bob',m)
    a.drum([(1.83,.67),(4.23,.67)],[SILVER],'Bob',m,8)
    a.drum([(7.94,1.23),(8.12,1.28),(8.54,.69)],
           [FRAME,PURPLE],mat=transform(0,-.47),n=8,cap=MINT)
    for x in (-.86,.86):
        a.case([(0,.38,.55,.17),(.12,.36,.52,.16)], [FRAME],'Bob',
               m @ transform(x,-1.36,1.12,rx=FRONT),steps=1)
    smile=[(-.36,.11),(0,-.02),(.36,.11),(.27,-.12),(0,-.23),(-.27,-.12)]
    enamel(a,smile,[(0,1),(.15,1)],[FRAME],m @ transform(0,-1.36,1.08,rx=FRONT),'Bob')
    return a


def build():
    a=parts()
    output_apron(a)
    socket_openings(a)
    return a.finish()
