"""Machine castings, in studs. Each local port faces -Y with its origin on the grid edge."""
import sys
from pathlib import Path
from math import atan
sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT.parent
sys.path[:0] = [str(SOURCE/f'kit{k}/scripts') for k in (3, 4, 2, 1)]
from forms6 import *
ROOT = Path(__file__).resolve().parents[1]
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
    # The rails begin on the same section as belt_straight. The input flares
    # towards the belt. The output has a short, square-ended projecting nose.
    def section(y, outer, inner, bevel, top):
        side = [(outer,.68),(outer,2.65),(outer-.26,top),(inner-bevel,top),
                (inner-bevel,2.84),(inner,2.84-bevel),(inner,.68)]
        return xf([(sign*x,y,z) for x,z in (side if sign>0 else reversed(side))],m)
    width = 1.28 if out else 1.57
    cut = .17 if out else .43
    for sign in (-1,1):
        # Short enough for two adjacent mouths to share a corner post.
        loops = [section(.60,1.71,1.26,.22,3.25),
                 section(.23,1.88,width,cut,3.10),
                 section(.09,1.81,width,cut,3.04)]
        a.loft(B, loops, [body,trim if out else shade], cap=body)
    # The armoured hood has a sloping enamel seat for the direction light.
    span = 1.32 if out else 1.44
    profile = [(.08,2.83),(1.02,2.83),(1.02,3.32),(.69,3.32),(.08,3.04)]
    a.loft(B, [xf([(x,y,z) for y,z in profile],m) for x in (-span,span)],
           [FRAME,shade,body,body,trim if out else STEEL])
    # Rails run up into the cheeks. Three faceted steel rollers sit flush
    # with the landing. Only the exposed half of each roller is drawn.
    for s in (-1,1):
        edge = [(1.51,.69),(1.98,.69),(1.98,.75),(1.94,.93),
                (1.82,1.01),(1.61,1.01),(1.51,.93)]
        if s < 0:
            edge = [(-x,z) for x,z in reversed(edge)]
        a.loft(B,[xf([(x,y,z) for x,z in edge],m) for y in (.22,0)],
               [TEAL],cap=TEAL)
    for i in range(3):
        y = .24+i*.44
        arc = [(y+.208,.61),(y+.13,.715),(y,.74),(y-.13,.715),(y-.208,.61)]
        a.loft(B,[xf([(x,v,z) for v,z in arc],m) for x in (-1.2,1.2)],
               [[STEEL,SILVER,WHITE,STEEL,FRAME]],bottom=False,top=False)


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
        case(a,[(2.89,7.3,1.6,.2),(3.35,7.64,1.7,.23),(3.51,7.26,1.54,.2)],
             [FRAME,body],m=transform(0,-2.94))
    else:
        # A common recessed drum behind the portals keeps the two throats
        # at each corner open to one another.
        case(a,[(.6,w-3.1,d-3.1,.6),(1.09,w-3.1,d-3.1,.6),
                (1.31,w-3.5,d-3.5,.72),(2.41,w-3.5,d-3.5,.72),
                (2.62,w-3.1,d-3.1,.6),(3.05,w-3.1,d-3.1,.6)],
             [STEEL,trim,shade,trim,FRAME])
        case(a,[(2.86,w-1.34,d-1.34,.43),(3.18,w-.60,d-.60,.58),
                (3.42,w-.6,d-.6,.58),(3.62,w-1.1,d-1.1,.62)],
             [FRAME,body,body],cap=body)
    for side in range(4):
        if (is_drill and side != 0) or (name == 'core_intake' and side == 2):
            continue
        length, across = (w,d) if side%2 == 0 else (d,w)
        out = side == 0 and name in ('drill','forge','cracker','crafter')
        for x in range(2-length//2,length//2,4):
            m = transform(rz=side*pi/2) @ transform(x,-across/2)
            throat(a,m,out,paint)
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
        case(a,[(3.51,14.85,6.68,1.2),(3.83,15.34,7.19,1.3),
                (5.19,15.34,7.19,1.3),(5.58,14.28,6.65,1.3)],
             [kit.GOLD,kit.GOLD,kit.WHITE])
        case(a,[(3.88,15.44,7.3,1.3),(5.12,15.44,7.3,1.3)],
             [WHITE],role=G)
    elif name == 'generator':
        a.tint = '#FFFFFF'
        machines.turbine(a)
        # Seat the rotor between its two bearings, clear of all four feeds.
        for role,faces in a.faces.items():
            a.faces[role] = [([(x,y,z+2.28) for x,y,z in pts],c) for pts,c in faces]
        a.pivots[S] = (0,-1.43,5.70)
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
    m = transform(0,.39,3.185,rx=atan(.28/.60))
    chevron = [(-.78,.04),(0,-.30),(.78,.04),(.78,.30),(0,-.035),(-.78,.30)]
    prism(a,chevron,[(-.04,1),(.04,1)],['#FFFFFF'],m @ transform(rz=0 if out else pi),T)
    for s in (-1,1):
        prism(a,[(-.12,-.23),(.12,-.23),(.12,.23),(-.12,.23)],
              [(-.04,1),(.04,1)],['#FFFFFF'],m @ transform(s*1.03,0),T)
    return a


def shutter():
    a = Model('outfeed_shutter',120,footprint_studs=[4,4])
    for z in (.68,1.24,1.80,2.36):
        profile = [(.34,z),(.49,z),(.49,z+.56),(.34,z+.56),(.26,z+.45)]
        a.loft(B,[[(x,y,h) for y,h in profile] for x in (-1.34,1.34)],
               [FRAME,STEEL,FRAME,SILVER,STEEL])
    return a
