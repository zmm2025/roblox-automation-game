"""Blender 4.3 background. Run with -- verify to check the exported meshes."""
import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))
import json
from upgrades import hardware
import bpy
from mesh import reset
from castings import *


def models():
    for name in PAINT:
        yield machine(name)
        if name not in ('core_intake','cash_portal'):
            for tier in (2,3):
                yield hardware(name,tier)
    yield signal(False)
    yield signal(True)
    yield shutter()


def export(a):
    reset()
    a.finish()
    for ob in a.objects.values():
        ob.select_set(True)
    path = 'export/'+a.name+'.fbx'
    (ROOT/'export').mkdir(exist_ok=True)
    bpy.ops.export_scene.fbx(filepath=str(ROOT/path),use_selection=True,object_types={'MESH'},
        axis_forward='-Z',axis_up='Y',add_leaf_bones=False,colors_type='SRGB',bake_anim=False,
        apply_unit_scale=True,apply_scale_options='FBX_SCALE_UNITS',mesh_smooth_type='FACE')
    parts = {role:dict(triangles=len(ob.data.polygons),origin_studs=[round(v,5) for v in ob.location])
             for role,ob in a.objects.items()}
    if S in parts:
        parts[S]['spin_axis_local'] = [0,-1,0] if a.name.startswith('generator') else [0,0,1]
    if 'Bob' in parts:
        parts['Bob'].update(bob_axis_local=[0,0,1],bob_offset_range_studs=[-1.56,0])
    pts = [ob.matrix_world@v.co for ob in a.objects.values() for v in ob.data.vertices]
    lo,hi = ([round(fn(p[i] for p in pts),5) for i in range(3)] for fn in (min,max))
    bounds = dict(min=lo,max=hi,size=[round(y-x,5) for x,y in zip(lo,hi)])
    return dict(id=a.name,files={'fbx':path},objects=parts,bounds_studs=bounds,
                glow_tint=a.tint,triangle_budget=a.limit,**a.meta)


def verify(e):
    reset()
    bpy.ops.import_scene.fbx(filepath=str(ROOT/e['files']['fbx']))
    parts = {o.name:o for o in bpy.context.selected_objects}
    assert parts.keys()==e['objects'].keys()
    triangles = 0
    areas = {}
    for role,ob in parts.items():
        data = ob.data
        assert not data.uv_layers and data.color_attributes['Col']
        spec = e['objects'][role]
        assert (ob.matrix_world.translation-Vector(spec['origin_studs'])).length<.0002
        assert len(data.polygons)==spec['triangles']
        assert min(p.area for p in data.polygons)>1e-8,(e['id'],role)
        triangles += len(data.polygons)
        areas[role] = sum(p.area for p in data.polygons)
    print(e['id'],triangles,e['bounds_studs']['size'],'Glow %.2f%%'%(100*areas.get(G,0)/sum(areas.values())),flush=True)
    assert triangles<=e['triangle_budget'],e['id']
    if 'tray_deck_z_studs' in e:
        assert e['bounds_studs']['min'][2]==0
        assert all(abs(v)<=s/2+.0001 for key in ('min','max') for v,s in
                   zip(e['bounds_studs'][key], e['footprint_studs']))
        if e['id']=='core_intake_rollers':
            assert e['bounds_studs']['max'][2]==14
        # Check actual roller crowns and rail tips on every exposed grid edge.
        verts = {tuple(round(v,3) for v in p.co) for p in parts[B].data.vertices}
        w,d = e['footprint_studs']
        for side in range(4):
            if (side and e['id']=='drill_rollers') or (side==2 and w==16):
                continue
            length,across = (w,d) if side%2==0 else (d,w)
            for x in range(2-length//2,length//2,4):
                m = transform(rz=side*pi/2) @ transform(x,-across/2)
                for s in (-1,1):
                    for pt in [(s*1.51,0,.74),(s*1.61,0,1.01),(s*1.51,0,.93),(s*1.23,.13,DECK_Z)]:
                        assert tuple(round(v,3) for v in m@Vector(pt)) in verts,(e['id'],side,x,pt)


path = ROOT/'manifest.json'
if 'verify' not in sys.argv:
    # Re-export individual pieces without changing the other approved FBX files.
    only = set(sys.argv[sys.argv.index('--')+1:]) if '--' in sys.argv else set()
    old = {e['id']:e for e in json.loads(path.read_text())['assets']} if only else {}
    records = [export(a) if not only or a.name in only else old[a.name] for a in models()]
    assert only.issubset({e['id'] for e in records})
    path.write_text(json.dumps(dict(units='studs',front='-Y',up='+Z',assets=records),indent=2)+'\n')
for entry in json.loads(path.read_text())['assets']:
    verify(entry)
