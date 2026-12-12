"""Render the imported FBXs. Pass draft after -- for a quick inspection."""
from pathlib import Path
from math import pi, atan2
import json
import sys
import re
import random
import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(REPO / "assets/source/kit3/scripts"))
from mesh import Model, linear
import photos

args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
draft='draft' in args
tiers=[(int(h),col) for h,col in re.findall(r'heightStuds = (\d+),.*?color = "(#\w+)"',
        (REPO/'src/shared/content/StarBeacon.luau').read_text())]
records=[r for r in json.loads((ROOT/'manifest.json').read_text())['assets'] if r['id'].startswith('beacon_')]


def stage():
    s=photos.Set()
    kit4=REPO/'assets/source/kit4'
    for row in json.loads((kit4/'manifest.json').read_text())['assets']:
        if row['id']=='ledge_trim':
            s.catalog[row['id']]=(kit4,row)
    for row in records:
        s.catalog[row['id']]=(ROOT,row)
    return s


def beacon(s,tier,x=0,angle=0):
    height,tint=tiers[tier-1]
    h0,step,cap=[r['bounds_studs']['size'][2] for r in records]
    n=round((height-h0-cap)/step)
    scale=height/(h0+n*step+cap)
    assert abs(scale-1)<.035
    for i,key in enumerate(['base']+['segment']*n+['star']):
        z=(h0+(i-1)*step if i else 0)
        for o in s.put('beacon_'+key,(0,0,z),angle,rock=tint,power=.72):
            if 'Spin' in o.name and tier==4:
                o.rotation_euler.z=pi/4
                bpy.context.view_layer.update()
            o.matrix_world=Matrix.Translation((x,0,0)) @ Matrix.Scale(scale,4) @ o.matrix_world
    bpy.context.view_layer.update()


def sky(scene,colors):
    scene.world=bpy.data.worlds.new('Night')
    scene.world.use_nodes=True
    nt=scene.world.node_tree
    env=nt.nodes.get('Background')
    env.inputs[0].default_value=linear('#C0CBFF')
    env.inputs[1].default_value=.43
    ray=nt.nodes.new('ShaderNodeLightPath')
    mix=nt.nodes.new('ShaderNodeMixShader')
    backdrop=nt.nodes.new('ShaderNodeBackground')
    ramp=nt.nodes.new('ShaderNodeValToRGB')
    for i,c in enumerate(colors):
        p=i/(len(colors)-1)
        stop=ramp.color_ramp.elements[0 if i==0 else -1] if i in (0,len(colors)-1) else ramp.color_ramp.elements.new(p)
        stop.color=linear(c)
    xy=nt.nodes.new('ShaderNodeTexCoord')
    split=nt.nodes.new('ShaderNodeSeparateXYZ')
    nt.links.new(xy.outputs['Window'],split.inputs[0])
    nt.links.new(split.outputs[1],ramp.inputs[0])
    nt.links.new(ramp.outputs[0],backdrop.inputs[0])
    nt.links.new(ray.outputs['Is Camera Ray'],mix.inputs[0])
    nt.links.new(env.outputs[0],mix.inputs[1])
    nt.links.new(backdrop.outputs[0],mix.inputs[2])
    nt.links.new(mix.outputs[0],nt.nodes.get('World Output').inputs[0])


def photo(name,focus,eye,span,res,outdoor=False):
    sc=bpy.context.scene
    sc.render.engine='CYCLES'
    sc.cycles.samples=3 if draft else 14
    sc.cycles.max_bounces=3
    sc.cycles.use_denoising=True
    sc.view_settings.view_transform='Khronos PBR Neutral'
    sc.view_settings.exposure=-.12
    sc.render.resolution_x,sc.render.resolution_y=res
    sc.render.resolution_percentage=48 if draft else 100
    sc.render.image_settings.file_format='PNG'
    sky(sc, ['#544279','#242653','#0C1131'] if outdoor else ['#181431','#302B52','#181432'])
    for d,col,power in [((-.65,-1,1.05),'#FFF1D9',2.35),((1,-.5,.38),'#BDDFFF',1.55),
                        ((-.4,1,.55),'#FFB5EA',2.35)]:
        light=bpy.data.lights.new('Sun','SUN')
        light.energy=power
        light.angle=.22
        light.color=linear(col)[:3]
        ob=bpy.data.objects.new('Sun',light)
        sc.collection.objects.link(ob)
        ob.rotation_euler=Vector(d).to_track_quat('Z','Y').to_euler()
    data=bpy.data.cameras.new('Review')
    data.type='ORTHO'
    data.ortho_scale=span
    data.clip_end=1000
    cam=bpy.data.objects.new('Review',data)
    sc.collection.objects.link(cam)
    sc.camera=cam
    cam.location=Vector(focus)+Vector(eye).normalized()*250
    cam.rotation_euler=Vector(eye).to_track_quat('Z','Y').to_euler()
    if outdoor:
        # Pin lights on a distant plane behind the stage.
        stars=Model('Sky',2000)
        rng=random.Random(26)
        for i in range(145):
            x,y=rng.uniform(-.5,.5),rng.uniform(-.5,.5)
            size=rng.uniform(.00045,.00145)
            if i%15==0:
                size=.0030
            points=[(x+u*size,y+v*size,0) for u,v in
                    [(1,0),(.21,.22),(0,1.55),(-.21,.22),(-1,0),(-.21,-.22),(0,-1.55),(.21,-.22)]]
            stars.face("Lights",points,rng.choice(['#9891EE','#CFD8FF','#BFEFFF']))
        for ob in stars.finish().objects.values():
            ob.matrix_world=cam.matrix_world @ Matrix.Translation((0,0,-485)) @ Matrix.Scale(span,4)
            ob.data.materials[0]=photos.paint('Glow','#FFFFFF',.35)
            ob.visible_shadow=False
            ob.visible_diffuse=False
    sc.render.filepath=str(ROOT/'renders'/('beacon_'+name+'.png'))
    bpy.ops.render.render(write_still=True)
    print('Rendered',name,flush=True)


def solo(key):
    s=stage()
    tint,focus,eye,span,res={
        'base':('#4DE8FF',3.0,(.52,-1,.44),15,(900,760)),
        'segment':('#FF5A3C',8.0,(.30,-1,.15),18.8,(680,1024)),
        'star':('#B08AFF',8.25,(-.16,-1,0),19,(960,1024))
    }[key]
    for ob in s.put('beacon_'+key,rock=tint,power=.72):
        if 'Spin' in ob.name:
            ob.rotation_euler.z=pi/4+atan2(eye[0],-eye[1])
    photo(key,(0,0,focus),eye,span,res)


def lineup():
    s=stage()
    for i,t in enumerate([1,4,7]):
        beacon(s,t,32*(i-1),[.12,-.29,.035][i])
    a=Model('Scale',250)
    a.drum('Body',[(0,.01),(.16,.54),(.48,.78),(.85,.85),(4.15,.85),(4.52,.78),(4.84,.54),(5,.01)],
        ['#FDFAFF']*3+['#FFC346']+['#FDFAFF']*3,n=12)
    for o in a.finish().objects.values():
        o.location.x=-20
    photos.block('Ground',(0,0,-1),(175,470,2),'#332B50')
    photo('tiers',(0,0,69),(0,-1,.04),155,(1060,1600),True)


def rim():
    s=stage()
    def prop(key,pos,scale=1,angle=0,col='#8353BA'):
        for o in s.put(key,pos,angle,rock=col,power=.58):
            o.scale=Vector((scale,scale,scale) if isinstance(scale,(int,float)) else scale)
    beacon(s,3,angle=.27)
    prop('rock_pillar',(0,0,-42),(3.12,2.60,1),col='#9378D4')
    photos.block('Rim',(0,13,-3.45),(116,42,5.3),'#684B9C',.65)
    photos.block('Rock behind pillars',(0,0,-22),(114,5,39),'#452B70')
    for i in range(-4,5):
        prop('rock_pillar',(i*11,-2.1,-43.1-abs(i%3)),(2.0,1.84,1),angle=i*.69,col='#7148A3')
    for i in range(-12,13):
        prop('ledge_trim',(i*4,-8.1,-2.5),col='#8254C5')
    for i in range(3):
        prop('boulder_c',([-26,-15,9][i],[11,17,14][i],-1.35),[1.75,1.1,1.32][i],angle=i)
        prop('boulder_b',(9+i*5,2,-1.4),1,angle=i+.32)
        prop('boulder_a',(-13+i*2,-5,-1.12),.95,angle=i)
    for x,y,size in [(-18,3,1.33),(15,11,1.05),(23,-3,.66),(-12,-3,.46)]:
        prop('sunstone_cluster_m',(x,y,-.97),size,angle=x*.01)
        photos.point('Sunstone pool',(x+1,y-3,2.5),380*size,'#FF9C4C',3)
    photos.point('Shaft',(-14,-12,-14),4300,'#865BFF',6)
    photos.point('Shaft',(18,-13,-17),4500,'#31B8FF',6)
    photos.point('Cyan spill',(0,-5,2.9),360,'#4DE8FF',3)
    photo('on_rim',(0,0,30),(.49,-1,.33),94,(1024,1456),True)


for name in ['star','base','segment','tiers','on_rim']:
    if not (set(args)-{'draft'}) or name in args:
        if name=='tiers': lineup()
        elif name=='on_rim': rim()
        else: solo(name)
