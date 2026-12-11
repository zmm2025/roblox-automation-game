import json
from forms import *


class Factory:
    def __init__(self):
        reset()
        self.entries={}
        for folder in (ROOT.parent/'kit1',ROOT):
            for entry in json.loads((folder/'manifest.json').read_text())['assets']:
                self.entries[entry['id']]=(folder,entry)
        self.cache={}
        self.objects=[]

    def place(self,name,x,y,z=0,yaw=0,tint=None):
        folder,entry=self.entries[name]
        if name not in self.cache:
            bpy.ops.import_scene.gltf(filepath=str(folder/entry['files']['glb']))
            templates=[]
            for ob in list(bpy.context.selected_objects):
                if ob.type!='MESH':
                    continue
                role=ob.name.split('.')[0]
                assert role in entry['objects'],(name,role)
                templates.append((ob,role,ob.matrix_world.copy()))
                ob.name=name+' '+role+' master'
                for coll in list(ob.users_collection):
                    coll.objects.unlink(ob)
            self.cache[name]=templates
        matrix=transform(x,y,z,rz=math.radians(yaw))
        for ob,role,local in self.cache[name]:
            inst=ob.copy()
            bpy.context.collection.objects.link(inst)
            inst.matrix_world=matrix @ local
            if role=='Glow':
                inst.material_slots[0].link='OBJECT'
                inst.material_slots[0].material=preview_lamp(name,tint or entry['glow_tint'])
            self.objects.append(inst)

    def pedestal(self,x,y,w,d,h):
        a=Kit('terrace',[],None)
        a.case([(0,w-.38,d-.38,.61),(.23,w,d,.69),(h-.31,w,d,.69),
                (h,w-.30,d-.30,.56)],[FRAME,FRAME,BELT],mat=transform(x,y),steps=1)
        self.objects.extend(a.finish().objects.values())
        for ob in a.objects.values():
            ob.name='Terrace'

    def photo(self,name,direction,margin):
        bpy.context.view_layer.update()
        render(ROOT/'renders'/(name+'.png'),self.objects,direction,1920,1080,margin)


def machines():
    f=Factory()
    p=f.place
    p('node_glowspore',-12,12)
    p('drill',-12,12)
    p('splitter',-12,6)
    p('belt_straight',-12,2)
    p('cracker',-12,-4)
    p('belt_corner',-12,-10)
    for x in (-8,-4,4):
        p('belt_straight',x,-10,yaw=90)
    p('bridge',0,-10,yaw=90)
    p('belt_corner',8,-10,yaw=90)
    p('cash_portal',8,-4)
    p('belt_straight',-16,6,yaw=-90)
    p('belt_corner',-20,6,yaw=-90)
    for name,h in (('lift_base',0),('lift_segment',4),('lift_segment',8),('lift_top',12)):
        p(name,-20,2,h)
    p('belt_straight',-8,6,yaw=90)
    p('item_geode',-8.6,6,.767,25)
    # This upper floor puts the crafter outlet at the bridge's transverse ports.
    f.pedestal(0,6,12.05,12.03,3.21)
    p('crafter',0,6,3.21)
    for y in (-2,-6,-14):
        f.pedestal(0,y,3.18,3.40,3.21)
        p('belt_straight',0,y,3.21)
    p('player_pad',11.0,5.4)
    for x,y,i,t in ((-12,-9.12,'heart','#FF3686'),(-8.6,-10,'round','#FFA035'),
                    (-5,-10,'emerald','#42F19E'),(3.2,-10,'round','#AB64FF'),
                    (8,-8.83,'heart','#FF547B')):
        p('item_gem_'+i,x,y,.77,12,t)
    for x,y,item in ((0,-1.3,'glowglass'),(0,-5.8,'prism_lantern'),(0,-13.6,'solar_crown')):
        p('item_'+item,x,y,3.977,7)
    p('item_glowspore_ore',-12,3.4,.77,18)
    p('item_glowspore_ore',-18.8,6,.77,-10)
    f.photo('group_machines',(.38,-1,.77),1.075)


def items():
    f=Factory()
    row=[('sunstone_ore',GOLD),('sunstone_bar',PALE),('glowspore_ore',MINT),
         ('glowglass',MINT),('geode',MINT),('gem_round','#F54458'),
         ('gem_emerald','#FF9C31'),('gem_heart','#FFD349'),('gem_round','#33DC91'),
         ('gem_emerald','#35BFFF'),('gem_heart','#A376FF'),('gem_round','#FA63B8'),
         ('prism_ore',ICE),('prism_lens',ICE),('solar_crown','#FF648C'),('prism_lantern',ICE)]
    for x in range(-16,17,4):
        f.place('belt_straight',x,0,yaw=90)
    for i,(name,color) in enumerate(row):
        f.place('item_'+name,(i-(len(row)-1)/2)*2.12,0,.767,tint=color)
    f.photo('group_items',(.075,-1,.62),1.035)


def build_groups():
    machines()
    items()
