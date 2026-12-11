"""Run Blender -b --python-exit-code 1 -P build_all.py, optionally -- drill."""
import json
import sys
import importlib
from pathlib import Path

sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from kit import *
from trays import cell_centres, DECK

IDS=('drill','belt_straight','belt_corner','forge','core_intake','node_sunstone',
     'item_sunstone_ore','item_sunstone_bar')
VIEWS={'drill':(.29,-1,.39),'belt_straight':(.62,-1,.90),'belt_corner':(.62,-1,1.1),
       'core_intake':(.56,-1,.50),'node_sunstone':(.65,-1,.68),
       'item_sunstone_ore':(.60,-1,.55),'item_sunstone_bar':(.60,-1,.65)}
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
ids=[i for i in args if i in IDS] if args else IDS
(ROOT/'renders').mkdir(exist_ok=True)
entries=[]
for name in ids:
    reset()
    kit=importlib.import_module(name).build()
    for role,obj in kit.objects.items():
        mesh=obj.data
        assert mesh.color_attributes.active_color.name=='Col'
        assert all(len(poly.vertices)==3 for poly in mesh.polygons)
        if role=='Glow':
            assert all(min(c.color_srgb)>.999 for c in mesh.color_attributes['Col'].data)
        bm=bmesh.new()
        bm.from_mesh(mesh)
        assert all(e.is_manifold and e.is_contiguous for e in bm.edges),(name,role,'open edge')
        assert all(face.calc_area()>1e-10 for face in bm.faces),(name,role,'degenerate')
        assert bm.calc_volume(signed=True)>0,(name,role,'winding')
        bm.free()
        if role.startswith('Spin'):
            assert (obj.location-Vector(kit.origins[role])).length<1e-5
            assert (obj.matrix_world.to_3x3()@Vector((0,0,1))-Vector((0,0,1))).length<1e-5
            # The top or bottom circular seat is centered on the local spindle.
            axes_seated=False
            for z in (min(v.co.z for v in mesh.vertices),max(v.co.z for v in mesh.vertices)):
                seat=[v.co for v in mesh.vertices if abs(v.co.z-z)<1e-5]
                if (sum((v.xy for v in seat),Vector((0,0)))/len(seat)).length<.002:
                    axes_seated=True
            assert axes_seated,(name,role,'off-center spindle')
    entry=export(kit)
    if name in ('drill','forge'):
        entry.update(output_cells_x_studs=cell_centres(kit.footprint[0]),tray_deck_z_studs=DECK)
    assert abs(entry['bounds_studs']['min'][2])<.001
    for axis,width in enumerate(kit.footprint):
        assert entry['bounds_studs']['min'][axis]>=-width/2-.001,(name,'footprint')
        assert entry['bounds_studs']['max'][axis]<=width/2+.001,(name,'footprint')
    total=sum(o['triangles'] for o in entry['objects'].values())
    limit=300 if name.startswith('belt') else 120 if name.startswith('item') else 600 if name.startswith('node') else 3000 if name=='core_intake' else 1500
    print('TRIANGLES',name,total,limit,flush=True)
    assert total<=limit,(name,total,limit)
    entries.append(entry)
    preview_colors(kit)
    render(ROOT/'renders'/(name+'.png'),kit.objects.values(),VIEWS.get(name,(.65,-1,.53)))
if entries:
    manifest=ROOT/'manifest.json'
    existing=json.loads(manifest.read_text())['assets'] if args and manifest.exists() else []
    by_id={a['id']:a for a in existing+entries}
    manifest.write_text(json.dumps(dict(units='studs',front='-Y',up='+Z',
        assets=[by_id[name] for name in IDS if name in by_id]),indent=2)+'\n')
if not args or 'group' in args:
    from group import hero
    hero()


