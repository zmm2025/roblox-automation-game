from forms import *


def ready(a,facets=True):
    # Keep the pivot at the centre of the item's resting bounds, even for tilted cuts.
    points=[p for verts,_,_ in a.parts.values() for p in verts]
    shift=[(min(p[i] for p in points)+max(p[i] for p in points))/2 for i in (0,1)]
    shift.append(min(p[2] for p in points))
    for verts,_,_ in a.parts.values():
        verts[:]=[tuple(p[i]-shift[i] for i in range(3)) for p in verts]
    a.finish()
    return flat(a) if facets else a


def loop_band(a,loops,colors,mat=None,role='Body'):
    matrix=Matrix.Identity(4) if mat is None else mat
    verts,faces,paint=a.parts.setdefault(role,([],[],[]))
    k=len(verts)
    n=len(loops[0])
    for loop in loops:
        verts.extend(tuple(matrix @ Vector(p)) for p in loop)
    for j,color in enumerate(colors):
        for i in range(n):
            h=(i+1)%n
            t=(j+1)%len(loops)
            faces.append(tuple(k+p for p in (j*n+i,j*n+h,t*n+h,t*n+i)))
            paint.append('#FFFFFF' if role=='Glow' else color)
        a.colors.add(a.tint if role=='Glow' else color)
