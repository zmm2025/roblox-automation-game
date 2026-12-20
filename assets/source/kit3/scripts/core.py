"""Deepbelt Core. Dimensions and pivots use Blender studs (+Z up, -Y front)."""
from math import cos, sin, tau, pi
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
# The mouth is cut out of the intake before this one, so the belts still meet it.
FIRST_INTAKE = ROOT / "scripts/core_intake_v1.fbx"
import mesh
from mesh import Model, ring, FRAME, WHITE, GOLD, CYAN, PINK
import bpy
from mathutils import Vector

STEEL = "#596686"
SHADOW = "#283653"
SILVER = "#B6CBE0"
HONEY = "#E78A19"
CREAM = "#FFE7A1"
LAMP = "#FFFFFF"
AXLE_Y = 3.1
FOOT = [16, 8]
JOIN = (5.8, 3.35)


def oval(z, rx, ry, y=0):
    return ring(12, rx, z, y=y, aspect=ry / rx)


def casting(model, levels, paints, **kwargs):
    model.loft("Body", [oval(*level) for level in levels], paints, **kwargs)


def wheel(model, role, levels, paints, n=12, **kwargs):
    model.loft(role, [ring(n, r, z, y=AXLE_Y) for z, r in levels], paints, **kwargs)


def radial(a, radius, tangent, z, y=AXLE_Y):
    return (radius*cos(a) - tangent*sin(a), y+radius*sin(a) + tangent*cos(a), z)


def shoe(model, role, a, levels, paints, y=AXLE_Y):
    # Flat inner heel and a chamfer down each of the two outside corners.
    loops = []
    for z, inner, outer, halfwidth, sweep in levels:
        shape = [(inner, -halfwidth), (outer-.42, -halfwidth),
                 (outer, -.71*halfwidth), (outer, .71*halfwidth),
                 (outer-.42, halfwidth), (inner, halfwidth)]
        loops.append([radial(a, r, t+sweep, z, y) for r, t in shape])
    model.loft(role, loops, paints)


def bolt(model, a, z, r, radius=.56, y=AXLE_Y):
    # Hex head on a radial face. Its black washer is the lower bevel.
    def loop(reach, size):
        return [radial(a, reach, size*cos(i*tau/6), z+size*sin(i*tau/6), y) for i in range(6)]
    model.loft("Body", [loop(r, radius), loop(r+.23, radius*.83)],
               [STEEL], cap=WHITE, bottom=False)


def plate(model, role, angle, levels, paints):
    loops = [[radial(angle, r, t+sweep, z)
              for r,t in [(inner,-w),(outer,-w),(outer,w),(inner,w)]]
             for z,inner,outer,w,sweep in levels]
    model.loft(role, loops, paints)


def column():
    m = Model("core_column", 700, CYAN, footprint_studs=FOOT, stack_height_studs=34,
              tile_studs=[0, 0, 34], intake_join_z_studs=14, floor_pitch_studs=48)
    # Both ends have identical vertical faces, facet normals and paint.
    casting(m, [(0,*JOIN), (.6,*JOIN), (2.3,6.4,4.25,1), (3.3,6.4,4.25,1),
                (4.1,4.75,4.55,2.6), (6,4.45,4.45,AXLE_Y)],
            [STEEL, WHITE, GOLD, SHADOW, STEEL], top=False)
    # Bearing under the rotary hammer and the recessed energy jacket above it.
    wheel(m, "Body", [(5.9,4.4),(6.17,4.4)], [SILVER], n=8, bottom=False, top=False)
    wheel(m, "Body", [(14.73,4.6),(15.35,4.95),(16.1,4.52)],
          [SHADOW, STEEL], n=8, bottom=False, top=False)
    wheel(m, "Glow", [(16,4.35),(17.2,4.52),(27.8,4.52),(28.65,4.18)],
          [LAMP]*3, n=8, bottom=False, top=False)
    # Two broad downstrokes across the energy windows show the feed direction
    # on the plot side and the shaft side. Follow the two flats of the octagon.
    for a in (-pi/2,pi/2):
        for left,right in ((-2.12,0),(0,2.12)):
            def mark(t,z):
                return radial(a,4.56-abs(t)*.414214,t,z+.62*abs(t))
            for low,high,color in [(21.7,22.27,SHADOW),(22.27,22.88,WHITE)]:
                m.face("Body",[mark(left,low),mark(right,low),mark(right,high),mark(left,high)],color)
    # Four broad hydraulic jaws frame the luminous jacket. The fork tips
    # splay away from the axial sleeve, leaving a visible dark gap.
    for i in range(4):
        a = -pi/4 + i*pi/2
        plate(m, "Body", a, [(15.5,3.8,5.20,.82,0),
              (19.5,4.65,6.06,1.45,0),(26.3,4.65,6.06,1.45,0),
              (28.55,3.7,5.80,1.72,0)],
             [WHITE,[HONEY,GOLD,CREAM,SHADOW], WHITE])
        bolt(m, a, 25.05, 6.04, .55)
    casting(m, [(28,5.45,5.45,AXLE_Y),(28.85,6.48,6.48,AXLE_Y),
                (30.6,6.48,6.48,AXLE_Y),(31.5,6.08,5.52,2.2),
                (33.4,*JOIN),(34,*JOIN)], [SHADOW,GOLD,WHITE,STEEL,STEEL],bottom=False)
    m.pivots["Spin"] = (0,AXLE_Y,11)
    wheel(m, "Spin", [(6.2,4.70),(7.45,5.65),(8.6,5.65),(13.5,5.52),
                       (14.7,4.78)], [GOLD, WHITE, SHADOW, SILVER], n=8)
    # Each hammer has a raked leading edge; the gold faces travel past the white bearing.
    for i in range(6):
        plate(m, "Spin", i*tau/6, [(8.55,5.05,6.76,1.44,-.5),
            (12.68,5.0,6.76,1.44,.5)], [[HONEY,GOLD,CREAM,SHADOW]])
    return m


def intake():
    m = Model("core_intake", 3000, PINK, footprint_studs=FOOT, intake_join_z_studs=14,
              intake_rim_height_studs=14, front_edge_entry_positions_studs=[[0,-4,.74]],
              front_edge_cell_centres_x_studs=[-6,-2,2,6],
              sale_effect_target_studs=[0,-4,3.2],
              throat_width_at_deck_studs=4.05, throat_width_above_deck_studs=4.34)
    # Reuse the first intake's boolean-cut mouth and its rose inset, including their
    # face paint. Only discard the old spindle and the stepped bearing beneath it.
    bpy.ops.import_scene.fbx(filepath=str(FIRST_INTAKE))
    for ob in bpy.context.selected_objects:
        if ob.name not in ("Body","Glow"):
            continue
        colors = ob.data.color_attributes.active_color
        for face in ob.data.polygons:
            pts = [ob.matrix_world @ ob.data.vertices[i].co for i in face.vertices]
            if ob.name == "Body" and min(p.z for p in pts) >= 5.489 and max(p.xy.length for p in pts) <= 3.66:
                continue
            rgb = colors.data[face.loop_start].color_srgb
            color = "#" + "".join(f"{round(v*255):02X}" for v in rgb[:3])
            m.face(ob.name, pts, color)
    mesh.reset()
    coupling(m)
    return m


def coupling(m):
    casting(m, [(5.48,5.35,2.73), (6.45,6.28,3.15), (7.45,6.28,3.15),
                (8.25,5.48,2.85), (10.4,5.48,2.85), (11.7,6.32,3.62),
                (12.55,6.32,3.62),(13.4,*JOIN),(14,*JOIN)],
            [WHITE,GOLD,SHADOW,STEEL,WHITE,GOLD,STEEL,STEEL])
    for side in (-1,1):
        a = 0 if side == 1 else pi
        shoe(m,"Body",a,[(6,4.2,5.83,1.1,0),(7.45,4.5,6.57,1.04,0),
            (10.75,4.2,6.45,.85,0),(11.85,4.3,5.85,.74,0)],
            [WHITE,[SHADOW,HONEY,GOLD,CREAM,HONEY,SHADOW],WHITE],y=0)
        bolt(m,a,9.55,6.48,.58,y=0)
    # Set a cyan enamel chevron into the front of the coupling.
    for y, scale, col in [(-2.89,1.0,GOLD),(-2.95,.78,CYAN)]:
        outline = [(-1.95,.9),(0,.25),(1.95,.9),(1.95,.06),(0,-.72),(-1.95,.06)]
        loop = [(x*scale,y,9.22+z*scale) for x,z in reversed(outline)]
        m.face("Body",loop,col)


def tip():
    m = Model("core_drill_tip",700,"#FF742A",footprint_studs=FOOT)
    casting(m,[(-5.7,5.12,5.12,AXLE_Y),(-4.85,6.12,6.12,AXLE_Y),
        (-3.65,6.12,6.12,AXLE_Y),(-2.9,5.70,5.70,AXLE_Y),
        (-1.15,6.1,3.5,.25),(-.65,*JOIN),(0,*JOIN)],
        [SHADOW,GOLD,WHITE,STEEL,GOLD,STEEL])
    wheel(m,"Glow",[(-6.4,5.12),(-6.15,5.58),(-5.65,5.58),(-5.42,5.15)], [LAMP]*3)
    m.pivots["Spin"]=(0,AXLE_Y,-6.6)
    levels=[(-22.4,.0),(-20.8,1.55),(-18.5,2.8),(-15.75,4.0),
            (-12.9,5.25),(-10,6.12),(-7.9,6.45),(-6.65,5.72),(-6.46,4.98)]
    rows = []
    for z,r in levels:
        t=(z+22.4)/15.94
        rows.append([radial(t*tau*.73 + i*tau/18, r*(1,.99,.76,.60,.60,.82)[i%6],0,z)
                     for i in range(18)] if r else [(0,AXLE_Y,z)])
    m.loft("Spin",rows,[[CREAM,GOLD,HONEY,SHADOW,STEEL,WHITE]]*(len(rows)-1),cap=STEEL)
    # Replaceable carbide teeth run along the ridges of the three flights.
    for k in range(3):
        for z,r in [(-10,6.12),(-12.9,5.25),(-15.75,4.0),(-18.5,2.8)]:
            a=k*tau/3+(z+22.4)/15.94*tau*.73+.10
            w=.7*r/6+.15
            m.loft("Spin",[[radial(a,r+.55,0,z-.96)],
                [radial(a,r-.9,-w,z+.14),radial(a,r+.34,-w,z+.14),
                 radial(a,r+.52,w*.58,z+.14),radial(a,r-.85,w,z+.14)]],
                [[HONEY,WHITE,CREAM,STEEL]],cap=SILVER)
    return m


def crown():
    m=Model("core_crown",800,PINK,footprint_studs=FOOT)
    casting(m,[(0,*JOIN),(.65,*JOIN),(1.65,6.26,4.14,.75),
        (2.45,6.26,4.14,.75),(3.75,5.12,5.12,AXLE_Y),
        (4.45,6.34,6.34,AXLE_Y),(5.88,6.34,6.34,AXLE_Y),
        (6.65,5.6,5.6,AXLE_Y)], [STEEL,WHITE,GOLD,STEEL,WHITE,GOLD,SHADOW])
    # Four stepped crown points surround an exposed rotating cut sunstone.
    for i in range(4):
        a=-pi/4+i*tau/4
        shoe(m,"Body",a,[(4.9,4.22,5.53,1.55,0),(6.2,4.45,6.16,2.03,0),
            (8.1,4.99,7.04,1.86,0),(9.0,5.55,7.37,1.56,0),
            (13.1,6.55,7.55,.69,0),(14.4,7.03,7.53,.27,0)],
            [HONEY,WHITE,[HONEY,GOLD,CREAM,GOLD,HONEY,SHADOW],GOLD,CREAM])
        bolt(m,a,8.6,7.24,.49)
    wheel(m,"Body",[(6.42,2.8),(7.22,3.38),(7.65,3.38),(8.16,2.48)],
          [STEEL,CYAN,GOLD],n=8)
    wheel(m,"Glow",[(7.86,1.85),(8.35,1.6),(9.12,.64)], [LAMP,LAMP],n=8)
    m.pivots["Spin"]=(0,AXLE_Y,13.7)
    rows=[ring(8,r,z,y=AXLE_Y,angle=phase) for z,r,phase in
          [(9.36,0,0),(12.4,3.5,.08),(14.75,4.32,.08),(16.2,3.67,.36),(18.5,0,0)]]
    m.loft("Spin",rows,[["#A22981","#CD3689","#F64B9E","#DB397C"],
            ["#EB418D","#FF64B3","#E9469C","#FF8AC5"],
            ["#FF94C8","#FFE1D5","#F6579A","#FFB3C9"],
            ["#FF9FCB","#FFD1CE","#FF78B8","#FFF2DF"]])
    return m
