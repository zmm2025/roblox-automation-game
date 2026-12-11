"""Orthographic product plates and room corners built from the exported FBXs."""
import json
import re
from math import pi
from mesh import *
from mathutils import Matrix

LAYERS=['Sunstone Caves','Glowcap Hollow','Prism Rift','Magma Falls','Storm Vault','Star Core']
PALETTE_SOURCE=ROOT.parents[2]/'src/shared/LayerPalettes.luau'
def palettes():
    text=PALETTE_SOURCE.read_text()
    return [dict(zip(('rock','wall','floor','glow','accent','accent2'),row))
        for row in re.findall(r'rock = "(#\w+)",\s*wall = "(#\w+)",\s*floor = "(#\w+)",\s*glow = "(#\w+)",\s*accent = "(#\w+)",\s*accent2 = "(#\w+)"',text)]

def paint(role,tint='#FFFFFF',power=.40):
    key=f'{role} {tint} {power}'
    if found:=bpy.data.materials.get(key):
        return found
    mat=bpy.data.materials.new(key)
    mat.use_nodes=True
    tree=mat.node_tree
    sh=tree.nodes.get('Principled BSDF')
    vc=tree.nodes.new('ShaderNodeVertexColor')
    vc.layer_name='Col'
    mult=tree.nodes.new('ShaderNodeMixRGB')
    mult.blend_type='MULTIPLY'
    mult.inputs[0].default_value=1
    mult.inputs[2].default_value=linear(tint)
    tree.links.new(vc.outputs['Color'],mult.inputs[1])
    tree.links.new(mult.outputs[0],sh.inputs['Base Color'])
    if role=='Glow':
        tree.links.new(mult.outputs[0],sh.inputs['Emission Color'])
        sh.inputs['Emission Strength'].default_value=power
        sh.inputs['Roughness'].default_value=.29
    return mat

class Set:
    def __init__(self):
        reset()
        self.catalog={}
        self.cache={}
        for folder in (ROOT.parent/'kit1',ROOT.parent/'kit2',ROOT):
            for e in json.loads((folder/'manifest.json').read_text())['assets']:
                self.catalog[e['id']]=(folder,e)

    def put(self,name,xyz=(0,0,0),rotation=0,rock='#FFFFFF',glow=None,power=.45):
        folder,e=self.catalog[name]
        key=(name,rock,glow,power)
        if key not in self.cache:
            bpy.ops.import_scene.fbx(filepath=str(folder/e['files']['fbx']))
            originals=list(bpy.context.selected_objects)
            self.cache[key]=[]
            for ob in originals:
                role=ob.name.partition('.')[0]
                mat=paint(role,rock if role=='Tint' else (glow or e['glow_tint'] or '#FFFFFF') if role=='Glow' else '#FFFFFF',power)
                ob.data.materials.clear()
                ob.data.materials.append(mat)
                self.cache[key].append((ob.data,ob.matrix_world.copy(),role))
                bpy.data.objects.remove(ob,do_unlink=True)
        m=Matrix.Translation(xyz)@Matrix.Rotation(rotation,4,'Z')
        obs=[]
        for mesh,local,role in self.cache[key]:
            ob=bpy.data.objects.new(name+' '+role,mesh)
            bpy.context.collection.objects.link(ob)
            ob.matrix_world=m@local
            obs.append(ob)
        bpy.context.view_layer.update()
        return obs

def products(entries,names):
    for e in entries:
        name=e['id']
        if name not in names:
            continue
        s=Set()
        obs=s.put(name)
        direction=(.52,-1,.37)
        if name.startswith('rock_wall'):
            direction=(.30,-1,.17)
        elif name in ('rock_pillar','stalactites','shaft_lantern'):
            direction=(.40,-1,.13)
        elif name=='glowcap_shelf':
            direction=(.48,-1,.22)
        kit.render(ROOT/e['preview'],obs,direction,768,768,1.14)
        print('Finished:',name,flush=True)

def block(name,xyz,size,color,bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=xyz)
    ob=bpy.context.object
    ob.name=name
    ob.dimensions=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if bevel:
        mod=ob.modifiers.new('Chamfer','BEVEL')
        mod.width=bevel
        mod.segments=1
    mat=bpy.data.materials.get('Enamel '+color) or bpy.data.materials.new('Enamel '+color)
    mat.diffuse_color=linear(color)
    mat.use_nodes=True
    sh=mat.node_tree.nodes.get('Principled BSDF')
    sh.inputs['Base Color'].default_value=linear(color)
    sh.inputs['Roughness'].default_value=.87
    sh.inputs['Specular IOR Level'].default_value=.12
    ob.data.materials.append(mat)
    return ob

def point(name,xyz,energy,color,radius):
    data=bpy.data.lights.new(name,'POINT')
    data.energy=energy
    data.color=linear(color)[:3]
    data.shadow_soft_size=radius
    ob=bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(ob)
    ob.location=xyz

def photo(name,target,direction,span,res,ambient,lights,back='#18122C'):
    scene=bpy.context.scene
    scene.render.engine='CYCLES'
    scene.cycles.samples=28
    scene.cycles.use_denoising=True
    prefs=bpy.context.preferences.addons['cycles'].preferences
    try:
        prefs.compute_device_type='OPTIX'
        prefs.refresh_devices()
        if any(d.type=='OPTIX' for d in prefs.devices):
            for d in prefs.devices:
                d.use=d.type=='OPTIX'
            scene.cycles.device='GPU'
    except (TypeError,RuntimeError):
        pass
    scene.view_settings.view_transform='Khronos PBR Neutral'
    scene.view_settings.exposure=-.22 if name.startswith('layer') else -.15
    scene.world=bpy.data.worlds.new('Cave ambient')
    scene.world.use_nodes=True
    nt=scene.world.node_tree
    bg=nt.nodes.get('Background')
    bg.inputs[0].default_value=linear(ambient)
    bg.inputs[1].default_value=.55
    bgcam=nt.nodes.new('ShaderNodeBackground')
    bgcam.inputs[0].default_value=linear(back)
    mix=nt.nodes.new('ShaderNodeMixShader')
    paths=nt.nodes.new('ShaderNodeLightPath')
    nt.links.new(paths.outputs['Is Camera Ray'],mix.inputs[0])
    nt.links.new(bg.outputs[0],mix.inputs[1])
    nt.links.new(bgcam.outputs[0],mix.inputs[2])
    nt.links.new(mix.outputs[0],nt.nodes.get('World Output').inputs[0])
    target=Vector(target)
    direction=Vector(direction).normalized()
    for label,offset,energy,color,size in lights:
        data=bpy.data.lights.new(label,'AREA')
        data.energy=energy
        data.shape='DISK'
        data.size=size
        data.color=linear(color)[:3]
        obj=bpy.data.objects.new(label,data)
        bpy.context.collection.objects.link(obj)
        obj.location=target+Vector(offset)
        obj.rotation_euler=(-Vector(offset)).to_track_quat('-Z','Y').to_euler()
    bpy.context.view_layer.update()
    cam_data=bpy.data.cameras.new('Orthographic')
    cam_data.type='ORTHO'
    if name.startswith('layer'):
        rot=(-direction).to_track_quat('-Z','Y')
        pts=[rot.inverted()@(o.matrix_world@v.co) for o in scene.objects if o.type=='MESH' for v in o.data.vertices]
        lo=Vector([min(p[i] for p in pts) for i in range(3)])
        hi=Vector([max(p[i] for p in pts) for i in range(3)])
        target=rot@((lo+hi)/2)
        span=max(hi.x-lo.x,(hi.y-lo.y)*res[0]/res[1])*1.09
    cam_data.ortho_scale=span
    cam_data.clip_end=2000
    cam=bpy.data.objects.new('Review camera',cam_data)
    bpy.context.collection.objects.link(cam)
    cam.location=target+direction*(span*2+30)
    cam.rotation_euler=(-direction).to_track_quat('-Z','Y').to_euler()
    scene.camera=cam
    scene.use_nodes=True
    nt=scene.node_tree
    nt.nodes.clear()
    layers=nt.nodes.new('CompositorNodeRLayers')
    glare=nt.nodes.new('CompositorNodeGlare')
    glare.glare_type='FOG_GLOW'
    glare.quality='HIGH'
    glare.threshold=1.40
    glare.size=8
    nt.links.new(layers.outputs['Image'],glare.inputs['Image'])
    out=nt.nodes.new('CompositorNodeComposite')
    nt.links.new(glare.outputs[0],out.inputs['Image'])
    scene.render.resolution_x,scene.render.resolution_y=res
    scene.render.resolution_percentage=100
    scene.render.image_settings.color_mode='RGB'
    scene.render.filepath=str(ROOT/'renders'/('group_'+name+'.png'))
    bpy.ops.render.render(write_still=True)
    print('Finished: group_'+name,flush=True)

def room(i,p):
    s=Set()
    put=s.put
    rock=p['rock']
    putrock=lambda name,pos,rz=0:put(name,pos,rz,rock=rock)
    for row in range(2):
        for col in range(2):
            putrock('rock_wall_'+'ab'[(row+col)%2],(-12+24*col,12,row*21))
        putrock('rock_wall_'+'ba'[row],(-24,0,row*21),pi/2)
    block('Ceiling ledge',(0,7.65,43.10),(48.4,9.10,2.20),rock,.3)
    block('Ceiling return',(-20.65,-4.45,43.10),(7.10,15.10,2.20),rock,.3)
    block('Cave floor',(0,0,-1.35),(48.4,24.25,2.7),p['floor'],.48)
    block('Exposed rock',(0,.04,-3.25),(47.75,23.7,2.65),rock,.82)
    for j in range(12):
        put('ledge_trim',(-22+4*j,-11.55,.02),rock=rock,glow=('#33DEFA','#78FFBD','#42CFFF')[i],power=1.45)
    putrock('rock_pillar',(-20.6,8.5,0))
    for name,xyz,r in [('boulder_c',(-18,6,0),.3),('boulder_b',(19,7.5,0),1.4),
                       ('boulder_a',(17.8,-3.3,0),.33),('boulder_b',(-18.5,-.6,0),.7),('boulder_a',(6,7,.01),1)]:
        putrock(name,xyz,r)
    for x,y,r in [(-14,6.4,.24),(3,8,.8),(17.5,7.5,-.55),(-21.6,-3,1.5)]:
        putrock('stalactites',(x,y,42),r)
    for x,z in ((-9,21),(16,25)):
        put('shaft_lantern',(x,9.3,z),power=2.6)
        point('Lantern pool',(x,5.9,z-2),420,'#FFD071',1.6)
    hero=('sunstone_cluster_','glowcap_','prism_spire_')[i]
    for size,xyz,r in [('l',(11.6,2.5,0),-.25),('m',(-18.9,-7.6,0),.55),('s',(19.3,-7.1,0),-.7),
                       ('s',(-13,6.2,0),.6)]:
        put(hero+size,xyz,r,power=.55 if i==0 else .72)
    if i==1:
        for x,z in ((3,17),(-1,14.5),(7,21)):
            put('glowcap_shelf',(x,9.9,z),power=1)
    if i==2:
        put('prism_arch',(-8.5,6.4,0),-.09,power=.7)
    put('drill',(-13,-.9,0),pi/2)
    put('forge',(-1,-.9,0),pi/2)
    put('belt_straight',(-7,-.9,0),pi/2)
    point('Hero bounce',(9,-1,6),850,('#FFC440','#97FFBD','#59CFFF')[i],3.2)
    point('Wall wash',(1.8,6,14),1050,('#C189FF','#72FFA9','#BA78FF')[i],4)
    photo('layer'+str(i+1),(0,.8,17),(.51,-1,.39),61,(1280,1024),rock,[
        ('Opening',(-10,-32,27),10300,'#FFF1DE',20),
        ('Sky',(26,-5,28),7200,'#B4D6FF',17),
        ('Rim',(-19,13,28),8500,'#DDD3FF',14)],'#19132E')

def tint_group(pals):
    s=Set()
    for i,p in enumerate(pals):
        x=(i-2.5)*28
        parts=[('rock_wall_a',(x,1,0)),('rock_pillar',(x-6.8,-.25,0)),
               ('boulder_c',(x+4.5,-3,0)),('boulder_b',(x-.5,-5,0)),('boulder_a',(x+7.9,-5.2,0))]
        for name,xyz in parts:
            s.put(name,xyz,rock=p['rock'])
        block('Sample base',(x,0,-.6),(24.6,13.4,1.2),'#322A46',.40)
        curve=bpy.data.curves.new('Layer name','FONT')
        curve.body=LAYERS[i]
        curve.align_x='CENTER'
        curve.align_y='CENTER'
        curve.size=2.25
        label=bpy.data.objects.new(curve.body,curve)
        bpy.context.collection.objects.link(label)
        label.location=(x,-.4,-5.8)
        label.rotation_euler=Vector((-.11,1,-.20)).to_track_quat('-Z','Y').to_euler()
        ink=bpy.data.materials.get('Caption')
        if not ink:
            ink=bpy.data.materials.new('Caption')
            ink.use_nodes=True
            sh=ink.node_tree.nodes.get('Principled BSDF')
            sh.inputs['Base Color'].default_value=linear('#E3DBF1')
            sh.inputs['Emission Color'].default_value=linear('#E3DBF1')
            sh.inputs['Emission Strength'].default_value=.65
        curve.materials.append(ink)
    for name,offset,power in (('Left softbox',(-.42,-.75,1),2.6),('Right softbox',(.90,-.65,.55),1.5)):
        data=bpy.data.lights.new(name,'SUN')
        data.energy=power
        data.angle=.28
        ob=bpy.data.objects.new(name,data)
        bpy.context.collection.objects.link(ob)
        ob.rotation_euler=(-Vector(offset)).to_track_quat('-Z','Y').to_euler()
    photo('tint',(0,0,17),(.11,-1,.20),172,(2150,725),'#CABDDC',[],'#211B30')

def groups(entries,stages):
    pals=palettes()
    assert len(pals)==6
    names={'tint','layer1','layer2','layer3'}
    selected=stages&names or names
    for i,p in enumerate(pals[:3]):
        if 'layer'+str(i+1) in selected:
            room(i,p)
    if 'tint' in selected:
        tint_group(pals)
