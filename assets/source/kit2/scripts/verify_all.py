"""Round-trip the production files and check their actual mating surfaces."""
import json
import math
import struct
import sys
from pathlib import Path

sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from kit import *
from mathutils.bvhtree import BVHTree


def imported(path):
    reset()
    if path.suffix=='.glb':
        bpy.ops.import_scene.gltf(filepath=str(path))
    else:
        bpy.ops.import_scene.fbx(filepath=str(path),use_custom_normals=True)
    objs=list(bpy.context.scene.objects)
    assert all(o.type=='MESH' for o in objs),(path,'extra object')
    return {o.name:o for o in objs}


def world_mesh(obj):
    m=obj.data
    return [obj.matrix_world @ v.co for v in m.vertices],[list(p.vertices) for p in m.polygons]


def sample_profile(tree,side,z):
    inward={'back':(0,-1),'front':(0,1),'left':(1,0),'right':(-1,0)}[side]
    a,b=inward
    samples=[]
    for d in (-1.97,-1.955,-1.91,-1.83,-1.77,-1.63,-1.55,-1.50,-1.3,-.4,0,
              .4,1.3,1.50,1.55,1.63,1.77,1.83,1.91,1.955,1.97):
        x,y=-1.99998*a+b*d,-1.99998*b-a*d
        for sign,height in ((1,-.004),(-1,1.014)):
            contact=tree.ray_cast((x,y,z+height),(0,0,sign),1.03)[0]
            assert contact is not None,(side,d,'missing contact')
            samples.append(contact.z-z)
    return samples


def surface_checks():
    source=ROOT.parent/'kit1'/'export'/'belt_straight.glb'
    vs,fs=world_mesh(imported(source)['Body'])
    reference=sample_profile(BVHTree.FromPolygons(vs,fs),'back',0)
    ports={'belt_corner_left':[('back',0),('left',0)],
           'splitter':[(side,0) for side in ('back','front','left','right')],
           'bridge':[('back',0),('front',0),('left',3.21),('right',3.21)],
           'lift_base':[('back',0)],'lift_top':[('front',0)]}
    for name,endpoints in ports.items():
        vs,fs=world_mesh(imported(ROOT/'export'/(name+'.glb'))['Body'])
        tree=BVHTree.FromPolygons(vs,fs)
        for side,z in endpoints:
            actual=sample_profile(tree,side,z)
            assert max(abs(x-y) for x,y in zip(actual,reference))<.0005,(name,side)
    def seat(name,height):
        vs,_=world_mesh(imported(ROOT/'export'/(name+'.glb'))['Body'])
        return {(round(v.x,4),round(v.y,4)) for v in vs
                if abs(v.z-height)<.0001 and min(abs(math.hypot(v.x,v.y)-r) for r in (1.58,1.24))<.0001}
    base=seat('lift_base',4)
    assert len(base)==16
    assert all(seat(name,h)==base for name,h in [('lift_segment',0),('lift_segment',4),('lift_top',0)])
    for name in ('node_glowspore','node_geode','node_prism'):
        objs=imported(ROOT/'export'/(name+'.glb'))
        for ob in objs.values():
            vs,fs=world_mesh(ob)
            tree=BVHTree.FromPolygons(vs,fs)
            for i in range(-5,6):
                for j in range(-5,6):
                    if i*i+j*j<=25:
                        hit=tree.ray_cast((i*.20,j*.20,6),(0,0,-1))[0]
                        assert hit is None or hit.z<3,(name,'drill centre')
    print('Verified all 12 belt ports, lift collars and node centre clearance.')


def verify_files():
    entries=json.loads((ROOT/'manifest.json').read_text())['assets']
    assert len(entries)==24
    for e in entries:
        name=e['id']
        for ext,rel in e['files'].items():
            path=ROOT/rel
            objs=imported(path)
            assert set(objs)==set(e['objects']),(name,ext,objs.keys())
            all_pts=[]
            for role,obj in objs.items():
                spec=e['objects'][role]
                m=obj.data
                assert len(m.polygons)==spec['triangles'] and all(len(f.vertices)==3 for f in m.polygons),(name,ext,role)
                assert len(m.color_attributes)==1,(name,ext,role,'vertex colours')
                if role=='Glow':
                    assert all(min(c.color_srgb)>.99 for c in m.color_attributes[0].data)
                assert (obj.matrix_world.translation-Vector(spec['origin_studs'])).length<.001,(name,ext,role,'pivot')
                if role in ('Bob','Spin'):
                    assert (obj.matrix_world.to_3x3()@Vector((0,0,1))-Vector((0,0,1))).length<.001
                    vs,_=world_mesh(obj)
                    if role=='Spin':
                        radii=[(v.xy-obj.matrix_world.translation.xy).length for v in vs]
                        assert all(max(radii)+abs(spec['origin_studs'][i])<e['footprint_studs'][i]/2
                                   for i in (0,1)),(name,'rotation exceeds footprint')
                    if name in ('cracker','crafter','splitter'):
                        bottom=min(v.z for v in vs)
                        points={(round(v.x,4),round(v.y,4)) for v in vs if abs(v.z-bottom)<.0001}
                        centre=[sum(p[i] for p in points)/len(points) for i in (0,1)]
                        assert all(abs(centre[i]-spec['origin_studs'][i])<.001 for i in (0,1)),(name,'off-centre pivot')
                    if role=='Bob':
                        assert abs(bottom-spec['bob_travel_studs']-2.20)<.001,(name,'impact height')
                all_pts+=world_mesh(obj)[0]
            for i in range(3):
                limits=e['bounds_studs']
                assert abs(min(p[i] for p in all_pts)-limits['min'][i])<.001,(name,ext,'bounds')
                assert abs(max(p[i] for p in all_pts)-limits['max'][i])<.001,(name,ext,'bounds')
        with (ROOT/e['preview']).open('rb') as stream:
            stream.seek(16)
            assert struct.unpack('>2I',stream.read(8))==(1024,1024)
    for filename in ('group_machines','group_items'):
        with (ROOT/'renders'/(filename+'.png')).open('rb') as stream:
            stream.seek(16)
            assert struct.unpack('>2I',stream.read(8))==(1920,1080)
    print('Verified 48 round-tripped files and 26 render dimensions.')


if __name__=='__main__':
    surface_checks()
    verify_files()
