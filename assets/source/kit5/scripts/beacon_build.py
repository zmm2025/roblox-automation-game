"""Build and round-trip the three Star Beacon FBXs in Blender 4.3."""
from math import ceil, cos, sin, pi, tau
from pathlib import Path
import json
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(REPO / "assets/source/kit3/scripts"))
from mesh import Model, ring

from kit import FRAME as INK, WHITE, CYAN, GOLD
from core import SHADOW as BLUE, STEEL, SILVER, HONEY as BRONZE, CREAM as LIGHT
ICE, MINT, ROSE = "#BEFFF1", "#5AF9CF", "#FF9FCB"
JOIN = 4.36
GREYS = ["#FFFFFF", "#DEDEDE", "#F6F6F6", "#CBCBCB"]


def radial(angle, radius, tangent, z):
    return (radius*cos(angle)-tangent*sin(angle), radius*sin(angle)+tangent*cos(angle), z)


def shoe(m, angle, levels, paints):
    loops = []
    for z, inner, outer, width in levels:
        profile = [(inner, -width), (outer-.28, -width), (outer, -width*.64),
                   (outer, width*.64), (outer-.28, width), (inner, width)]
        loops.append([radial(angle, r, t, z) for r, t in profile])
    m.loft("Body", loops, paints)


def base():
    m = Model("beacon_base", 650, "#FFFFFF", stack_height_studs=7)
    m.drum("Body", [(0,5.45),(.42,5.95),(1.05,5.95),(1.51,5.95),
                    (1.91,5.26),(3.64,5.26),(4.02,5.85),(4.93,5.85),
                    (5.40,5.46),(6.42,JOIN),(7,JOIN)],
           [STEEL,INK,GOLD,WHITE,BLUE,STEEL,GOLD,WHITE,BLUE,STEEL], n=8)
    m.loft("Tint",[ring(8,5.33,2.12),ring(8,5.33,3.47)],[GREYS])
    for i in range(4):
        a = i*pi/2
        shoe(m, a, [(0,3.46,5.84,1.29),(.58,3.46,6.18,1.39),
                    (1.49,3.46,6.18,1.39),(3.94,3.5,5.74,1.07)],
             [STEEL, BLUE, [BRONZE,GOLD,BLUE,GOLD,BRONZE,INK]])
        lens = [radial(a,r,t,z) for r,t,z in
                        [(6.19,0,1.64),(6.05,.59,2.57),(5.84,0,3.78),(6.05,-.59,2.57)]]
        m.loft("Glow", [[radial(a,5.46,0,2.57)],lens,[radial(a,6.28,0,2.57)]],
               [CYAN,[ICE,CYAN,MINT,CYAN]])
    return m


def segment():
    m = Model("beacon_segment", 245, "#FFFFFF", stack_height_studs=16, tile_studs=[0,0,16])
    # The horizontal flats mate at the same octagonal steel seat on all three parts.
    m.drum("Body", [(0,JOIN),(.48,JOIN),(1.03,5.34),(2.18,5.34),(2.81,3.67)],
           [STEEL, WHITE, GOLD, BLUE], n=8)
    m.drum("Body", [(13.27,5.48),(15.39,JOIN),(16,JOIN)], [WHITE,STEEL], n=8)
    m.drum("Glow",[(2.55,3.78),(13.41,3.78)],[CYAN],n=8)
    # Four broad, tier-coloured jaws leave a window on each cardinal face.
    for i in range(4):
        a = pi/4 + i*pi/2
        rows=[]
        for z,r,w in [(2.10,4.66,1.14),(5.03,5.42,1.55),(13.44,4.59,1.31)]:
            rows.append([radial(a,x,t,z) for x,t in [(3.11,0),(r,-w),(r,w)]])
        m.loft("Tint",rows,[["#A8A8A8","#EEEEEE","#C0C0C0"],["#989898","#FFFFFF","#CDCDCD"]])
    # Follow the two flats of the window with a raised, upward-pointing enamel V.
    for a in [-pi/2,pi/2]:
        def mark(t,z,depth):
            return radial(a,3.78-abs(t)*.414214+depth,t,z)
        def outline(d):
            return [mark(t,z,d) for t,z in [(-1.95,7.13),(0,8.28),(1.95,7.13),
                                             (1.95,7.98),(0,9.13),(-1.95,7.98)]]
        m.loft("Body",[outline(-.19),outline(.26)],[BLUE],cap=WHITE)
    return m


def star():
    m = Model("beacon_star", 450, "#FFFFFF")
    center = 10.25
    m.pivots.update(Spin=(0,0,center), Bob=(0,0,6.0))
    m.drum("Body", [(0,JOIN),(.42,JOIN),(.91,5.25),(1.99,5.25),(2.32,4.61),
                    (2.79,2.25),(3.05,1.72)], [STEEL,WHITE,GOLD,WHITE,BLUE,STEEL], n=8)
    m.drum("Glow", [(3.01,1.70),(3.63,1.47),(5.06,0)], [CYAN,ICE], n=8)
    for i in range(4):
        a = i*pi/2 + pi/4
        root = [radial(a,r,t,z) for r,t,z in [(2.81,-1.18,2.30),(4.95,0,1.75),
                                               (2.81,1.18,2.30),(2.10,0,2.61)]]
        m.loft("Body",[root,[radial(a,4.44,.17,4.16)]],[[GOLD,LIGHT,BRONZE,GOLD]])
    # Each of the four faces has two projecting rays and a raised central jewel.
    def square(r,z):
        return ring(4,r,center+z,angle=pi/4)
    shoulder, waist, hip = square(2.46,1.66), square(3.30,-.70), square(2.05,-2.15)
    m.loft("Spin", [shoulder,[(0,0,16.5)]], [[LIGHT,"#FFF4B4","#FFF9DF","#FFD56D"]], bottom=False)
    m.loft("Spin", [[(0,0,center-3.20)],hip], [[ROSE,"#FFBA71","#FFA7A3",GOLD]], top=False)
    for i in range(4):
        j=(i+1)%4
        a=(i+1)*pi/2
        high=radial(a,6.84,0,center+2.02)
        low=radial(a,4.42,0,center-4.65)
        glint=radial(a,3.99,0,center-.34)
        def inset(v,f):
            return tuple(Vector(glint).lerp(Vector(v),f))
        upper,lower=inset(high,.59),inset(low,.44)
        for k,side in ((i,-1),(j,1)):
            def triangle(p,q,r,c):
                m.face("Spin",[p,q,r] if side==1 else [r,q,p],c)
            triangle(waist[k],shoulder[k],high, "#FFF6A4" if side==1 else "#FFBB34")
            triangle(hip[k],waist[k],low, "#FFC441" if side==1 else "#FF89BF")
            edge=inset(waist[k],.55)
            for p,q,u,v,c,d in [
                (waist[k],high,edge,upper,"#FF94C9" if side==1 else "#FFD54B",ICE if side==1 else "#FFFDE2"),
                (low,waist[k],lower,edge,"#FFF2B4" if side==1 else "#FFB9DB","#FFFFFF" if side==1 else "#A8FFF5")]:
                triangle(p,q,u,c)
                triangle(u,q,v,c)
                triangle(u,v,glint,d)
        m.face("Spin",[shoulder[j],shoulder[i],high],"#FFFED3")
        m.face("Spin",[hip[i],hip[j],low],"#F88866")
    # Inclined orbit, with a triangular cross section to catch the light.
    tilt=Matrix.Rotation(.23,4,"X") @ Matrix.Rotation(-.18,4,"Y")
    def orbit(r,z,angle):
        return tuple(tilt @ Vector((r*cos(angle),r*sin(angle),z)) + Vector((0,0,6)))
    rows=[[orbit(r,h,tau*i/16) for i in range(16)] for r,h in [(5.63,-.19),(6.51,0),(6.16,.52)]]
    m.loft("Tint",rows+[rows[0]],["#B6B6B6","#FFFFFF","#E6E6E6"],bottom=False,top=False)
    for i in range(5):
        a=tau*i/5+.28
        x,y,z=orbit(6.36,0,a)
        m.loft("Bob", [[(x,y,z-.64)],ring(4,.59,z,x,y,angle=a),[(x,y,z+.86)]],
               [[MINT,"#AD9EFC","#FFAAD9","#B2F4FF"],[ICE,"#FFE0F2",MINT,"#E2C4FF"]])
    return m


ROLES = dict(Body="machined casing and gold trim", Glow="vertex-painted neon",
             Tint="tier-coloured relief", Spin="gold star", Bob="orbit shards")


def bounds(objects):
    points = [o.matrix_world @ v.co for o in objects for v in o.data.vertices]
    lo = [min(p[i] for p in points) for i in range(3)]
    hi = [max(p[i] for p in points) for i in range(3)]
    return {k:[round(x,4) for x in v] for k,v in
            dict(min=lo,max=hi,size=[b-a for a,b in zip(lo,hi)]).items()}


def entry(m):
    parts = {}
    for role,o in m.objects.items():
        part = dict(triangles=len(o.data.polygons),role=ROLES[role],origin_studs=list(o.location))
        if role=="Spin":
            part["spin_axis_local"]=[0,0,1]
        if role=="Bob":
            part.update(bob_axis_local=[0,0,1],bob_offset_range_studs=[-.23,.23])
        parts[role]=part
    b=bounds(m.objects.values())
    return dict(id=m.name,files=dict(fbx=f"export/{m.name}.fbx"),preview=f"renders/{m.name}.png",
                footprint_studs=[ceil(max(abs(b["min"][i]),abs(b["max"][i]))*2) for i in range(2)],
                bounds_studs=b,objects=parts,palette=sorted(m.colors),glow_tint=m.tint,
                triangle_budget=m.limit,**m.meta)


def verify(rec):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(ROOT / rec["files"]["fbx"]),colors_type="SRGB")
    obs = {o.name:o for o in bpy.context.scene.objects}
    assert obs.keys()==rec["objects"].keys()
    assert all(abs(a-b)<.0003 for k,row in bounds(obs.values()).items()
               for a,b in zip(row,rec["bounds_studs"][k]))
    for name,o in obs.items():
        part=rec["objects"][name]
        assert (o.matrix_world.translation-Vector(part["origin_studs"])).length < .0001
        assert all(abs(v-1)<.0001 for v in o.scale) and o.matrix_world.to_quaternion().angle<.0001
        assert all(len(p.vertices)==3 and p.area>1e-7 for p in o.data.polygons)
        assert len(o.data.polygons)==part["triangles"]
        mesh=bmesh.new()
        mesh.from_mesh(o.data)
        assert all(e.is_manifold and e.is_contiguous for e in mesh.edges), (rec["id"],name)
        assert mesh.calc_volume(signed=True)>0
        mesh.free()
        if name=="Body":
            height=rec["bounds_studs"]["size"][2]
            ends={"beacon_base":[height],"beacon_segment":[0,height],"beacon_star":[0]}
            for z in ends[rec["id"]]:
                seam=[v.co for v in o.data.vertices if abs(v.co.z-z)<.0001]
                assert len(seam)==8
                assert all(min((v-Vector(p)).length for v in seam)<.0001 for p in ring(8,JOIN,z))
        col=o.data.color_attributes.active_color
        assert col and col.domain=="CORNER"
        if name=="Tint":
            assert all(max(v.color_srgb[:3])-min(v.color_srgb[:3])<.005 for v in col.data)
    count=sum(o["triangles"] for o in rec["objects"].values())
    print(rec["id"],rec["bounds_studs"]["size"],count,flush=True)
    assert count<=rec["triangle_budget"]
    return count


def main():
    entries,counts=[],[]
    for build in (base,segment,star):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        m=build().finish()
        rec=entry(m)
        bpy.ops.export_scene.fbx(filepath=str(ROOT/rec["files"]["fbx"]),object_types={"MESH"},
                                 axis_forward="-Z",axis_up="Y",add_leaf_bones=False,colors_type="SRGB",
                                 bake_anim=False,apply_unit_scale=True,apply_scale_options="FBX_SCALE_UNITS",
                                 mesh_smooth_type="FACE")
        entries.append(rec)
        counts.append(verify(rec))
    total=counts[0]+7*counts[1]+counts[2]
    assert total<=2500
    print("Tier 7 triangles:",total,flush=True)
    # The kit's manifest also lists the event props, which events_build.py writes.
    path=ROOT/"manifest.json"
    others=[e for e in json.loads(path.read_text())["assets"] if not e["id"].startswith("beacon_")] if path.exists() else []
    path.write_text(json.dumps(dict(units="studs",front="-Y",up="+Z",assets=entries+others),
                               indent=2)+"\n",encoding="utf-8")


if __name__=="__main__":
    main()

