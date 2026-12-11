import math
from kit import *


def build():
    a=Kit('item_sunstone_ore',[1.6,1.6],GOLD)
    rings=[]
    shape=[1,.86,.97,.89,1,.90,.95]
    for z,rx,ry,phase,dx,dy in ((0,.49,.39,.10,-.07,-.02),
                                 (.39,.78,.67,-.12,-.03,0),(.96,.72,.66,.19,.04,.07),
                                 (1.40,.38,.35,.36,.12,.09)):
        loop=[]
        for i,s in enumerate(shape):
            angle=TAU*i/7+phase
            dz=0 if z==0 else .11*math.sin(2*angle+.16)
            loop.append((dx+s*rx*math.cos(angle),dy+s*ry*math.sin(angle),z+dz))
        rings.append(loop)
    a.solid(rings,[GOLD]*3,'Glow')
    for obj in a.finish().objects.values():
        for face in obj.data.polygons:
            face.use_smooth=False
    return a

