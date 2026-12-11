"""Round-trip checks on the rock and the plants."""
from mesh import *
from stone import clip

def read(entry,ext):
    reset()
    path=str(ROOT/entry['files'][ext])
    if ext=='fbx':
        bpy.ops.import_scene.fbx(filepath=path)
    else:
        bpy.ops.import_scene.gltf(filepath=path)
    return {o.name:o for o in bpy.context.scene.objects}

def outline(pts,axis,level):
    return {tuple(round(p[i],3) for i in range(3) if i!=axis) for p in pts if abs(p[axis]-level)<.00015}

def verify(entries):
    walls={}
    for e in entries:
        for ext in ('fbx','glb'):
            objs=read(e,ext)
            assert objs.keys()==e['objects'].keys(),(e['id'],ext,objs.keys())
            pts=[]
            for role,obj in objs.items():
                spec=e['objects'][role]
                assert (obj.matrix_world.translation-Vector(spec['origin_studs'])).length<.00015,(e['id'],role,'pivot')
                mesh=obj.data
                assert all(len(p.vertices)==3 and p.area>1e-10 for p in mesh.polygons),(e['id'],role,'degenerate')
                assert len(mesh.polygons)==spec['triangles']
                assert len(mesh.color_attributes)==1
                col=mesh.color_attributes[0]
                assert len(col.data)>0
                if role=='Tint':
                    values=[d.color_srgb[:3] for d in col.data]
                    assert all(max(v)-min(v)<.0005 for v in values) and max(v[0] for v in values)-min(v[0] for v in values)>.08
                points=[obj.matrix_world@v.co for v in mesh.vertices]
                pts.extend(points)
                if e['id']=='prism_arch':
                    for p in mesh.polygons:
                        triangle=[points[i] for i in p.vertices]
                        for distance in (lambda p:p.x+4,lambda p:4-p[0],lambda p:p[2]+.001,lambda p:10-p[2]):
                            triangle=clip(triangle,distance)
                        assert not triangle,'arch opening'
            assert sum(s['triangles'] for s in e['objects'].values())<=e['triangle_budget'],(e['id'],'budget')
            for k,fn in (('min',min),('max',max)):
                for i,v in enumerate(e['bounds_studs'][k]):
                    assert abs(fn(p[i] for p in pts)-v)<.0002,(e['id'],ext,k,i)
            if ext!='fbx':
                continue
            lo=e['bounds_studs']['min']
            hi=e['bounds_studs']['max']
            if e['id'].startswith('rock_wall'):
                walls[e['id']]={ax:([p.copy() for p in pts if abs(p[ax]-lo[ax])<.0001],
                                     [p.copy() for p in pts if abs(p[ax]-hi[ax])<.0001]) for ax in (0,2)}
                assert abs(hi[1])<.0001
            if e['id']=='ledge_trim':
                for role,obj in objs.items():
                    pp=[obj.matrix_world@v.co for v in obj.data.vertices]
                    assert outline(pp,0,-2)==outline(pp,0,2)
        print('Verified FBX and GLB:',e['id'],flush=True)
    for name,first in walls.items():
        for other,second in walls.items():
            for ax in (0,2):
                delta=Vector((24,0,0) if ax==0 else (0,0,21))
                left=first[ax][1]
                right=[p+delta for p in second[ax][0]]
                for side,match in ((left,right),(right,left)):
                    assert all(min((p-q).length for q in match)<.0001 for p in side),(name,other,ax)
    print('All eight horizontal/vertical wall combinations, and the ledge ends match.',flush=True)
