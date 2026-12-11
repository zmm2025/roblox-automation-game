"""Round-trip checks on the exported triangles in Blender coordinates."""
from collections import Counter
from math import hypot, radians
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from core import ROOT, FIRST_INTAKE, mesh


def load(path):
    mesh.reset()
    if path.suffix == ".fbx":
        bpy.ops.import_scene.fbx(filepath=str(path))
    else:
        bpy.ops.import_scene.gltf(filepath=str(path))
    return {ob.name:ob for ob in bpy.context.scene.objects if ob.type=="MESH"}


def coords(ob):
    return [ob.matrix_world @ v.co for v in ob.data.vertices]


def key(v):
    return tuple(round(float(c),3) for c in v)


def mouth(objs):
    """Lower shell, jambs and the actual colour of every original throat triangle."""
    geom=Counter()
    for role in ("Body","Glow"):
        ob=objs[role]
        pts=coords(ob)
        col=ob.data.color_attributes.active_color
        for face in ob.data.polygons:
            corners=[pts[i] for i in face.vertices]
            if max(p.z for p in corners) < 5.48-.001:
                geometry=tuple(sorted(key(p) for p in corners))
                color=tuple(round(255*v) for v in col.data[face.loop_start].color_srgb[:3])
                geom[(role,geometry,color)]+=1
    return geom


def join(ob,z):
    """End edges with the paint and normal of each outward-facing side."""
    pts=coords(ob)
    edges={}
    colors=ob.data.color_attributes.active_color
    for face in ob.data.polygons:
        vs=[pts[i] for i in face.vertices]
        endpoints=[p for p in vs if abs(p.z-z)<.0002]
        if len(endpoints)==2:
            edge=tuple(sorted(key(p.xy) for p in endpoints))
            edges[edge]=(key(face.normal),key(colors.data[face.loop_start].color_srgb[:3]))
    return edges


def clearance(objects):
    def tree(ob, turn):
        mat=ob.matrix_world @ Matrix.Rotation(radians(turn),4,"Z")
        return BVHTree.FromPolygons([mat @ v.co for v in ob.data.vertices],
                                    [p.vertices[:] for p in ob.data.polygons], all_triangles=True)
    fixed=[tree(ob,0) for role,ob in objects.items() if role!="Spin"]
    for angle in range(360):
        spinner=tree(objects["Spin"],angle)
        assert all(not spinner.overlap(other) for other in fixed),("Spin touches fixed mesh",angle)


def verify(entries):
    original=load(FIRST_INTAKE)
    old_mouth=mouth(original)
    assert old_mouth and abs(max(v.z for v in coords(original["Spin"]))-14)<.0002
    # Intersect the old physical mouth with the footprint's front plane at deck height.
    points=coords(original["Body"])
    lips={key(p) for p in points if abs(p.z-.74)<.0002 and abs(p.y+4)<.0002}
    assert {p[0] for p in lips if abs(p[0])<3}=={-2.025,2.025}, lips
    seams={}
    for e in entries:
        name=e["id"]
        assert e["footprint_studs"]==[16,8]
        for ext in ("fbx","glb"):
            objects=load(ROOT/e["files"][ext])
            assert objects.keys()==e["objects"].keys()
            points=[]
            total=0
            clearances=[]
            for role,ob in objects.items():
                spec=e["objects"][role]
                data=ob.data
                assert len(data.polygons)==spec["triangles"]
                assert all(len(f.vertices)==3 and f.area>1e-10 for f in data.polygons),(name,role,"degenerate")
                assert len(data.color_attributes)==1
                if role=="Glow":
                    assert all(min(c.color_srgb[:3])>.999 for c in data.color_attributes[0].data)
                origin=Vector(spec["origin_studs"])
                assert (ob.matrix_world.translation-origin).length<.0003
                vs=coords(ob)
                points.extend(vs)
                total+=len(data.polygons)
                if role=="Spin":
                    assert (ob.matrix_world.to_3x3()@Vector(spec["spin_axis_local"])-Vector((0,0,1))).length<.0001
                    radius=max(hypot(p.x-origin.x,p.y-origin.y) for p in vs)
                    clearances.append(4+origin.y-radius)
                    assert origin.y-radius >= -4.0001 and abs(origin.x)+radius<8.0001
                else:
                    clearances.append(4+min(p.y for p in vs))
                    assert min(p.y for p in vs)>=-4.0001 and max(abs(p.x) for p in vs)<8.0001
            assert total<=e["triangle_budget"],(name,total)
            for label,fn in (("min",min),("max",max)):
                for i,value in enumerate(e["bounds_studs"][label]):
                    assert abs(fn(p[i] for p in points)-value)<.0002,(name,ext,label,i)
            if ext=="fbx":
                if "Spin" in objects:
                    clearance(objects)
                if name=="core_intake":
                    assert mouth(objects)==old_mouth, "Front triangles differ from the first intake"
                    assert e["front_edge_entry_positions_studs"]==[[0,-4,.74]]
                    seams["intake"]=join(objects["Body"],14)
                if name=="core_column":
                    assert e["stack_height_studs"]+e["intake_join_z_studs"]==e["floor_pitch_studs"]==48
                    seams["lower"]=join(objects["Body"],0)
                    seams["upper"]=join(objects["Body"],34)
                if name in ("core_crown","core_drill_tip"):
                    seams[name]=join(objects["Body"],0)
            print(name,ext,total,"triangles; full-turn front clearance",round(min(clearances),4),flush=True)
    assert len(seams["lower"])==12
    assert all(profile==seams["lower"] for profile in seams.values()), "Joint edges, normals or paint differ"
    print("All five mating profiles match. Preserved",sum(old_mouth.values()),"lower intake triangles.",flush=True)
