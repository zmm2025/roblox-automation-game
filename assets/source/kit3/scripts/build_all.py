"""Run with Blender -b --python-exit-code 1 -P build_all.py [-- models verify renders group <ids>]."""
import json
import sys
from pathlib import Path

sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from mesh import *
import core
from stone import wall, pillar, boulder, stalactites, ledge
from flora import sunstones, prisms, arch, glowcap, shelf, lantern


def core_entry(make):
    reset()
    model=make()
    footprint=model.meta.pop('footprint_studs')
    return dict(export(model.finish()),footprint_studs=footprint)


def entry(asset):
    reset()
    return export(asset.finish())


def build():
    for folder in ('export','renders'):
        (ROOT/folder).mkdir(exist_ok=True)
    args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    stages=set(args) or {'models','verify','renders','group'}
    path=ROOT/'manifest.json'
    if 'models' in stages:
        entries=[core_entry(make) for make in (core.column,core.intake,core.tip,core.crown)]
        entries+=[entry(a) for a in (wall('a'),wall('b'),pillar(),*[boulder(i) for i in range(3)],
            stalactites(),ledge(),*[sunstones(i) for i in range(3)],*[glowcap(i) for i in range(3)],
            shelf(),*[prisms(i) for i in range(3)],arch(),lantern())]
        for e in entries:
            print('Budget',e['id'],sum(v['triangles'] for v in e['objects'].values()),e['triangle_budget'],flush=True)
        path.write_text(json.dumps(dict(units='studs',front='-Y',up='+Z',assets=entries),indent=2)+'\n')
    entries=json.loads(path.read_text())['assets']
    cores=[e for e in entries if e['id'].startswith('core_')]
    rocks=[e for e in entries if e not in cores]
    if 'verify' in stages:
        from verify import verify
        from verify_core import verify as verify_core
        verify(rocks)
        verify_core(cores)
    if 'renders' in stages or 'group' in stages:
        from photos import products,groups
        from review import render
        names={e['id'] for e in entries}
        if 'renders' in stages:
            products(rocks,(stages&names) or names)
            render(cores,stages&names)
        if 'group' in stages:
            groups(rocks,stages)
            render(cores,{'group_core'})


if __name__=='__main__':
    build()
