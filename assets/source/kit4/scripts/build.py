import sys
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from machines import generator,sorter,tube_end
from cargo import IDS,item
from caves import node,lava,storm,starhero
from walls import wall,ledge
from forms6 import *
ROLES={'Body':'static vertex-painted mesh','Body2':'continuous cargo tube glazing','Spin':'turbine rotor','Tint':'painted neutral for runtime tint','Glow':'vertex-painted neon','Bob':'suspended star and splinters'}
def bounds(objects):
    pts=[o.matrix_world@v.co for o in objects for v in o.data.vertices]
    lo,hi=([f(p[i] for p in pts) for i in range(3)] for f in (min,max))
    return {'min':lo,'max':hi,'size':[v-u for u,v in zip(lo,hi)]}
def export(a):
    reset()
    a.finish()
    if 'Body2' in a.objects:
        glazing=kit.surface().copy()
        glazing.name='Clear vertex-painted glazing'
        glazing.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value=.20
        glazing.diffuse_color=(1,1,1,.20)
        a.objects['Body2'].data.materials[0]=glazing
    for o in a.objects.values(): o.select_set(True)
    path=ROOT/'export'/a.name
    bpy.ops.export_scene.fbx(filepath=str(path.with_suffix('.fbx')),use_selection=True,object_types={'MESH'},axis_forward='-Z',axis_up='Y',add_leaf_bones=False,colors_type='SRGB',bake_anim=False,apply_unit_scale=True,apply_scale_options='FBX_SCALE_UNITS',mesh_smooth_type='FACE')
    b=bounds(a.objects.values())
    roles={}
    for r,ob in a.objects.items():
        info=dict(triangles=len(ob.data.polygons),role=ROLES[r],origin_studs=[round(v,5) for v in ob.location])
        if r=='Body2':info['transparency']=.80
        if r==S:info['spin_axis_local']=[0,-1,0]
        if r=='Bob':
            info.update(bob_axis_local=[0,0,1],bob_offset_range_studs=[-.16*b['size'][2]/5,.16*b['size'][2]/5])
        roles[r]=info
    fp=[ceil(2*max(abs(b['min'][i]),abs(b['max'][i]))-.0001) for i in (0,1)]
    if a.name.startswith('rock_wall'):fp=[24,ceil(b['size'][1])]
    if a.name.startswith('node_'):fp=[8,8]
    count=sum(r['triangles'] for r in roles.values())
    assert count<=a.limit,(a.name,count,a.limit)
    return dict(id=a.name,files={'fbx':'export/'+a.name+'.fbx'},preview='renders/'+a.name+'.png',footprint_studs=fp,bounds_studs={k:[round(v,5) for v in values] for k,values in b.items()},objects=roles,palette=sorted(a.colors),glow_tint=a.tint,triangle_budget=a.limit,**a.meta)
def verify(entries):
    assert {e['id']+'.fbx' for e in entries}=={p.name for p in (ROOT/'export').glob('*.fbx')}
    wall_profile=None
    for e in entries:
        reset()
        bpy.ops.import_scene.fbx(filepath=str(ROOT/e['files']['fbx']))
        obs={o.name:o for o in bpy.context.selected_objects}
        assert set(obs)==set(e['objects']),(e['id'],obs)
        for name,ob in obs.items():
            spec=e['objects'][name]
            ob.data.calc_loop_triangles()
            assert spec['triangles']==len(ob.data.loop_triangles)
            assert (ob.matrix_world.translation-Vector(spec['origin_studs'])).length<.0005
            assert ob.data.color_attributes.get('Col')
            assert len(ob.data.uv_layers)==0 and all(p.area>.00000001 for p in ob.data.polygons),(e['id'],name,'degenerate or UV')
            assert all(n.type!='TEX_IMAGE' for m in ob.data.materials if m and m.use_nodes for n in m.node_tree.nodes)
            if name==T:
                assert all(max(c.color_srgb[:3])-min(c.color_srgb[:3])<.006 for c in ob.data.color_attributes['Col'].data)
            if e['id'].startswith('rock_wall_') or e['id']=='ledge_trim':
                half_width=e['tile_studs'][0]/2
                pts=[ob.matrix_world@v.co for v in ob.data.vertices]
                ends=[{(round(p.y,4),round(p.z,4)) for p in pts if abs(p.x-x)<.00005}
                      for x in (-half_width,half_width)]
                assert ends[0] and ends[0]==ends[1],(e['id'],name,'end profiles')
                if e['id'].startswith('rock_wall_'):
                    assert wall_profile is None or ends[0]==wall_profile,'wall A/B joint'
                    wall_profile=ends[0]
        b=bounds(obs.values())
        assert all(abs(v-w)<.0005 for k,values in b.items() for v,w in zip(values,e['bounds_studs'][k]))
        print('Verified',e['id'],flush=True)
def verify_edges(assets):
    def edges(a,side):
        ls=set()
        for face,c in a.faces[T]:
            for p,q in zip(face,face[1:]+face[:1]):
                if all(abs(v[0]-side)<.00005 and v[1]<-.01 for v in (p,q)):
                    ls.add(tuple(sorted((tuple(p[1:]),tuple(q[1:])))))
        return ls
    assert edges(assets[-3],-12)==edges(assets[-3],12)==edges(assets[-2],-12)==edges(assets[-2],12)
    for role in (T,G):
        faces=assets[-1].faces[role]
        ends=[{(round(y,5),round(z,5)) for f,c in faces for x,y,z in f if x==edge} for edge in (-2,2)]
        assert ends[0]==ends[1]
if __name__=='__main__':
    if '--verify-only' in sys.argv:
        verify(entries(ROOT))
        sys.exit(0)
    all_assets=[generator(),sorter(),tube_end(True),tube_end(False),*[item(n) for n in IDS],*[node(i) for i in range(3)],*[f(i) for f in (lava,storm,starhero) for i in range(3)],wall('a'),wall('b'),ledge()]
    verify_edges(all_assets)
    requested=set(sys.argv[sys.argv.index('--')+1:]) if '--' in sys.argv else set()
    assert requested<={a.name for a in all_assets}
    manifest_path=ROOT/'manifest.json'
    previous={e['id']:e for e in entries(ROOT)} if requested else {}
    records=[export(a) if not requested or a.name in requested else previous[a.name] for a in all_assets]
    verify(records)
    manifest_path.write_text(json.dumps(dict(units='studs',front='-Y',up='+Z',assets=records),indent=2)+'\n')

