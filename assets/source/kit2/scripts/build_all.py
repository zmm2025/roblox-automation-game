"""Run with Blender -b --python-exit-code 1 -P build_all.py [-- ids | group]."""
import importlib
import json
import sys
from pathlib import Path

sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from forms import *
from trays import cell_centres, DECK

IDS='belt_corner_left splitter bridge lift_base lift_segment lift_top cracker crafter cash_portal player_pad node_glowspore node_geode node_prism item_glowspore_ore item_glowglass item_geode item_gem_round item_gem_emerald item_gem_heart item_prism_ore item_prism_lens item_solar_crown item_prism_lantern pickaxe'.split()
VIEWS={'cracker':(.48,-1,.39),'crafter':(.61,-1,.49),'cash_portal':(.48,-1,.42),
       'player_pad':(.47,-1,1.15),'bridge':(.85,-1,.49),'splitter':(.42,-1,1.23),
       'belt_corner_left':(.62,-1,1.1),'item_gem_round':(.48,-1,.66),
       'item_gem_emerald':(.61,-1,.86),'pickaxe':(.52,-1,.26)}


def verify(asset):
    name=asset.name
    total=0
    for role,obj in asset.objects.items():
        mesh=obj.data
        assert mesh.color_attributes.active_color.name=='Col'
        assert all(len(f.vertices)==3 for f in mesh.polygons)
        assert (obj.location-Vector(asset.origins.get(role,(0,0,0)))).length<1e-5
        assert (obj.matrix_world.to_3x3()@Vector((0,0,1))-Vector((0,0,1))).length<1e-5
        if role=='Glow':
            assert all(min(c.color_srgb)>.999 for c in mesh.color_attributes['Col'].data)
        bm=bmesh.new()
        bm.from_mesh(mesh)
        bad=sum(not e.is_manifold or not e.is_contiguous for e in bm.edges)
        assert not bad,(name,role,'bad edges',bad)
        assert all(f.calc_area()>1e-10 for f in bm.faces),(name,role,'degenerate')
        assert bm.calc_volume(signed=True)>0
        bm.free()
        total+=len(mesh.polygons)
    limit=400 if name in IDS[:6] else 120 if name.startswith('item') else 600 if name.startswith('node') else 1500
    print('AUDIT',name,total,limit,flush=True)
    assert total<=limit,(name,total,limit)
    pts=[o.matrix_world@v.co for o in asset.objects.values() for v in o.data.vertices]
    for i,w in enumerate(asset.footprint):
        assert max(abs(p[i]) for p in pts)<=w/2+.0001,(name,'footprint',i)
    if name!='pickaxe':
        assert abs(min(p.z for p in pts))<.0001,(name,'ground')
    if name.startswith('item'):
        assert max(p.z for p in pts)<=1.8001


args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
manifest=ROOT/'manifest.json'
entries={v['id']:v for v in json.loads(manifest.read_text())['assets']} if manifest.exists() else {}
if 'check' in args:
    errors=[]
    for name in [n for n in args if n in IDS] or IDS:
        reset()
        try:
            verify(importlib.import_module(name).build())
        except Exception as e:
            errors.append((name,repr(e)))
    if errors:
        raise ValueError(errors)
    sys.exit(0)
for name in IDS if not args else [x for x in args if x in IDS]:
    reset()
    a=importlib.import_module(name).build()
    verify(a)
    entries[name]=export(a)
    if name=='bridge':
        entries[name]['port_deck_z_studs']={'back':.74,'front':.74,'left':3.95,'right':3.95}
        entries[name]['upper_belt_base_offset_studs']=3.21
        entries[name]['minimum_clearance_above_lower_rail_studs']=2.20
    if name in ('cracker','crafter'):
        entries[name].update(output_cells_x_studs=cell_centres(a.footprint[0]),tray_deck_z_studs=DECK)
    preview_colors(a)
    render(ROOT/'renders'/(name+'.png'),a.objects.values(),VIEWS.get(name,(.56,-1,.58)))
    manifest.write_text(json.dumps(dict(units='studs',front='-Y',up='+Z',
        assets=[entries[n] for n in IDS if n in entries]),indent=2)+'\n')
if not args or 'group' in args:
    from group import build_groups
    build_groups()
