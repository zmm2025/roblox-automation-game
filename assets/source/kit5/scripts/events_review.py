"""Render from FBX. Pass individual asset IDs or group names after -- to select plates."""
import sys,json
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from props import *
import photos
from photos import block

entries=[e for e in json.loads((ROOT/'manifest.json').read_text())['assets'] if not e['id'].startswith('beacon_')]
def review():
    s=photos.Set()
    for folder in (SOURCE/'kit4',ROOT):
        for e in json.loads((folder/'manifest.json').read_text())['assets']:
            s.catalog[e['id']]=(folder,e)
    return s
def capsule(x,y,z):
    a=Model('Scale',300)
    a.drum(B,[(0,.04),(.17,.53),(.50,.80),(.86,.84),(4.14,.84),(4.50,.80),(4.83,.53),(5,.04)],
            [white,white,white,gold,white,white,white],n=12)
    a.finish()
    ob=a.objects[B]
    ob.location+=V((x,y,z))
    ob.name='5 stud capsule'
    bpy.context.view_layer.update()
    return [ob]
def floor(w,d):
    # Match Kit 3's Sunstone room, including its bevel and layer rock tint.
    pal=photos.palettes()[0]
    block('Cave floor',(0,0,-1.35),(w,d,2.70),pal['floor'],.48)
    block('Exposed rock',(0,0,-3.25),(w-.65,d-.55,2.65),pal['rock'],.82)
def render(name,obs,view,w,h,margin=1.13):
    kit.render(ROOT/'renders'/(name+'.png'),obs,view,w,h,margin)
    print('Done',name,flush=True)
def groups(name):
    s=review()
    if name=='group_geode':
        obs=[]
        for j in range(3):
            x=(j-1)*31.6
            obs+=s.put('event_stage',(x,0,0),rock='#FF3F94',power=.77)
            obs+=s.put('giant_geode_'+str(j+1),(x,0,.72),power=.64)
            obs+=capsule(x-9.4,-6.75,.72)
        render(name,obs,(0,-1,.49),2220,810,1.064)
    if name=='group_meteors':
        floor(55,40)
        obs=s.put('node_sunstone',(-11.8,.3,0))
        obs+=capsule(-5.93,-.2,0)
        for i,(x,y) in enumerate([(-2.55,-.12),(2.45,0),(10.6,.32)]):
            obs+=s.put('meteor_'+'sml'[i],(x,y,0),rock='#FFCE22',power=1.1)
        render(name,obs,(.035,-1,.64),1800,655,1.12)
    if name=='hyper_vein':
        floor(38,36)
        obs=s.put('node_sunstone',(-5.2,0,0))
        obs+=s.put('node_sunstone',(5.2,0,0))
        obs+=s.put('hyper_vein_fx',(5.2,0,0),rock='#FFAB18',power=.86)
        render(name,obs,(.13,-1,.49),1480,840,1.17)
def product(name):
    s=review()
    tint=('#FF408E' if name=='event_stage' else '#FFB723' if name=='hyper_vein_fx' else '#36FFE8')
    obs=s.put(name,rock=tint,power=.61 if name.startswith('giant') else .92)
    view=(.28,-1,.58)
    if name.startswith('giant'):view=(.275,-1,.43)
    if name=='meteor_falling':view=(.39,-1,.18)
    if name=='event_stage':view=(.35,-1,1.05)
    if name=='hyper_vein_fx':view=(.16,-1,.42)
    render(name,obs,view,850,850,1.16)
if __name__=='__main__':
    targets=set(sys.argv[sys.argv.index('--')+1:]) if '--' in sys.argv else set()
    for name in ['group_geode','group_meteors','hyper_vein']:
        if not targets or name in targets:groups(name)
    for e in entries:
        if not targets or e['id'] in targets:product(e['id'])
