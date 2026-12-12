"""Run with Blender 4.3 in background mode. Pass -- verify to check existing files."""
import json
import sys
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from geodes import geode
from props import *

roles={B:'static vertex-painted mesh',G:'vertex-painted neon',T:'greyscale event or ore tint',
       S:'orbiting ground ring',D:'gold crown mount'}
def bounds(obs):
    pts=[ob.matrix_world@v.co for ob in obs for v in ob.data.vertices]
    lo,hi=([fn(p[i] for p in pts) for i in range(3)] for fn in (min,max))
    return dict(min=lo,max=hi,size=[v-u for u,v in zip(lo,hi)])
def export(m):
    reset()
    m.finish()
    for ob in m.objects.values():ob.select_set(True)
    path='export/'+m.name+'.fbx'
    bpy.ops.export_scene.fbx(filepath=str(ROOT/path),use_selection=True,object_types={'MESH'},
        axis_forward='-Z',axis_up='Y',add_leaf_bones=False,colors_type='SRGB',bake_anim=False,
        apply_unit_scale=True,apply_scale_options='FBX_SCALE_UNITS',mesh_smooth_type='FACE')
    parts={}
    for role,ob in m.objects.items():
        info=dict(triangles=len(ob.data.polygons),role=roles[role],origin_studs=[round(v,5) for v in ob.location])
        if role==S:info['spin_axis_local']=[0,0,1]
        if role==D:info.update(bob_axis_local=[0,0,1],bob_offset_range_studs=[-.18,.18])
        parts[role]=info
    b=bounds(m.objects.values())
    total=sum(spec['triangles'] for spec in parts.values())
    print('Exported',m.name,total,b['size'],flush=True)
    assert total<m.limit,(m.name,total)
    return dict(id=m.name,files={'fbx':path},preview='renders/'+m.name+'.png',
                footprint_studs=m.meta['footprint_studs'],bounds_studs={k:[round(v,5) for v in vs] for k,vs in b.items()},
                objects=parts,palette=sorted(m.colors),glow_tint=m.tint,triangle_budget=m.limit)

def verify(records):
    assert {e['id'] for e in records}<={p.stem for p in (ROOT/'export').glob('*.fbx')}
    for e in records:
        reset()
        bpy.ops.import_scene.fbx(filepath=str(ROOT/e['files']['fbx']))
        parts={o.name:o for o in bpy.context.selected_objects}
        assert parts.keys()==e['objects'].keys()
        for r,o in parts.items():
            info=e['objects'][r]
            assert (o.matrix_world.translation-V(info['origin_studs'])).length<.0002
            assert all(abs(o.matrix_world[i][j]-(i==j))<.0002 for i in range(3) for j in range(3))
            assert min(o.dimensions)>.01,(e["id"],r,o.dimensions)
            data=o.data
            data.calc_loop_triangles()
            assert len(data.loop_triangles)==len(data.polygons)==info['triangles']
            bad=[p.index for p in data.polygons if p.area<1.e-8]
            assert not bad,(e['id'],r,bad)
            assert not data.uv_layers and not any(n.type=='TEX_IMAGE' for mat in data.materials if mat and mat.use_nodes for n in mat.node_tree.nodes)
            col=data.color_attributes['Col']
            assert len(col.data)>0
            if r==T:assert all(max(v.color_srgb[:3])-min(v.color_srgb[:3])<.005 for v in col.data)
        if e['id']=='event_stage':
            # Check every upwards-facing deck triangle, including the flush inserts.
            deck=0
            for o in parts.values():
                for tri in o.data.polygons:
                    if tri.normal.z>.999:
                        assert all(abs(o.data.vertices[i].co.z-.72)<.0001 for i in tri.vertices)
                        deck+=tri.area
            assert abs(deck-16*14.53**2*sin(tau/32))<.01,deck
        b=bounds(parts.values())
        assert all(abs(v-w)<.0002 for k,values in b.items() for v,w in zip(values,e['bounds_studs'][k]))
        assert sum(v['triangles'] for v in e['objects'].values())<e['triangle_budget']
        if e['id'].startswith('giant_geode'):
            assert e['footprint_studs']==[18,18]
            assert e['bounds_studs']['min']==[-9,-9,0] and e['bounds_studs']['max'][:2]==[9,9]
        print('Verified',e['id'],flush=True)
if __name__=='__main__':
    # The kit's manifest also lists the Star Beacon, which beacon_build.py writes.
    path=ROOT/'manifest.json'
    beacon=lambda e:e['id'].startswith('beacon_')
    if 'verify' not in sys.argv:
        models=[*[meteor(i) for i in range(4)],*[geode(i) for i in (1,2,3)],stage(),marker()]
        records=[export(m) for m in models]
        others=[e for e in json.loads(path.read_text())['assets'] if beacon(e)] if path.exists() else []
        path.write_text(json.dumps(dict(units='studs',front='-Y',up='+Z',assets=others+records),indent=2)+'\n')
    verify([e for e in json.loads(path.read_text())['assets'] if not beacon(e)])
