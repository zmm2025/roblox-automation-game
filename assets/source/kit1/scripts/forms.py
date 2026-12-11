from kit import *

PURPLE, MINT, BLUE = '#A259FF', '#5BFFB0', '#2F7BFF'
HOLLOW, SPORE, COBALT = '#1F5F73', '#FF6BD6', '#2C3FA8'
ICE, RUBY, WOOD = '#4DE8FF', '#FF4FA3', '#B5653A'
FRONT = math.pi / 2


def ring(a, levels, colors, n=16, role='Body', mat=None, phase=None):
    """Closed section revolved around Z. Points follow bottom -> outer wall -> bore."""
    verts, faces, paint = a.parts.setdefault(role, ([], [], []))
    start = len(verts)
    matrix = Matrix.Identity(4) if mat is None else mat
    for z, radius in levels:
        for x,y in circle(n,radius,phase=math.pi/n if phase is None else phase):
            verts.append(tuple(matrix @ Vector((x,y,z))))
    for j,color in enumerate(colors):
        for i in range(n):
            k = (j+1) % len(levels)
            h = (i+1) % n
            faces.append(tuple(start+p for p in (j*n+i,j*n+h,k*n+h,k*n+i)))
            paint.append('#FFFFFF' if role=='Glow' else color)
        a.colors.add(a.tint if role=='Glow' else color)


def enamel(a, outline, levels, colors, mat=None, role='Body', cap=None):
    if sum(x*v-u*y for (x,y),(u,v) in zip(outline,outline[1:]+outline[:1]))<0:
        outline=list(reversed(outline))
    a.profile([(z, [(s*x,s*y) for x,y in outline]) for z,s in levels],
              colors,role,mat,cap)


def tray(a,w,d,mat,color):
    r=w/2
    section=[(-r+.14,0),(r-.14,0),(r,.15),(r,.86),(r-.08,.99),
             (r-.24,.99),(r-.33,.89),(r-.33,.74),(-r+.33,.74),
             (-r+.33,.89),(-r+.24,.99),(-r+.08,.99),(-r,.86),(-r,.15)]
    paint=[FRAME,FRAME,color,color,color,color,color,BELT,color,color,color,color,color,FRAME]
    # The lip and deck share one surface, including the bevel across the nose.
    stations=[(d/2,1,1),(-d/2+.15,1,1),(-d/2,.96,.93)]
    a.solid([[(scale*x,y,z*(height if z>.74 else 1)) for x,z in section]
             for y,scale,height in stations],[paint,paint],mat=mat,cap=color)


def flat(a):
    for obj in a.objects.values():
        for f in obj.data.polygons:
            f.use_smooth=False
    return a


def post(a,x,y,bottom,top,w,d,color):
    outline=[(-w/2,-d/2),(w/2,-d/2),(w/2,d/2),(-w/2,d/2)]
    enamel(a,outline,[(bottom,1),(top,1)],[color],transform(x,y))


def ports(a, mouths, height):
    tool=Kit('ports',[],None)
    for x,y,angle,w,depth in mouths:
        tool.case([(.741,w,depth,.10),(height-.16,w,depth,.10),
                   (height,w-.30,depth,.10)],[FRAME,FRAME],
                  mat=transform(x,y,rz=angle),steps=1)
    verts,faces,_=tool.parts['Body']
    a.cutters['Body']=(verts,faces,FRAME)
