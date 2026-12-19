"""Blender 4.3. Renders each of the kit's models beside its nearest relatives in the other kits, at game scale.

Pass the names of the plates to render after --, or none for all of them. They go in ../renders, which isn't tracked.
"""
import sys, json
from pathlib import Path
from math import atan
import bpy
from mathutils import Vector, Matrix
sys.dont_write_bytecode=True
ROOT=Path(__file__).resolve().parent
SOURCE=ROOT.parents[1]
sys.path.insert(0,str(SOURCE/'kit3/scripts'))
import mesh, kit, photos
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
OUT=ROOT.parent/'renders'
VIEW=(.24,-1,.46)
turn=Matrix.Rotation(atan(VIEW[0]),4,'Z')
ROCK=[p['rock'] for p in photos.palettes()]

def catalog():
    s=photos.Set()
    for folder in [SOURCE/'kit4',SOURCE/'kit5',SOURCE/'kit6']:
        for e in json.loads((folder/'manifest.json').read_text())['assets']:
            s.catalog[e['id']]=(folder,e)
    return s

def plate(name):
    s=catalog()
    objects=[]
    def put(key,x,y=0,z=0,tint='#FFFFFF',angle=-.22,scale=1):
        for ob in s.put(key,rock=tint,power=.65):
            ob.matrix_world=turn@Matrix.Translation((x,y,z))@Matrix.Rotation(angle,4,'Z')@Matrix.Scale(scale,4)@ob.matrix_world
            objects.append(ob)
    def capsule(x,y=0):
        a=mesh.Model('5 studs',300)
        a.drum('Body',[(0,.03),(.17,.53),(.5,.80),(.86,.84),(4.14,.84),(4.5,.8),(4.83,.53),(5,.03)],
               [kit.WHITE]*3+[kit.GOLD]+[kit.WHITE]*3,n=12)
        ob=a.finish().objects['Body']
        ob.location=turn@Vector((x,y,0))
        ob.data.materials[0]=photos.paint('Body')
        objects.append(ob)
    if name=='mine':
        put('sunstone_cluster_m',-17,2)
        put('drill',-8,-3)
        put('mine_frame',4,2,angle=0)
        put('shaft_lantern',4,.6,12.4,angle=0)
        put('forge',17,-3)
        put('shaft_lantern',25,2,9)
        capsule(11,-5)
        size=2000,1000
    if name=='grove':
        put('glowcap_m',-16,0)
        put('glowcap_shelf',-7,3,8)
        put('stalactites',0,2,21,ROCK[1])
        put('hanging_vines',11,2,21,ROCK[1],angle=0)
        put('glowcap_l',27,3)
        put('node_glowspore',10,-7)
        capsule(2,-6)
        size=2000,1200
    if name=='furnace':
        put('magma_falls_m',-18,2,tint=ROCK[3])
        put('boulder_c',-8,-3,tint=ROCK[3])
        put('basalt_columns',5,2,tint=ROCK[3],angle=0)
        put('magma_falls_l',21,3,tint=ROCK[3])
        put('node_emberstone',9,-8)
        capsule(-1,-7)
        size=2000,1100
    if name=='vault':
        put('rock_pillar',-22,4,tint=ROCK[4])
        put('storm_rod_m',-13,0,tint=ROCK[4])
        put('vault_rib',-2,6,tint=ROCK[4],angle=0)
        put('storm_cloud',12,-2,42,ROCK[4],angle=0)
        put('storm_bolt',12,-2,36.6,angle=0)
        put('storm_rod_l',14,3,tint=ROCK[4])
        put('generator',27,-3)
        capsule(6,-6)
        size=1800,1500
    if name=='star':
        put('star_shards_m',-17,0,tint=ROCK[5])
        put('node_stardust',-8,-5)
        put('star_shards_l',5,2,tint=ROCK[5])
        put('star_ring',5,2,11,angle=0)
        put('star_ring',20,-3,0,angle=0)
        put('beacon_star',30,4,tint='#FFD23D')
        capsule(-3,-6)
        size=2000,1100
    bpy.context.view_layer.update()
    margin=1.10*max(1,size[1]/size[0])
    kit.render(OUT/('plate_'+name+'.png'),objects,VIEW,*size,margin)
    print('Rendered',name,flush=True)

for key in ('mine','grove','furnace','vault','star'):
    if not args or key in args:plate(key)
