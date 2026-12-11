import importlib
import math
from kit import *


def hero():
    reset()
    templates={}
    instances=[]
    def place(name,x,y,z=0,yaw=0):
        if name not in templates:
            asset=importlib.import_module(name).build()
            preview_colors(asset)
            templates[name]=list(asset.objects.values())
            for obj in templates[name]:
                obj.name=name+'_'+obj.name
                for coll in list(obj.users_collection):
                    coll.objects.unlink(obj)
        m=transform(x,y,z,rz=math.radians(yaw))
        for obj in templates[name]:
            copy=obj.copy()
            bpy.context.collection.objects.link(copy)
            copy.matrix_world=m @ Matrix.Translation(obj.location)
            instances.append(copy)
    place('node_sunstone',0,0)
    place('drill',0,0)
    for y in (-6,-10):
        place('belt_straight',0,y)
    place('belt_corner',0,-14)
    for x in (4,8):
        place('belt_straight',x,-14,yaw=90)
    place('forge',14,-14,yaw=90)
    place('belt_straight',20,-14,yaw=90)
    place('belt_corner',24,-14,yaw=90)
    for y in (-10,-6):
        place('belt_straight',24,y,yaw=180)
    place('core_intake',24,0)
    for x,y,yaw in ((-.22,-4.92,23),(.13,-9.18,-21),(.33,-13,5),(4.81,-14.12,40),
                    (8.84,-13.94,-28)):
        place('item_sunstone_ore',x,y,.77,yaw)
    for x,y,yaw in ((19.54,-14.04,0),(23.86,-11.80,90),(24.02,-6.83,90)):
        place('item_sunstone_bar',x,y,.77,yaw)
    bpy.context.view_layer.update()
    render(ROOT/'renders'/'group.png',instances,(.39,-1,.76),1920,1080,1.095)

