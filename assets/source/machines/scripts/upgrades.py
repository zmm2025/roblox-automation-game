"""One extra mesh per upgraded machine. Moving assemblies stay on the original casting."""
from castings import *


def hardware(name, tier):
    gold = tier == 3
    paint, edge, high = (('#FFC53D','#DB761B','#FFE7A1') if gold else
                         ('#3DE0FF','#1675CE','#BAFAFF'))
    size = 12 if name == 'crafter' else 8
    a = Model(f'{name}_level_{tier}',850,footprint_studs=[size,size])

    def collar(x,y,z,r,h):
        lathe(a,[(0,r*.85),(.13,r),(h-.09,r),(h,r*.9)],
              [edge,paint,high],transform(x,y,z),n=10,cap=paint)

    def stack(x,y,z,h,r):
        lathe(a,[(0,r),(.24,r),(.35,.76*r),(h-.45,.76*r),(h-.34,r),
                 (h-.1,r),(h,.88*r),(h,.56*r),(h-.42,.56*r)],
              [edge,paint,paint,FRAME,paint,high,paint,edge],
              transform(x,y,z),n=8,cap=FRAME)

    def armor(w,d,z,h,y=0):
        case(a,[(z,w-.38,d-.38,.58),(z+.14,w,d,.67),
                (z+h-.1,w,d,.67),(z+h,w-.24,d-.24,.65)],
             [edge,paint,high],cap=paint,m=transform(0,y))

    if name == 'drill':
        # The original round eye stays in front of the headband.
        armor(4.96,4.56,6.1,.68)
        collar(0,0,8.23,1.86,.55)
        if gold:
            for s in (-1,1):
                stack(s*2.12,.5,6.41,2.64,.63)
            collar(0,0,8.77,1.22,.49)
    elif name == 'forge':
        armor(6.99,5.41,6.55,.62)
        stack(1.94,1.09,6.74,2.13,.89)
        if gold:
            stack(-1.85,.97,8.24,1.17,.94)
            for x in (-2.58,2.58):
                collar(x,-1.05,6.79,.61,1.04)
    elif name == 'cracker':
        armor(5.25,4.91,7.49,.63,.65)
        # A hollow guide leaves the mallet shaft clear.
        band(a,[(8.51,1.39),(8.68,1.59),(9.04,1.59),(9.16,1.4),
                (9.16,.82),(8.51,.82)],[edge,paint,high,paint,FRAME,edge],
             transform(0,-.47),n=10)
        if gold:
            for x in (-2.42,2.42):
                collar(x,1.34,3.53,.58,4.44)
                collar(x,1.34,7.93,.7,.84)
    elif name == 'crafter':
        armor(10.12,8.61,7.12,.75)
        for s in (-1,1):
            collar(s*3.57,.27,7.78,.78,.62)
        if gold:
            for x in (-4.08,4.08):
                for y in (-2.62,2.62):
                    stack(x,y,7.57,1.98,.67)
    elif name == 'generator':
        face = transform(0,-1.26,5.70,rx=pi/2)
        band(a,[(-.29,2.37),(-.16,2.55),(.21,2.55),(.37,2.37),
                (.37,2.07),(.19,2.02),(-.29,2.02)],
             [edge,paint,high,paint,edge,FRAME,edge],face,n=16)
        for s in (-1,1):
            # The bronze posts end at 8.31. Keep the painted caps clear of them.
            collar(s*1.58,1.72,7.56,.64,.91)
        if gold:
            for s in (-1,1):
                stack(s*2.81,-.64,3.52,4.13,.67)
                collar(s*2.81,-.64,4.34,.79,.5)
    return a
