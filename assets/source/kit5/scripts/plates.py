"""Blender 4.3. Render the FBXs at game scale, or pass -- stats for surface measurements."""
import sys, json, re
from pathlib import Path
from math import atan
import bpy
from mathutils import Vector, Matrix
sys.dont_write_bytecode=True
ROOT=Path(__file__).resolve().parent
SOURCE=ROOT.parents[1]
REPO=SOURCE.parents[1]
sys.path.insert(0,str(SOURCE/'kit3/scripts'))
import mesh, kit, photos
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
OUT=ROOT.parent/'renders'
VIEW=(.24,-1,.46)
yaw=atan(VIEW[0])
turn=Matrix.Rotation(yaw,4,'Z')

def catalog():
    s=photos.Set()
    for folder in [SOURCE/'kit4',SOURCE/'kit5']:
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
    if name=='beacon':
        heights=re.findall(r'heightStuds = (\d+),.*?color = "(#\w+)"',(REPO/'src/shared/content/StarBeacon.luau').read_text())
        h,tint=heights[1]
        scale=int(h)/55.5
        for key,z in [('base',0),('segment',7),('segment',23),('star',39)]:
            put('beacon_'+key,-11,0,z*scale,tint,-.41,scale)
        put('core_drill_tip',10,-2,22.4)
        put('core_column',10,-2,22.4)
        put('core_crown',10,-2,56.4)
        capsule(0,-1)
        size=1080,1872
    if name=='geode':
        for i,x in enumerate((-32,0,32)):
            put('event_stage',x,tint=kit.PINK,angle=0)
            put('giant_geode_'+str(i+1),x,z=.72,angle=-.12)
        put('core_intake',57,3)
        put('node_geode',55,-9)
        for j,gem in enumerate(('geode','gem_round','gem_emerald','gem_heart')):
            put('item_'+gem,51+2.65*j,-15)
        capsule(48,-7)
        size=2800,874
    if name=='meteors':
        put('magma_falls_m',-21,7,tint='#884B76')
        put('magma_falls_s',-15.3,6,tint='#884B76')
        put('meteor_falling',-9,5,3,'#FFD23D')
        put('node_stardust',-1.3,7)
        put('star_shards_m',6,7,tint='#695DA6')
        put('star_shards_s',12.5,6,tint='#695DA6')
        put('node_prism',18.7,11)
        put('node_emberstone',-20,-6)
        for x,k in zip((-13.7,-8.25,-.35),'sml'):
            put('meteor_'+k,x,-6,0,'#FFD23D')
        capsule(5.7,-6)
        put('node_sunstone',11.5,-6)
        put('node_sunstone',21,-6)
        put('hyper_vein_fx',21,-6,0,'#FFD23D')
        size=2240,1000
    bpy.context.view_layer.update()
    # Blender's orthographic span follows the longer image axis.
    margin=1.10*max(1,size[1]/size[0])
    kit.render(OUT/('plate_'+name+'.png'),objects,VIEW,*size,margin)
    print('Rendered',name,flush=True)

def stats():
    s=catalog()
    for name in s.catalog:
        if not name.startswith(('beacon_','meteor_','giant_','hyper_','event_','core_','node_','item_gem','item_geode',
                                'star_shards_m','magma_falls_m','drill','generator','forge','cracker','crafter','belt_straight')):continue
        obs=s.put(name)
        area={o.name.split()[1]:sum(t.area for t in o.data.polygons) for o in obs}
        print(name,round(100*area.get('Glow',0)/sum(area.values()),2),'% glow',flush=True)
if 'stats' in args:stats()
else:
    for key in ('beacon','geode','meteors'):
        if not args or key in args:plate(key)


