"""Render the exported props beside the original kits at game scale."""
import sys, json
from pathlib import Path
from math import atan
sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parent/'kit3/scripts'))
import bpy, photos, kit, mesh
from mathutils import Matrix
view = (.24,-1,.46)
turn = Matrix.Rotation(atan(view[0]),4,'Z')
out = ROOT/'renders'
out.mkdir(exist_ok=True)
for name in ['grove','lava','guide','track']:
    s = photos.Set()
    objects = []
    for folder in [ROOT.parent/'kit4',ROOT]:
        for e in json.loads((folder/'manifest.json').read_text())['assets']:
            s.catalog[e['id']] = (folder,e)
    def put(key,x,y=0,z=0,angle=-.22,rock='#FFFFFF'):
        for ob in s.put(key,(x,y,z),angle,rock,power=.65):
            ob.matrix_world = turn @ ob.matrix_world
            objects.append(ob)
    def scale(x,y):
        a = mesh.Model('5 studs',300)
        a.drum('Body',[(0,.03),(.17,.53),(.5,.80),(.86,.84),(4.14,.84),(4.5,.8),(4.83,.53),(5,.03)],
               [kit.WHITE]*3+[kit.GOLD]+[kit.WHITE]*3,n=12)
        ob = a.finish().objects['Body']
        ob.matrix_world = turn @ Matrix.Translation((x,y,0))
        ob.data.materials[0] = photos.paint('Body')
        objects.append(ob)
    if name=='grove':
        put('node_mint_caps',-5)
        put('node_crystal_hollow',4)
        put('item_glowspore_ore',-5,-5)
        put('item_geode',4,-5)
        put('moss_bank',-13,0,rock='#3BB698')
        put('moss_glowcaps',-13,0,.34)
        put('glowcap_s',-11,3)
        scale(10,0)
    if name=='lava':
        put('basalt_crust',-5,0,rock='#A06379')
        put('basalt_crust',3,0,angle=1.3,rock='#BB6879')
        put('node_emberstone',11,2)
        put('boulder_c',-12,1,rock='#884B76')
        scale(0,6)
    if name=='guide':
        put('guide_pointer',-6,0,angle=0)
        put('guide_pointer',0,0,angle=.77)
        put('node_sunstone',7,0)
        put('item_sunstone_ore',7,-5)
        scale(-10,0)
    if name=='track':
        put('title_conveyor',0,-3,angle=0)
        for i in range(-8,9):
            put('title_cleat',i*1.78,-3,.88,angle=0)
        put('belt_straight',-5,3,angle=1.57)
        put('belt_corner',-.98,3)
        put('item_sunstone_ore',-5,3,1)
        scale(6,3)
    bpy.context.view_layer.update()
    kit.render(out/(name+'.png'),objects,view,1440,580,1.10)
