"""Blender 4.3. Export the common stand and three badges, then render the kit comparison."""
import json
import sys
from math import atan, pi
from pathlib import Path

import bpy
from mathutils import Matrix

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT.parent / "kit3/scripts"))
import kit
import mesh
import photos

FRAME, DECK, STEEL, SILVER = kit.FRAME, kit.BELT, "#596686", "#B6CBE0"
GOLD, AMBER, PALE = kit.GOLD, "#E78A19", kit.PALE
DARK = "#17122F"


def plate(a, x, z, width, height, back, front, cut, edge, color, role="Body"):
    # Sections in the XZ plane, progressing towards the viewer.
    def section(depth, inset):
        return [(x+u, -depth, z+v) for u, v in kit.rounded(
            width-2*inset, height-2*inset, cut-inset, 1)]
    b = min(cut*.6, (front-back)*.5)
    a.loft(role, [section(back, 0), section(front-b, 0), section(front, b)],
           [edge, color], cap=color)


def stand(a):
    plate(a, 0, 5.85, 8.6, 10.64, -.56, .51, .54, FRAME, STEEL)
    plate(a, 0, 5.85, 7.84, 10.42, .49, .63, .31, FRAME, FRAME)
    plate(a, 0, 4.96, 7.38, 8.28, .60, .73, .16, DECK, STEEL)
    plate(a, 0, 4.96, 7.12, 8.12, .70, .78, .09, FRAME, DARK)
    plate(a, 0, 9.96, 7.42, 1.76, .57, .74, .21, "#797979", "#FFFFFF", "Tint")
    plate(a, 0, 9.96, 6.96, 1.50, .71, .78, .12, FRAME, "#494477")
    for side in (-1, 1):
        x = side*4.16
        plate(a, x, 5.68, 1.12, 9.9, -.83, .79, .25, "#929292", "#FFFFFF", "Tint")
        plate(a, x, 5.35, .46, 7.64, .78, .86, .16, FRAME, DECK)
        plate(a, x, 5.35, .23, 6.44, .84, .89, .09, kit.WHITE, kit.WHITE, "Glow")
        for z in (1.42, 9.52):
            plate(a, x, z, 1.19, .86, -.91, .96, .19, FRAME, STEEL)
            a.loft("Body", [[(x+u, -d, z+v) for u,v in kit.circle(6,r)]
                            for d,r in [(.95,.29),(1.01,.29),(1.07,.21)]], [FRAME, AMBER], cap=GOLD)
        for z in (2.2, 8.48):
            plate(a, x, z, 1.16, .27, -.86, .94, .08, FRAME, STEEL)
        plate(a, x, 10.64, 1.38, 1.26, -1, 1, .26, FRAME, DECK)
        plate(a, x, 10.65, .92,.49,.99,1.06,.15,FRAME,kit.WHITE,"Glow")
    plate(a, 0, .44, 9.74,.88,-1.51,1.51,.29,FRAME,STEEL)
    plate(a, 0, .61, 9.42,.51,-1.54,1.54,.18,"#888888","#FFFFFF","Tint")
    for side in (-1,1):
        plate(a, side*3.86, .48, 1.92,.96,-1.63,1.63,.26,FRAME,DECK)
        plate(a, side*3.86, .49, 1.35,.32,1.61,1.71,.11,AMBER,GOLD)
    plate(a, 0, 11.18, 7.65,.79,-.88,.93,.19,"#929292","#FFFFFF","Tint")
    plate(a, 0, 11.55, 5.36,.51,-.95,1,.19,FRAME,DECK)


def relief(a, points, layers, paints, cap, role="Body"):
    a.loft(role, [[(x*s, -depth, z*s) for x,z in points] for depth,s in layers], paints, cap=cap)


def arrow(a):
    outline = [(0,-1.35),(1.8,.18),(1.8,.48),(.74,.48),(.74,1.4),
               (-.74,1.4),(-.74,.48),(-1.8,.48),(-1.8,.18)]
    relief(a, outline, [(-.48,1),(.42,1),(.56,.9),(.63,.77)],
           ["#086784",kit.TEAL,"#8FFFF3"],kit.TEAL)
    relief(a, [(0,-.72),(1,.14),(.54,.14),(0,-.25),(-.54,.14),(-1,.14)],
           [(.62,1),(.69,1)],["#0A919A"],kit.WHITE)


def coins(a):
    for i in range(4):
        z = -1.2+i*.48
        x = -.59 + (i%2)*.13
        a.loft("Body", [mesh.ring(16,r,z+h,x,.15,.68) for h,r in
                         [(0,1.03),(.09,1.18),(.39,1.18),(.48,1.02)]],
               ["#B25915",GOLD,PALE], cap=GOLD)
    face = kit.circle(16,1)
    relief(a, [(x+.75,z) for x,z in face], [(-.17,1),(.87,1)], [AMBER], GOLD)
    for depth,r,color in [(.87,1.12,AMBER),(.98,1.02,PALE),(1,.83,GOLD)]:
        a.loft("Body", [[(.75+x,-d,z) for x,z in kit.circle(16,rad)]
                        for d,rad in [(depth-.16,r),(depth,r)]], [color], cap=color)
    relief(a, [(.92,-.67),(1.27,.13),(.58,.67),(.23,-.13)], [(.99,1),(1.09,1)], [AMBER], PALE)


def gem(a):
    a.loft("Body", [[(0,0,-1.36)],mesh.ring(8,1.78,.38,aspect=.56,angle=pi/8),
                    mesh.ring(8,1.06,1.2,aspect=.58,angle=pi/8)],
           [["#8F23DA","#D22BE7","#FF50CD","#A52BF1"],["#FF8DEE","#FA4FC7","#FFCBFD"]],cap="#FFE0FF")
    sparkle = [(0,-.8),(.16,-.19),(.65,0),(.16,.19),(0,.8),(-.16,.19),(-.65,0),(-.16,-.19)]
    relief(a, [(x+1.34,z+.94) for x,z in sparkle], [(.32,1),(.73,1)], ["#FFAF1F"],"#FFFA65","Glow")


assets = []
mesh.ROOT = ROOT
(ROOT/"export").mkdir(exist_ok=True)
(ROOT/"renders").mkdir(exist_ok=True)
for name, build in [("board",stand),("arrow",arrow),("coins",coins),("gem",gem)]:
    kit.reset()
    model = mesh.Model(name, 2500, "#FFFFFF")
    build(model)
    if name != "board":
        bottom = min(z for faces in model.faces.values() for points,_ in faces for _,_,z in points)
        for role, faces in model.faces.items():
            model.faces[role] = [([(x*1.83, y*1.14, (z-bottom)*1.7-2.3) for x,y,z in points], paint)
                                 for points,paint in faces]
    entry = mesh.export(model.finish())
    del entry["files"]["glb"], entry["preview"]
    assets.append(entry)
(ROOT/"manifest.json").write_text(json.dumps({"assets":assets}, indent=2)+"\n")

scene = photos.Set()
for entry in assets:
    scene.catalog[entry["id"]] = ROOT, entry
objects = []
view = (.24,-1,.46)
turn = Matrix.Rotation(atan(view[0]),4,"Z")
for x, key, color in [(-22,"drill",None),(-11,"arrow",kit.TEAL),(0,"coins",GOLD),
                      (11,"gem","#FA4FC7"),(22,"forge",None)]:
    for part,z in ([("board",0),(key,14)] if color else [(key,0)]):
        for obj in scene.put(part,(x,0,z),-.22,rock=color or kit.WHITE,glow=color if part=="board" else None,power=.65):
            obj.matrix_world = turn @ obj.matrix_world
            objects.append(obj)
bpy.context.view_layer.update()
kit.render(ROOT/"renders/style.png",objects,view,2200,900,1.1)
