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
    for z, h, paint in [(4.96, 8, DARK), (9.96, 1.44, "#282047")]:
        plate(a, 0, z, 7.38, h+.32, .60, .73, .16, DECK, STEEL)
        plate(a, 0, z, 7.12, h+.12, .70, .78, .09, FRAME, paint)
    for side in (-1, 1):
        x = side*4.04
        plate(a, x, 5.68, .7, 9.9, -.66, .7, .24, FRAME, DECK)
        plate(a, x, 5.35, .34, 7.64, .69, .78, .14, FRAME, "#FFFFFF", "Tint")
        plate(a, x, 5.35, .14, 6.44, .77, .8, .06, kit.WHITE, kit.WHITE, "Glow")
        for z in (1.22, 9.52):
            plate(a, x, z, .92, .74, -.76, .87, .19, AMBER, GOLD)
            a.loft("Body", [[(x+u, -d, z+v) for u,v in kit.circle(6,r)]
                            for d,r in [(.86,.21),(.92,.21),(.97,.15)]], [FRAME, STEEL], cap=SILVER)
        for z in (2.2, 8.48):
            plate(a, x, z, .74, .25, -.71, .85, .08, FRAME, STEEL)
        for z, h, w, d, edge, top in [(.32,.64,2.04,1.32,FRAME,STEEL),
                                      (.73,.36,1.68,1.08,AMBER,GOLD),
                                      (10.64,1.1,1.24,.92,FRAME,STEEL)]:
            plate(a, side*(3.56 if z<1 else 3.94), z, w,h,-d,d,min(.24,h*.42),edge,top)
        plate(a, side*3.94, 10.65, .7,.38,.9,.97,.12,FRAME,kit.WHITE,"Glow")
    plate(a, 0, .48, 6.54,.64,-.72,.86,.2,FRAME,DECK)
    plate(a, 0, .53, 4.62,.22,.84,.9,.09,AMBER,GOLD)
    plate(a, 0, 11.04, 7.55,.4,-.68,.8,.14,AMBER,GOLD)
    plate(a, 0, 11.26, 3.8,.5,-.74,.82,.22,FRAME,DECK)


def relief(a, points, layers, paints, cap):
    a.loft("Body", [[(x*s, -depth, z*s) for x,z in points] for depth,s in layers], paints, cap=cap)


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
    for depth,r,color in [(.87,1.12,AMBER),(.98,1.04,PALE),(1,.88,GOLD)]:
        a.loft("Body", [[(.75+x,-d,z) for x,z in kit.circle(16,rad)]
                        for d,rad in [(depth-.16,r),(depth,r)]], [color], cap=color)
    relief(a, [(.75,-.68),(1.28,0),(.75,.68),(.22,0)], [(.99,1),(1.09,1)], [AMBER], PALE)


def gem(a):
    a.loft("Body", [[(0,0,-1.36)],mesh.ring(8,1.78,.38,aspect=.56,angle=pi/8),
                    mesh.ring(8,1.06,1.2,aspect=.58,angle=pi/8)],
           [["#8F23DA","#D22BE7","#FF50CD","#A52BF1"],["#FF8DEE","#FA4FC7","#FFCBFD"]],cap="#FFE0FF")
    sparkle = [(0,-.8),(.16,-.19),(.65,0),(.16,.19),(0,.8),(-.16,.19),(-.65,0),(-.16,-.19)]
    relief(a, [(x+1.34,z+.94) for x,z in sparkle], [(.4,1),(.63,1)], ["#FF8DEE"],kit.WHITE)


assets = []
mesh.ROOT = ROOT
(ROOT/"export").mkdir(exist_ok=True)
(ROOT/"renders").mkdir(exist_ok=True)
for name, build in [("board",stand),("arrow",arrow),("coins",coins),("gem",gem)]:
    kit.reset()
    model = mesh.Model(name, 2500, "#FFFFFF")
    build(model)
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
for x, key, color in [(-20,"drill",None),(-10,"arrow",kit.TEAL),(0,"coins",GOLD),
                      (10,"gem","#FA4FC7"),(20,"forge",None)]:
    for part,z in ([("board",0),(key,12.7)] if color else [(key,0)]):
        for obj in scene.put(part,(x,0,z),-.22,rock=color or kit.WHITE,glow=color,power=.65):
            obj.matrix_world = turn @ obj.matrix_world
            objects.append(obj)
bpy.context.view_layer.update()
kit.render(ROOT/"renders/style.png",objects,view,2200,900,1.1)
