"""Run with Blender 4.3 in background mode. Pass -- verify to check the exported files against the manifest."""
import json
import sys
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from caves6 import *

ROLES={B:'static vertex-painted mesh',G:'vertex-painted neon',T:'painted neutral for runtime tint'}
# Where each stands: on the floor, or hanging from the ceiling with its flat top in the rock.
HANGS={'hanging_vines','storm_cloud','storm_bolt'}

def bounds(obs):
    pts=[ob.matrix_world@v.co for ob in obs for v in ob.data.vertices]
    lo,hi=([fn(p[i] for p in pts) for i in range(3)] for fn in (min,max))
    return dict(min=lo,max=hi,size=[v-u for u,v in zip(lo,hi)])

def export(a):
    reset()
    a.finish()
    for ob in a.objects.values():ob.select_set(True)
    path='export/'+a.name+'.fbx'
    (ROOT/'export').mkdir(exist_ok=True)
    bpy.ops.export_scene.fbx(filepath=str(ROOT/path),use_selection=True,object_types={'MESH'},
        axis_forward='-Z',axis_up='Y',add_leaf_bones=False,colors_type='SRGB',bake_anim=False,
        apply_unit_scale=True,apply_scale_options='FBX_SCALE_UNITS',mesh_smooth_type='FACE')
    parts={role:dict(triangles=len(ob.data.polygons),role=ROLES[role],origin_studs=[round(v,5) for v in ob.location])
           for role,ob in a.objects.items()}
    b=bounds(a.objects.values())
    total=sum(spec['triangles'] for spec in parts.values())
    print('Exported',a.name,total,[round(v,2) for v in b['size']],flush=True)
    assert total<=a.limit,(a.name,total)
    footprint=[ceil(2*max(abs(b['min'][i]),abs(b['max'][i]))-.0001) for i in (0,1)]
    return dict(id=a.name,files={'fbx':path},preview='renders/'+a.name+'.png',footprint_studs=footprint,
                bounds_studs={k:[round(v,5) for v in vs] for k,vs in b.items()},objects=parts,
                palette=sorted(a.colors),glow_tint=a.tint,triangle_budget=a.limit)

def verify(records):
    assert {e['id'] for e in records}=={p.stem for p in (ROOT/'export').glob('*.fbx')}
    for e in records:
        reset()
        bpy.ops.import_scene.fbx(filepath=str(ROOT/e['files']['fbx']))
        parts={o.name:o for o in bpy.context.selected_objects}
        assert parts.keys()==e['objects'].keys(),(e['id'],list(parts))
        for r,o in parts.items():
            info=e['objects'][r]
            assert (o.matrix_world.translation-Vector(info['origin_studs'])).length<.0002
            assert all(abs(o.matrix_world[i][j]-(i==j))<.0002 for i in range(3) for j in range(3))
            data=o.data
            data.calc_loop_triangles()
            assert len(data.loop_triangles)==len(data.polygons)==info['triangles']
            assert not [p.index for p in data.polygons if p.area<1.e-8],(e['id'],r,'degenerate')
            assert not data.uv_layers and not any(n.type=='TEX_IMAGE' for mat in data.materials if mat and mat.use_nodes for n in mat.node_tree.nodes)
            col=data.color_attributes['Col']
            assert len(col.data)>0
            if r==T:assert all(max(v.color_srgb[:3])-min(v.color_srgb[:3])<.005 for v in col.data)
        b=bounds(parts.values())
        assert all(abs(v-w)<.0002 for k,values in b.items() for v,w in zip(values,e['bounds_studs'][k]))
        if e['id'] in HANGS:
            assert abs(b['max'][2])<.0002,(e['id'],'top is not at its origin')
        elif e['id']!='star_ring':
            assert abs(b['min'][2])<.0002,(e['id'],'foot is not at its origin')
        print('Verified',e['id'],flush=True)

if __name__=='__main__':
    path=ROOT/'manifest.json'
    if 'verify' not in sys.argv:
        records=[export(make()) for make in MODELS]
        path.write_text(json.dumps(dict(units='studs',front='-Y',up='+Z',assets=records),indent=2)+'\n')
    verify(json.loads(path.read_text())['assets'])
