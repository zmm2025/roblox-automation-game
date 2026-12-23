"""Render the node and object sprites with the kit 4 product rig."""
import sys
from pathlib import Path

sys.dont_write_bytecode = True
source = Path(__file__).resolve().parents[1] / "source"
sys.path.insert(0, str(source / "kit4/scripts"))
from forms6 import (Model, entries, transform, box, prism, lathe, tube, kit,
                    GOLD, PALE, WHITE, MAG, BLUE, F, TEAL, FIRE, DECK)
from review import Stage, setup_model, reset, photos

out = Path(sys.argv[sys.argv.index("--") + 1])
out.mkdir(parents=True, exist_ok=True)
nodes = ["sunstone", "mint_caps", "crystal_hollow", "prism", "emberstone", "storm_vein", "stardust"]
palettes = photos.palettes()
for node, layer in zip(nodes, [1, 2, 2, 3, 4, 5, 6]):
    stage = Stage()
    world = source / "world"
    for entry in entries(world):
        stage.catalog[entry["id"]] = world, entry
    name = "node_" + node
    objects = stage.put(name, rock=palettes[layer-1]["rock"])
    kit.render(out / (name + ".png"), objects, (-.48, -1, 1.05), 512, 512, 1.32, transparent=True)


def prop(name):
    reset()
    model = Model(name, 3000)
    face = transform(rx=.61)
    amber = "#E78A19"
    sky = "#35CFFF"

    def slab(x, y, z, w, h, depth, color, top, angle=0, bevel=.09):
        box(model, w, h, depth, bevel, color, face @ transform(x, y, z, rz=angle), cap=top)

    def relief(points, z, color, top):
        prism(model, points, [(0,.96), (.09,1), (.19,.94)], [color,top], face @ transform(z=z), cap=top)

    def disk(x, y, z, radius, color, top, sides=16):
        lathe(model, [(0,radius*.93), (.05,radius), (.18,radius), (.24,radius*.92)],
              [F,color,top], face @ transform(x,y,z), n=sides, cap=top)

    if name == "coin":
        disk(0,0,0,1,amber,GOLD)
        tube(model,.91,.74,.23,.09,PALE,face,n=16)
        relief([(-.48,0),(0,.62),(.48,0),(0,-.62)],.24,amber,PALE)
    elif name == "clock":
        disk(0,0,0,1,BLUE,sky)
        disk(0,0,.09,.82,DECK,WHITE)
        slab(0,.26,.33,.19,.72,.1,F,F)
        slab(.21,-.12,.33,.63,.2,.1,F,F,-.52)
        disk(0,0,.31,.17,amber,FIRE)
    elif name == "codex":
        slab(0,0,0,1.62,1.96,.20,DECK,BLUE)
        slab(.03,0,.17,1.48,1.8,.31,PALE,WHITE)
        slab(0,0,.47,1.62,1.96,.18,BLUE,sky)
        slab(-.66,0,.04,.34,1.99,.66,DECK,"#5634B2")
        slab(.35,-.86,.32,.28,.69,.1,FIRE,MAG)
        relief([(-.38,.05),(.13,.7),(.65,.05),(.13,-.6)],.65,amber,GOLD)
        disk(.13,.05,.76,.28,BLUE,TEAL,4)
    elif name == "backpack":
        slab(0,.83,0,.8,.57,.23,F,DECK)
        slab(0,.83,.21,.42,.25,.05,TEAL,TEAL)
        slab(0,-.14,0,2.08,1.12,.45,BLUE,TEAL,bevel=.17)
        slab(0,0,.04,1.67,1.91,.62,"#C43C28","#FF8521",bevel=.25)
        slab(0,.48,.6,1.44,.63,.18,FIRE,GOLD)
        slab(0,.27,.78,.35,.46,.09,F,DECK)
        slab(0,-.48,.62,1.31,.74,.33,BLUE,TEAL,bevel=.16)
        slab(0,-.31,.95,1.04,.11,.04,F,F)
    elif name == "crown":
        relief([(-1,.65),(-.44,.03),(0,.98),(.44,.03),(1,.65),(.76,-.66),(-.76,-.66)],0,amber,GOLD)
        slab(0,-.58,.14,1.63,.29,.17,amber,PALE)
        disk(0,-.13,.18,.31,"#8B2153",MAG,4)
    elif name == "broom":
        face = face @ transform(rz=-.72)
        slab(0,.59,0,.26,1.98,.27,"#7E3621","#FF9F40")
        relief([(-.44,-.22),(.44,-.22),(.89,-1.37),(-.89,-1.37)],0,amber,GOLD)
        for x in (-.32,0,.32):
            slab(x,-1.11,.19,.09,.54,.04,amber,amber,x*.61)
        slab(0,-.34,.09,1.13,.39,.28,BLUE,TEAL)
    elif name == "meteor":
        face = face @ transform(rz=-.77)
        relief([(-.83,-.51),(-.93,.98),(-.51,.52),(0,1.85),(.46,.48),(.89,1.13),(.86,-.54)],0,"#CE2238",FIRE)
        relief([(-.62,-.55),(0,1.11),(.62,-.55)],.2,amber,GOLD)
        disk(0,-.53,.15,.9,FIRE,GOLD,10)
        disk(0,-.53,.33,.72,"#891D41","#492F60",9)
        disk(-.23,-.33,.56,.24,DECK,F,6)
        disk(.27,-.69,.56,.16,DECK,F,6)
    kit.render(out / (name + ".png"), setup_model(model), (-.33,-1,.90), 512,512,1.32,transparent=True)


for name in ("coin", "clock", "codex", "backpack", "crown", "broom", "meteor"):
    prop(name)
