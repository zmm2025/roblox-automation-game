from forms6 import *

def wall(variant):
    a=Model('rock_wall_'+variant,1250,tile_studs=[24,0,42])
    # Alternating rows run across both side cuts, so a joint may pass through a stone.
    nx,nz=3,6
    def corner(c,r):
        c0=c%nx
        z=r*7+(0 if r in (0,nz) else .95*sin(r*1.83+c0*2.70))
        x=c*8-12+(.9 if r%2 else -2.2)+1.03*sin(c0*2.11+r*1.53)
        return x,-.52,z
    def vertex(p):
        x,y,z=p
        if variant=='b':
            w=sin(pi*(x+12)/24)**2*sin(pi*z/42)
            x+=1.45*w*sin(z*.43)
            z+=1.65*w*cos(x*.41)
            y-=.47*w*sin(x*.72+z*.11)
        return tuple(round(v,5) for v in (x,y,z))
    # Each clipped boundary segment gets its own return quad. No n-gon fans on the sides.
    outline={}
    def add(poly,col):
        for sign in (1,-1):
            poly=stone.clip(poly,lambda p:12+sign*p[0])
        if len(poly)<3: return
        pts=[]
        for p in map(vertex,poly):
            if not pts or pts[-1]!=p: pts.append(p)
        if len(pts)>1 and pts[-1]==pts[0]: pts.pop()
        if len(pts)<3:return
        a.face(T,pts,grey(col))
        for p,q in zip(pts,pts[1:]+pts[:1]):
            if any(abs(p[axis]-edge)<.00002 and abs(q[axis]-edge)<.00002 for axis,edge in [(0,-12),(0,12),(2,0),(2,42)]):
                outline[tuple(sorted((p,q)))]=(p,q)
    for r in range(nz):
        for c in range(-1,nx+1):
            pts=[corner(c,r),corner(c+1,r),corner(c+1,r+1),corner(c,r+1)]
            cx=sum(p[0] for p in pts)/4
            cz=sum(p[2] for p in pts)/4
            seed=Random(80+r*13+c%nx*41)
            inset=[(cx+(x-cx)*seed.uniform(.73,.88),-seed.uniform(1.83,2.40),cz+(z-cz)*seed.uniform(.72,.88)) for x,y,z in pts]
            for i in range(4):
                j=(i+1)%4
                add([pts[i],pts[j],inset[j],inset[i]],(143,182,226,169)[i]+seed.randint(-7,7))
            # A shallow diagonal break crosses each broad tablet.
            add([inset[0],inset[1],inset[2]],197+seed.randrange(19))
            add([inset[0],inset[2],inset[3]],207+seed.randrange(17))
    for p,q in outline.values():
        a.face(T,[q,p,(p[0],0,p[2]),(q[0],0,q[2])],grey(178))
    # A grid on the back matches the return vertices, including the clipped corner stones.
    back=[(v[0],0,v[2]) for v in {p for edge in outline for p in edge}]
    from mathutils.geometry import delaunay_2d_cdt
    boundary=sorted({(x,z) for x,_,z in back},key=lambda p:__import__('math').atan2(p[1]-21,p[0]))
    interior=[(x,z) for x in (-8,-3,3,8) for z in (4,11,18,25,32,39)]
    points=[Vector(pt) for pt in boundary+interior]
    verts,edges,faces,*_=delaunay_2d_cdt(points,[],[list(range(len(boundary)))],1,1e-7)
    for f in faces:
        a.face(T,[(verts[k].x,0,verts[k].y) for k in reversed(f)],grey(152))
    return a
def ledge():
    a=Model('ledge_trim',120,'#FFFFFF',tile_studs=[4,0,0])
    def row(x,more):
        return [(x,y+(more if j in (6,7) else 0),z) for j,(y,z) in enumerate([(-.55,0),(.55,0),(.75,.21),(.75,1.02),(.55,1.2),(-.53,1.2),(-.75,.90),(-.75,.22)])]
    a.loft(T,[row(-2,0),row(-.68,-.04),row(.63,.04),row(2,0)],[[grey(v) for v in vals] for vals in [(139,162,185,208,239,217,179,158),(139,166,185,208,239,212,187,165),(139,162,185,208,239,217,179,158)]])
    # Identical luminous ribbons run through both ends, including their bevel.
    a.loft(G,[[(x,y,z) for y,z in [(-.752,.927),(-.562,1.175),(-.55,1.185),(-.75,.949)]] for x in (-2,2)],[['#FFFFFF']])
    return a

