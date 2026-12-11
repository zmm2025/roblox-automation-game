from trinkets import *


def build():
    a=Kit('item_prism_lantern',[1.8,1.8],ICE)
    verts,faces,paint=a.parts.setdefault('Body',([],[],[]))
    corners=[(-.53,-.44),(.53,-.44),(.53,.44),(-.53,.44)]
    def point(x,y,z):
        verts.append((x,y,z))
        return len(verts)-1
    def face(ids,color):
        faces.append(tuple(ids))
        paint.append(color)
        a.colors.add(color)
    def lip(z):
        indices=[]
        for i,(x,y) in enumerate(corners):
            xx,yy=corners[(i+1)%4]
            for t in (0,.15,.85):
                indices.append(point(x+(xx-x)*t,y+(yy-y)*t,z))
        return indices
    low,high=lip(.22),lip(1.05)
    foot=[point(x*.81,y*.81,0) for x,y in corners]
    roof=[point(x*.33,y*.33,1.41) for x,y in corners]
    face(foot[::-1],GOLD)
    face(roof,FRAME)
    for i in range(4):
        j=(i+1)%4
        edge=[(3*i+k)%12 for k in range(4)]
        face([foot[i],foot[j]]+[low[k] for k in edge[::-1]],GOLD)
        face([high[k] for k in edge]+[roof[j],roof[i]],FRAME)
        # A triangular brass post grows from each corner of the octagonal floor.
        tri=[(3*i-1)%12,3*i,3*i+1]
        for p,q in zip(tri,tri[1:]+tri[:1]):
            face([low[p],low[q],high[q],high[p]],GOLD if p==3*i else FRAME)
    centre=[k for k in range(12) if k%3]
    face([low[k] for k in centre],GOLD)
    face([high[k] for k in centre[::-1]],FRAME)
    square=[(-.41,-.34),(.41,-.34),(.41,.34),(-.41,.34)]
    enamel(a,square,[(.22,1),(1.05,1)],[ICE],role='Glow')
    ring(a,[(-.06,.195),(.075,.21),(.006,.115)],[GOLD]*3,4,
         mat=transform(0,0,1.55,rx=FRONT),phase=0)
    return ready(a,False)
