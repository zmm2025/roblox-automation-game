from tracks import *


def build():
    a=Kit('lift_top',[4,4],MINT)
    lift_ring(a,0,.38,color=YELLOW)
    lane(a,[(-.76,0),(-2,0)])
    belt_arrow(a,transform(0,-1.32),.47)
    # Sweep the tube's annular cross section through a quarter bend.
    # At its mouth the lower face sits flush with the outgoing belt.
    levels=[]
    for i in range(4):
        t=i*FRONT/3
        radius=1.29
        center=(0,-.46-radius*(1-math.cos(t)),.36+radius*math.sin(t))
        m=transform(*center,rx=t)
        levels.append(m)
    # The rear shell flattens into an oval outlet as the bend approaches the deck.
    outer=[]; inner=[]
    for i,m in enumerate(levels):
        for rings,r,h in ((outer,1.49,1.49),(inner,1.24,1.24)):
            rings.append([tuple(m @ Vector((x,y+.46*(1-i/3),0))) for x,y in
                          circle(8,r,h*(1-.48*i/3),math.pi/8)])
    # Build a closed bent annulus with no end discs.
    verts,faces,paint=a.parts.setdefault('Body',([],[],[]))
    start=len(verts)
    rings=outer+inner[::-1]
    for loop in rings:
        verts.extend(loop)
    for j in range(len(rings)):
        k=(j+1)%len(rings)
        color=YELLOW if j==len(outer)-1 else TEAL if j<len(outer)-1 else FRAME
        for i in range(8):
            h=(i+1)%8
            faces.append(tuple(start+p for p in (8*j+i,8*j+h,8*k+h,8*k+i)))
            paint.append(color)
    return a.finish()
