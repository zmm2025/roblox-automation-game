from forms import *


def mound(a,color):
    scales=(.92,1,.90,.96,.89,1,.95,.89,.94,.99,.92,.97)
    loops=[]
    for j,(rx,ry,z) in enumerate(((3.79,3.48,0),(3.96,3.60,.34),(3.68,3.30,.85),
                                    (2.63,2.43,1.07),(1.14,1.10,.72))):
        ring_points=[]
        for i,s in enumerate(scales):
            t=TAU*i/12+(.10 if j==2 else .03)
            wave=.18*math.sin(3.74*i+.53) if j>=2 else 0
            ring_points.append((s*rx*math.cos(t),s*ry*math.sin(t),z+wave))
        loops.append(ring_points)
    a.solid(loops,[FRAME,color,color,color],cap=color)


def mushroom(a,x,y,z,s,tilt=0,spots=True,n=8):
    m=transform(x,y,z,ry=tilt) @ Matrix.Scale(s,4)
    a.drum([(0,.39),(.17,.45),(.88,.30),(1.07,.40)],
           [HOLLOW,HOLLOW,MINT],mat=m,n=n)
    a.drum([(.98,.75),(1.10,.93),(1.35,.83),(1.62,.52),(1.71,.22)],
           [MINT]*4,'Glow',m,n)
    if spots:
        for dx,dy,zz,r in ((.04,.06,1.715,.19),(-.43,-.30,1.60,.20),(.42,-.28,1.61,.17)):
            angle=math.atan2(dy,dx)
            spot=m @ transform(dx,dy,zz,rz=angle,ry=0 if r==.19 else .62)
            a.drum([(-.06,r),(.026,r*.83)],[SPORE],mat=spot,n=6)


def shale(a,mat,scale=1,n=8):
    # Both shell halves follow the same irregular fracture all the way round.
    m=mat @ Matrix.Scale(scale,4)
    loops=[]
    for j,(z,r) in enumerate(((0,.48),(.23,.77),(.70,.87),(.82,.86),
                                     (1.19,.72),(1.45,.43))):
        loop=[]
        for i in range(n):
            t=TAU*i/n+(.08 if j>=4 else 0)
            q=r*(1-.06*(i%3))
            dz=(.23 if i%2 else -.18) if j in (2,3) else .04*math.sin(2*t) if j>0 else 0
            loop.append((q*math.cos(t),q*math.sin(t),z+dz))
        loops.append(loop)
    a.solid(loops[:3],[HOLLOW,HOLLOW],mat=m)
    a.solid(loops[2:4],[MINT],'Glow',m)
    a.solid(loops[3:],[HOLLOW,HOLLOW],mat=m)
    # Small facets at the poles give the top and bottom a natural flat seat.


def shard(a,x,y,z,r,h,angle,tilt,n=5):
    m=transform(x,y,z,rz=angle,ry=tilt)
    loops=[]
    for height,radius,dx in ((0,.77,0),(.59,1,0),(.75,.87,.05),(1,.045,.25)):
        loops.append([(xx*radius+dx*r,yy*radius,height*h+(.31*xx if height==.75 else 0))
                      for xx,yy in circle(n,r,.82*r,.16)])
    a.solid(loops,[ICE]*3,'Glow',m)


def fleck(a,x,y,z,angle,color):
    outline=[(-.44,-.08),(-.19,-.19),(.42,-.08),(.47,.05),(-.11,.16)]
    enamel(a,outline,[(-.06,1),(.07,.82)],[color],transform(x,y,z,rz=angle,rx=.19))
