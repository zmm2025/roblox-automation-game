"""Compare original, replacement, upgrades and an unchanged neighbour at game scale."""
import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from castings import *
import bpy, photos
from forms6 import entries

args = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
out = ROOT/'renders'
out.mkdir(exist_ok=True)
for name in PAINT:
    if args and name not in args:
        continue
    scene = photos.Set()
    for folder in (SOURCE/'kit4',ROOT):
        for e in entries(folder):
            scene.catalog[e['id']] = folder,e
    group = []
    view = (.24,-1,.46)
    turn = transform(rz=atan(.24))
    def put(key,at,color='#FFFFFF'):
        for ob in scene.put(key,rock=color,power=.65):
            ob.matrix_world = turn @ at @ ob.matrix_world
            group.append(ob)
    w = 16 if name=='core_intake' else 12 if name=='crafter' else 8
    d = min(w,12) if w<16 else 8
    step = w+3.5
    put(name,transform(-step,rz=-.34))
    levels = 1 if name in ('cash_portal','core_intake') else 3
    for i in range(levels):
        at = transform(i*step,rz=-.34)
        put(name+'_rollers',at)
        if i:
            put(name+'_level_'+str(i+1),at)
        for j in range(4):
            if (j and name=='drill') or (j==2 and w==16):
                continue
            length,across = (w,d) if j%2==0 else (d,w)
            outfeed = j==0 and name in ('drill','forge','cracker','crafter')
            for x in range(2-length//2,length//2,4):
                place = at @ transform(rz=j*pi/2) @ transform(x,-across/2)
                put('outfeed_light' if outfeed else 'hopper_light',place,'#FFB224' if outfeed else '#3D9BFF')
    put('forge' if name!='forge' else 'drill',transform(levels*step,rz=-.34))
    bpy.context.view_layer.update()
    kit.render(out/(name+'.png'),group,view,1800 if levels==3 else 1380,500,1.10)
