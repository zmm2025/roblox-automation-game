from forms import *

SECTION=[(-1.82,0),(1.82,0),(1.98,.15),(1.98,.75),(1.94,.93),
         (1.82,1.01),(1.61,1.01),(1.51,.93),(1.51,.74),(-1.51,.74),
         (-1.51,.93),(-1.61,1.01),(-1.82,1.01),(-1.94,.93),(-1.98,.75),(-1.98,.15)]
PAINT=[FRAME,FRAME,FRAME,TEAL,TEAL,TEAL,TEAL,FRAME,BELT,FRAME,TEAL,TEAL,TEAL,TEAL,FRAME,FRAME]
ARROW=[(-.92,-.42),(0,-.99),(.92,-.42),(.92,.17),(0,-.39),(-.92,.17)]


def lane(a, stations, mat=None):
    a.solid([[(x,y,z+h) for x,z in SECTION] for y,h in stations],
            [PAINT]*(len(stations)-1),mat=mat,cap=FRAME)


def belt_arrow(a,mat,scale=.85):
    enamel(a,ARROW,[(.738,scale),(.767,scale)],[YELLOW],mat)


def lift_ring(a,bottom,top,outer=1.58,inner=1.24,role='Body',color=TEAL):
    ring(a,[(bottom,outer),(top,outer),(top,inner),(bottom,inner)],
         [color,color,FRAME if role=='Body' else color,color],8,role)
