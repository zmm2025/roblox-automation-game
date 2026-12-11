import math
from kit import *
from mathutils.bvhtree import BVHTree


def build():
    a=Kit('node_sunstone',[8,8],GOLD)
    scales=[.91,.97,1,.93,.94,.89,.99,.94,.96,.88,1,.97,.93,.98]
    rings=[]
    for j,(rx,ry,z) in enumerate(((3.64,3.33,0),(3.94,3.58,.35),
                                   (3.69,3.30,.91),(2.79,2.56,1.33),(1.40,1.29,.94))):
        loop=[]
        for i,scale in enumerate(scales):
            t=TAU*i/len(scales)+(.07 if j==2 else 0)
            wave=math.sin(i*4.35)*.26 if j>=2 else 0
            x,y=scale*rx*math.cos(t),scale*ry*math.sin(t)
            cut=.58 if y < -1.1 and abs(x)<1.9 and j>=2 else 0
            loop.append((x,y,z+wave-cut))
        rings.append(loop)
    a.solid(rings,[FRAME,ROCK,ROCK,ROCK],cap=ROCK)
    rock=BVHTree.FromPolygons(a.parts['Body'][0],a.parts['Body'][1])
    def crystal(x,y,z,h,r,tilt,angle,n=5):
        contact,_,_,_=rock.ray_cast((x,y,5),(0,0,-1))
        z=min(z,contact.z-.16)
        m=transform(x,y,z,rz=angle,ry=tilt)
        loop=circle(n,r,phase=.22)
        rings=[]
        for height,rad,dx in ((0,.86,0),(.70,1,.04),(.91,.51,.19),(1,.095,.27)):
            tilt_cut=.22 if height==.70 else 0
            rings.append([(xx*rad+dx*r,yy*rad,height*h+tilt_cut*xx) for xx,yy in loop])
        a.solid(rings,[GOLD]*3,'Glow',m)
    # The central depression clears the drill tip. The tall seams grow at the rim.
    for spec in ((-2.66,.58,.78,3.20,.61,.22,2.8,5),(-2.21,1.22,.91,2.35,.59,.24,2.18,5),
                 (-2.95,.06,.64,1.80,.54,.50,-2.7,5),(2.47,1.30,.85,2.76,.64,.24,.4,6),
                 (2.61,1.96,.72,1.69,.47,.52,.85,5),(1.88,1.47,1.05,1.73,.48,.15,2.5,5),
                 (-1.42,-2.44,.79,1.39,.48,.52,-2.0,5),(-.91,-2.57,.69,1.04,.38,.40,-1.0,5),
                 (1.89,-2.13,.82,1.08,.42,.38,-.6,5)):
        crystal(*spec)
    # Two shallow flecks of pale host mineral on the exposed rock face.
    for x,y,angle in ((-.28,-2.88,.32),(2.81,-.50,1.06)):
        point,normal,_,_=rock.ray_cast((x,y,5),(0,0,-1))
        m=Matrix.Translation(point) @ normal.to_track_quat('Z','Y').to_matrix().to_4x4() @ transform(rz=angle)
        loop=[(-.52,-.06),(-.14,-.20),(.45,-.05),(.50,.07),(-.17,.18)]
        a.profile([(-.12,loop),(.08,[(x*.78,y*.78) for x,y in loop])],[PALE],mat=m)
    a.finish()
    for obj in a.objects.values():
        for face in obj.data.polygons:
            face.use_smooth=False
    return a


