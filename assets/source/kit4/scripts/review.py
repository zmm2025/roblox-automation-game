import sys
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from forms6 import *
from cargo import IDS
import photos
from mathutils import Matrix
photos.ROOT=ROOT
class Stage(photos.Set):
    def __init__(self):
        reset()
        self.cache={}
        self.catalog={}
        for folder in (SOURCE/'kit1',SOURCE/'kit2',SOURCE/'kit3',ROOT):
            for e in entries(folder):
                if folder.name=='kit3' and e['id'].startswith('rock_wall'):
                    self.catalog['old_'+e['id']]=(folder,e)
                self.catalog[e['id']]=(folder,e)
    def put(self,name,*args,**kwargs):
        obs=super().put(name,*args,**kwargs)
        for ob in obs:
            if ob.name.startswith(name+' Body2'):
                key='Review glazing'
                mat=bpy.data.materials.get(key)
                if not mat:
                    mat=photos.paint('Body2','#FFFFFF',.31).copy()
                    mat.name=key
                    sh=mat.node_tree.nodes.get('Principled BSDF')
                    sh.inputs['Alpha'].default_value=.20
                    sh.inputs['Roughness'].default_value=.18
                ob.data.materials[0]=mat
        return obs
def display_tint(name):
    if name=='sorter':return '#FF93D7'
    if name.startswith('tube_'):return '#8CE35E'
    for i,p in enumerate(('magma_falls','storm_rod','star_shards')):
        if name.startswith(p):return PALETTES[i]['rock']
    if name.startswith(('rock_wall','ledge_trim')):return '#9685AA'
    return '#FFFFFF'
def product(e,icon=False):
    name=e['id']
    stage=Stage()
    obs=stage.put(name,rock=display_tint(name))
    direction=(.54,-1,.57)
    if name.startswith('item_'):direction=(-.48,-1,1.05)
    if name.startswith('rock_wall'):direction=(.42,-1,.25)
    if name=='generator':direction=(.54,-1,.55)
    if icon:
        path=ROOT/'icons'/('icon_'+name.removeprefix('item_')+'.png')
        kit.render(path,obs,direction,512,512,1.32,transparent=True)
    else:
        kit.render(ROOT/e['preview'],obs,direction,640,640,1.17)
    print('Finished',name,'icon' if icon else 'solo',flush=True)
def setup_model(a):
    a.finish()
    for r,o in a.objects.items():
        o.data.materials[0]=photos.paint(r,'#FFFFFF',.48)
    return list(a.objects.values())
def custom_icon(name):
    reset()
    a=Model(name,2000)
    face=transform(rx=pi*.29)
    if name=='power':
        prism(a,BOLT,[(-.17,.9),(-.09,1),(.10,1),(.18,.84)],['#C87C20',GOLD,PALE],face,cap='#FFD531')
    if name=='core_boost':
        coin=transform(0,0,.1,rx=.36)
        lathe(a,[(0,.82),(.08,.94),(.25,.94),(.31,.82)],['#C88024',GOLD,'#FFEB93'],coin,n=12,cap='#E29725')
        tube(a,.77,.63,.32,.035,PALE,coin,n=12)
        up=[(-.18,-.64),(.18,-.64),(.18,.05),(.52,.05),(0,.68),(-.52,.05),(-.18,.05)]
        badge(a,up,1,coin@transform(z=.36),ICE,depth=.15)
    if name=='belt_speed':
        box(a,1.65,1.87,.31,.09,F,cap=DECK)
        for x in (-.72,.72):box(a,.14,1.74,.15,.035,TEAL,transform(x,0,.31))
        for y in (-.36,.34):
            badge(a,[(-.48,.30),(0,.02),(.48,.30),(.48,0),(0,-.38),(-.48,0)],1,transform(0,y,.33),GOLD,depth=.10)
    if name=='recore':
        m=transform(rx=.36)
        arc=[(cos(t)*r,sin(t)*r) for r,ts in [(1,[.27+j*.31 for j in range(17)]),(.74,[.27+j*.31 for j in reversed(range(17))])] for t in ts]
        prism(a,arc,[(0,.97),(.12,1),(.24,.98)],[VIO,'#AA83FF'],m,cap='#CB9DFF')
        badge(a,[(-.26,-.30),(.46,.02),(-.13,.37)],1,m@transform(.49,-.79,.02,rz=.45),MAG,depth=.22)
        jewel(a,(0,0,.16),.48,.98,[MINT,ICE,'#94C8FF','#A681EA'],B,5,-.13)
    if name=='star_beacon':
        lathe(a,[(0,.66),(.13,.74),(.27,.68),(.32,.41),(.90,.28),(1.02,.48),(1.16,.54)], [EDGE,GOLD,BLUE,TEAL,GOLD,EDGE],n=8)
        cutstar(a,.61,.16,[PALE,'#FFA7D9',WHITE],transform(0,0,1.69,rx=1.12),G,5,.45)
    obs=setup_model(a)
    direction=(-.33,-1,.90) if name!='star_beacon' else (-.38,-1,.56)
    kit.render(ROOT/'icons'/('icon_'+name+'.png'),obs,direction,512,512,1.32,transparent=True)
    print('Finished icon',name,flush=True)
def buildings():
    s=Stage()
    obs=[]
    # Aligned 4-stud cell boundaries put all seven models on the same scale.
    for name,x,y in [('drill',-12,8),('forge',0,8),('splitter',10,6),('generator',-12,-4),('sorter',-2,-6),('tube_in',6,-6),('tube_out',14,-6)]:
        obs+=s.put(name,(x,y,0),rock=display_tint(name))
    a=Model('Scale reference',300)
    a.drum(B,[(0,.03),(.17,.53),(.5,.80),(.86,.84),(4.14,.84),(4.5,.80),(4.83,.53),(5,.03)],[WHITE,WHITE,WHITE,GOLD,WHITE,WHITE,WHITE],n=12)
    for ob in setup_model(a):
        ob.location+=(Vector((14.0,2,0)))
        obs.append(ob)
    bpy.context.view_layer.update()
    kit.render(ROOT/'renders/group_buildings.png',obs,(.24,-1,.84),1650,940,1.12,grid=True)
    print('Finished group buildings',flush=True)
ROWS=[
 ['item_sunstone_ore','item_sunstone_bar','item_glowspore_ore','item_glowglass','item_geode','item_prism_ore','item_prism_lens','item_solar_crown','item_prism_lantern','item_gem_round','item_gem_emerald','item_gem_heart'],
 ['item_'+i for i in IDS[:4]],['item_'+i for i in IDS[4:8]],['item_'+i for i in IDS[8:]]]
def items():
    folder=ROOT/'work'
    folder.mkdir(exist_ok=True)
    for j,row in enumerate(ROWS):
        s=Stage()
        obs=[]
        for k,n in enumerate(row):
            x=4*(k-(len(row)-1)/2)
            obs+=s.put('belt_straight',(x,0,0),pi/2)
            obs+=s.put(n,(x,0,.80))
        kit.render(folder/f'belt_{j}.png',obs,(.12,-1,.92),int(235*len(row)),290,1.03)
    print('Finished group item strips',flush=True)
def room(i):
    s=Stage()
    rock=PALETTES[i]['rock']
    p=PALETTES[i]
    put=s.put
    def putrock(name,pos,rz=0):return put(name,pos,rz,rock=rock)
    for c in range(2):putrock('rock_wall_'+'ab'[c],(-12+c*24,12,0))
    putrock('rock_wall_b',(-24,0,0),pi/2)
    block=photos.block
    block('Ceiling ledge',(0,7.65,43.10),(48.4,9.10,2.20),p['wall'],.3)
    block('Ceiling return',(-20.65,-4.45,43.10),(7.10,15.10,2.20),p['wall'],.3)
    block('Cave floor',(0,0,-1.35),(48.4,24.25,2.7),p['floor'],.48)
    block('Exposed rock',(0,.04,-3.25),(47.75,23.7,2.65),rock,.82)
    for j in range(12):
        put('ledge_trim',(-22+4*j,-11.55,.02),rock=rock,glow=p['glow'],power=1.45)
    putrock('rock_pillar',(-20.6,8.5,0))
    for n,pos,r in [('boulder_c',(-18,6,0),.3),('boulder_b',(19,7.5,0),1.4),('boulder_a',(17.8,-3.3,0),.33),('boulder_b',(-18.5,-.6,0),.7),('boulder_a',(6,7,.01),1)]:
        putrock(n,pos,r)
    for x,y,r in [(-14,6.4,.24),(3,8,.8),(17.5,7.5,-.55),(-21.6,-3,1.5)]:
        putrock('stalactites',(x,y,42),r)
    for x,z in ((-9,21),(16,25)):
        put('shaft_lantern',(x,9.3,z),power=2.6)
        photos.point('Lantern pool',(x,5.9,z-2),420,'#FFD071',1.6)
    hero=('magma_falls_','storm_rod_','star_shards_')[i]
    for size,xyz,r in [('l',(11.6,2.5,0),-.25),('m',(-18.9,-7.6,0),.55),('s',(19.3,-7.1,0),-.7),('s',(-13,6.2,0),.6)]:
        put(hero+size,xyz,r,rock=rock,power=1.60 if i==1 else .75)
    if i==1:
        put('node_storm_vein',(6.6,-7.5,0),-.19,power=1.32)
    put('drill',(-13,-.9,0),pi/2)
    put('forge',(-1,-.9,0),pi/2)
    put('belt_straight',(-7,-.9,0),pi/2)
    photos.point('Hero bounce',(9,-1,6),850,p['glow'],3.2)
    photos.point('Wall wash',(1.8,6,14),1050,p['accent2'],4)
    photos.photo('layer'+str(i+4),(0,.8,17),(.51,-1,.39),61,(1280,1024),rock,[
        ('Opening',(-10,-32,27),10300,'#FFF1DE',20),('Sky',(26,-5,28),7200,'#B4D6FF',17),('Rim',(-19,13,28),8500,'#DDD3FF',14)],'#19132E')
def walls():
    folder=ROOT/'work'
    folder.mkdir(exist_ok=True)
    for version in ('old_',''):
        for v in 'ab':
            s=Stage()
            obs=s.put(version+'rock_wall_'+v,rock='#A890B8')
            if version:
                for ob in obs:ob.scale.z*=2
            bpy.context.view_layer.update()
            kit.render(folder/('wall_'+(version or 'new_')+v+'.png'),obs,(.58,-1,.22),480,590,1.35)
            # Show the return as well as the face. Imported FBX triangulation is left intact.
            for ob in obs:
                mat=ob.data.materials[0].copy()
                sh=mat.node_tree.nodes.get('Principled BSDF')
                old=sh.inputs['Base Color'].links[0].from_socket
                wire=mat.node_tree.nodes.new('ShaderNodeWireframe')
                wire.inputs['Size'].default_value=.019
                mix=mat.node_tree.nodes.new('ShaderNodeMixRGB')
                mix.inputs[2].default_value=kit.linear('#35273F')
                mat.node_tree.links.new(wire.outputs[0],mix.inputs[0])
                mat.node_tree.links.new(old,mix.inputs[1])
                mat.node_tree.links.new(mix.outputs[0],sh.inputs['Base Color'])
                ob.data.materials[0]=mat
            # Start a fresh studio rig, keeping the imported mesh and wire paint.
            for ob in list(bpy.context.scene.objects):
                if ob not in obs:bpy.data.objects.remove(ob,do_unlink=True)
            kit.render(folder/('wire_'+(version or 'new_')+v+'.png'),obs,(.74,-1,.30),480,590,1.35)
    print('Finished wall comparisons',flush=True)
if __name__=='__main__':
    args=sys.argv[sys.argv.index('--')+1:]
    recs=entries(ROOT)
    if 'solo' in args or 'icons' in args:
        for e in recs:
            if len(args)>1 and e['id'] not in args:continue
            if 'solo' in args:product(e)
            if 'icons' in args and (e['id'].startswith('item_') or e['id'] in ('generator','sorter','tube_in','tube_out')):product(e,True)
    if 'symbols' in args:
        for n in ['power','core_boost','belt_speed','recore','star_beacon']:custom_icon(n)
    if 'buildings' in args:buildings()
    if 'items' in args:items()
    if 'walls' in args:walls()
    for i in range(3):
        if 'rooms' in args or 'layer'+str(4+i) in args:room(i)

