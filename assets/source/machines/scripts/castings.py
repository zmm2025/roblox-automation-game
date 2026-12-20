"""Machine castings, in studs. Each local port faces -Y with its origin on the grid edge."""
import sys
from pathlib import Path
from math import atan
sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT.parent
sys.path[:0] = [str(SOURCE/f'kit{k}/scripts') for k in (3, 4, 2, 1)]
from forms6 import band, lathe, B, G, S, T, Z, BLUE, EDGE, DECK, GOLD, ICE, TEAL, WHITE, Model, Vector, box, kit, pi, prism, rounded, transform, xf
import core, machines, drill, forge, cracker, crafter, cash_portal

FRAME, STEEL, SILVER = kit.FRAME, core.STEEL, core.SILVER
DECK_Z = .74
# Body, shoulder, and the colour behind each bank of rollers.
PAINT = {
    'drill': (kit.ORANGE, kit.YELLOW, '#AB5221'),
    'forge': (kit.ROSE, kit.YELLOW, '#B93054'),
    'cracker': ('#A259FF', '#5BFFB0', '#673099'),
    'crafter': ('#2F7BFF', WHITE, '#284AB1'),
    'generator': (BLUE, TEAL, '#185876'),
    'cash_portal': (WHITE, GOLD, '#218F78'),
    'core_intake': (kit.WHITE, kit.GOLD, '#962859'),
}


def case(a, levels, colors, cap=None, m=Z, role=B):
    loops = [xf([(x,y,z) for x,y in rounded(w,d,r,1)],m) for z,w,d,r in levels]
    a.loft(role, loops, colors, cap=cap)


def throat(a, m, out, paint):
    body, trim, shade = paint
    # The walls flare towards the belt. The two walls that meet at a
    # corner share a mitre, so you cannot see through the adjoining intake.
    def panel(pts,color):
        a.face(B, xf(pts,m),color)

    width = 1.26 if out else 1.60
    bevel = .18 if out else .48
    for sign in (-1,1):
        def strip(left,right,color):
            pts = [left[0],right[0],right[1],left[1]]
            panel([(sign*x,y,z) for x,y,z in (pts if sign>0 else reversed(pts))],color)

        outer = [(1.92,.16,.64),(1.92,.16,2.64)]
        face = [(width,.06,.64),(width,.06,2.83-bevel)]
        inset = [(1.18,.47,.64),(1.18,.47,2.51)]
        back = [(.48,1.52,.64),(.48,1.52,2.56)]
        strip(face,outer,body)
        strip(inset,face,trim if out else STEEL)
        strip(back,inset,shade)
        strip(outer,[(1.72,.62,.64),(1.72,.62,2.94)],shade)
        shoulder = [(width-bevel,.06,2.83),(1.42,.16,3.12)]
        strip(shoulder,[face[1],outer[1]],body)
        strip(shoulder,[(1.12,.86,3.48),(1.54,.7,3.55)],body)
        strip([outer[1],(1.72,.62,2.94)],[shoulder[1],(1.54,.7,3.55)],shade)
        strip([inset[1],back[1]],[(1.0,.47,2.83),(.37,1.52,2.83)],FRAME)
        strip([face[1],inset[1]],[shoulder[0],(1.0,.47,2.83)],trim if out else STEEL)
        # Section matches the top of a straight belt, including its bevels.
        rail = [(1.51,.64),(1.51,.93),(1.61,1.01),(1.82,1.01),(1.94,.93),(1.98,.75),(1.98,.64)]
        for (x,z),(u,h) in zip(rail,rail[1:]):
            strip([(x,0,z),(x,.19,z)],[(u,0,h),(u,.19,h)],TEAL)
        panel([(sign*x,0,z) for x,z in (rail if sign<0 else reversed(rail))],TEAL)
    # A continuous sloping seat for the enamel light.
    span = 1.43 if out else 1.61
    panel([(-span,.055,2.82),(span,.055,2.82),(span,.055,3.04),(-span,.055,3.04)],trim if out else STEEL)
    panel([(-span,.055,3.04),(span,.055,3.04),(1.28,.86,3.62),(-1.28,.86,3.62)],shade if out else FRAME)
    panel([(-span,.055,2.82),(-.56,1.56,2.82),(.56,1.56,2.82),(span,.055,2.82)],FRAME)
    for s in (-1,1):
        side = [(s*span,.055,2.82),(s*1.28,.86,2.82),(s*1.28,.86,3.62),(s*span,.055,3.04)]
        panel(side if s>0 else side[::-1],shade)
    panel([(-.5,1.51,.64),(.5,1.51,.64),(.5,1.51,2.84),(-.5,1.51,2.84)],shade)
    # Finish the landing flush with the belt right up to the first roller.
    panel([(-1.51,0,.74),(1.51,0,.74),(1.23,.115,.74),(-1.23,.115,.74)],DECK)
    panel([(-1.51,0,.53),(1.51,0,.53),(1.51,0,.74),(-1.51,0,.74)],FRAME)
    # Only the upper facets of the rollers show above the bed.
    for i in range(3):
        y = .24+i*.44
        r = 1.23-i*.19
        arc = [(y+.208,.64),(y+.11,.74),(y-.11,.74),(y-.208,.64)]
        for (v,z),(u,h),c in zip(arc,arc[1:],(STEEL,SILVER,EDGE)):
            panel([(-r,v,z),(-r,u,h),(r,u,h),(r,v,z)],c)


def foundation(a, name):
    paint = PAINT[name]
    body, trim, shade = paint
    w,d = a.meta['footprint_studs']
    is_drill = name == 'drill'
    # The auger needs daylight all the way down to the rock.
    depth = 2 if is_drill else d
    at = transform(0,(depth-d)/2)
    case(a,[(0,w-.36,depth-.28,.27),(.17,w-.04,depth,.24),
            (.53,w-.04,depth,.24),(.66,w-.16,depth-.06,.22)],
         [FRAME,FRAME,shade],cap=DECK,m=at)
    if is_drill:
        case(a,[(.58,7.2,.45,.14),(3.17,7.2,.45,.14)],
             [shade],m=transform(0,-2.28))
        case(a,[(2.89,7.3,.98,.2),(3.35,7.64,1.06,.23),(3.61,7.26,.98,.2)],
             [FRAME,body],m=transform(0,-2.67))
    else:
        # The recessed drum supports the upper casing between the hoppers.
        case(a,[(.6,w-3.1,d-3.1,.6),(1.09,w-3.1,d-3.1,.6),
                (1.31,w-3.5,d-3.5,.72),(2.41,w-3.5,d-3.5,.72),
                (2.62,w-3.1,d-3.1,.6),(3.05,w-3.1,d-3.1,.6)],
             [STEEL,trim,shade,trim,FRAME])
        case(a,[(2.86,w-1.67,d-1.67,.43),(3.18,w-1.37,d-1.37,.58),
                (3.42,w-1.53,d-1.53,.58),(3.62,w-1.79,d-1.79,.62)],
             [FRAME,body,body],cap=body)
    for side in range(4):
        if (is_drill and side != 0) or (name == 'core_intake' and side == 2):
            continue
        length, across = (w,d) if side%2 == 0 else (d,w)
        out = side == 0 and name in ('drill','forge','cracker','crafter')
        for x in range(2-length//2,length//2,4):
            m = transform(rz=side*pi/2) @ transform(x,-across/2)
            throat(a,m,out,paint)
        for x in range(4-length//2,length//2,4):
            # The spine between two hoods carries the weight down to the floor.
            m = transform(rz=side*pi/2) @ transform(x,-across/2)
            profile = [(.20,.62),(1.31,.62),(1.31,3.58),(.78,3.58),(.20,2.94)]
            a.loft(B,[xf([(u,y,z) for y,z in profile],m) for u in (-.59,.59)],
                   [FRAME,shade,body,body,shade])
    if name == 'core_intake':
        case(a,[(.6,15.3,1.63,.33),(3.25,15.3,1.63,.33)],
             [STEEL],m=transform(0,3.12))


def machine(name):
    size = 12 if name == 'crafter' else 8
    w = 16 if name == 'core_intake' else size
    a = Model(name+'_rollers',3200,footprint_studs=[w,size],tray_deck_z_studs=DECK_Z)
    if name in ('drill','forge','cracker','crafter'):
        a.meta['output_cells_x_studs'] = list(range(2-w//2,w//2,4))
    if name == 'core_intake':
        a.tint = kit.PINK
        core.coupling(a)
        case(a,[(3.51,14.65,6.06,1.2),(3.83,14.84,6.18,1.3),
                (5.19,14.84,6.18,1.3),(5.58,14.28,6.06,1.3)],
             [kit.GOLD,kit.GOLD,kit.WHITE])
        case(a,[(3.88,14.94,6.28,1.3),(5.12,14.94,6.28,1.3)],
             [WHITE],role=G)
        for x in (-4,0,4):
            m = transform(x,-3.07,4.5,rx=pi/2,rz=0)
            prism(a,[(0,-.91),(.72,0),(0,.91),(-.72,0)],[(0,1),(.24,1),(.33,.84)],
                  [core.HONEY,kit.GOLD],m,cap=kit.GOLD)
            prism(a,[(0,-.52),(.44,0),(0,.52),(-.44,0)],[(.32,1),(.41,.86)],[WHITE],m,G)
    elif name == 'generator':
        a.tint = '#FFFFFF'
        machines.turbine(a)
        # Seat the rotor between its two bearings, clear of all four feeds.
        for role,faces in a.faces.items():
            a.faces[role] = [([(x,y,z+2.28) for x,y,z in pts],c) for pts,c in faces]
        a.pivots[S] = (0,-1.43,5.70)
        for x in (-2.4,2.4):
            box(a,.4,1.81,.26,.06,ICE,transform(x,-1.11,4.27),G)
    else:
        src = {'drill':drill,'forge':forge,'crafter':crafter,
               'cracker':cracker,'cash_portal':cash_portal}[name].parts()
        a.tint = src.tint
        # Keep each moving assembly and its bearing in the same coordinate
        # system. The old lower skirt is buried in the new shoulder.
        def seat(x,y,z,role=None):
            if name == 'drill':
                return x, y+.56*max(0,1-z/5) if role==B and y<0 and abs(x)>1.3 and z<5 else y, z
            if name == 'cracker':
                return x,y,3.55+(z-1.51)*.78
            if name == 'cash_portal':
                return x,y,3.55+(z-1.61)*.87
            return x,y,3.24+(z-1.02)*(.90 if name=='forge' else 1)
        for role,(verts,faces,colors) in src.parts.items():
            for f,c in zip(faces,colors):
                if role==B and name!='drill' and max(verts[i][2] for i in f)<1.2:
                    continue
                a.face(role,[seat(*verts[i],role) for i in f],c)
        a.pivots = {r:seat(*p) for r,p in src.origins.items()}
    foundation(a,name)
    return a


def signal(out):
    a = Model('outfeed_light' if out else 'hopper_light',100,footprint_studs=[4,4])
    # Chevron and two end bars set into the sloping face of the cowl.
    m = transform(0,.45,3.33,rx=atan(.58/.805))
    chevron = [(-.78,-.01),(0,-.41),(.78,-.01),(.78,.38),(0,-.02),(-.78,.38)]
    prism(a,chevron,[(-.04,1),(.04,1)],['#FFFFFF'],m @ transform(rz=0 if out else pi),T)
    for s in (-1,1):
        prism(a,[(-.12,-.23),(.12,-.23),(.12,.23),(-.12,.23)],
              [(-.04,1),(.04,1)],['#FFFFFF'],m @ transform(s*1.06,0),T)
    return a


def shutter():
    a = Model('outfeed_shutter',120,footprint_studs=[4,4])
    for z in (.68,1.24,1.80,2.36):
        profile = [(.34,z),(.49,z),(.49,z+.56),(.34,z+.56),(.26,z+.45)]
        a.loft(B,[[(x,y,h) for y,h in profile] for x in (-1.34,1.34)],
               [FRAME,STEEL,FRAME,SILVER,STEEL])
    return a
