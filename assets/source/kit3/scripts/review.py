"""Review plates use the final FBXs, one stud per Blender unit."""
import json
from math import pi
import bpy
from mathutils import Matrix, Vector
from core import ROOT, Model, mesh, WHITE
from photos import paint, block


def place(folder, name, xyz=(0,0,0)):
    entries = json.loads((folder/"manifest.json").read_text())["assets"]
    e = next(entry for entry in entries if entry["id"] == name)
    bpy.ops.import_scene.fbx(filepath=str(folder/e["files"]["fbx"]))
    obs = list(bpy.context.selected_objects)
    for ob in obs:
        role = ob.name.split(".")[0]
        ob.data.materials.clear()
        ob.data.materials.append(paint(role, e["glow_tint"] if role=="Glow" else "#FFFFFF", .65))
        ob.matrix_world = Matrix.Translation(xyz) @ ob.matrix_world
        ob.name = name+" "+role
    bpy.context.view_layer.update()
    return obs


def platform(z):
    # Gridded cutaway of the four-stud floor, open under the drill.
    for x in range(-14,18,4):
        for y in range(-14,6,4):
            if -8 < x < 8 and y > -4:
                continue
            block("Floor tile",(x,y,z-.32),(3.94,3.94,.64),
                  "#435471" if (x+y)%8 else "#475B79",.06)
    for x in (-12,12):
        block("Front beam",(x,0,z-.84),(7.9,7.9,.95),"#293652",.16)
    block("Floor beam",(0,-10,z-.84),(32,11.9,.95),"#293652",.16)
    for x in range(-16,17,4):
        back = 4 if abs(x)>=8 else -4
        block("Grid stripe",(x,(back-16)/2,z+.015),(.10,back+16,.025),"#889CB0")
    for y in range(-16,-3,4):
        block("Grid stripe",(0,y,z+.018),(32,.10,.025),"#889CB0")
    for x in (-12,12):
        for y in (0,4):
            block("Grid stripe",(x,y,z+.018),(8,.10,.025),"#889CB0")


def capsule(x,y,z):
    m=Model("Scale capsule",240)
    m.drum("Body",[(0,0),(.13,.44),(.42,.74),(.84,.84),(3.26,.84),
                    (3.55,.84),(4.16,.84),(4.58,.74),(4.87,.44),(5,0)],
           [WHITE,WHITE,WHITE,"#FF7457","#303C57","#FF7457",WHITE,WHITE,WHITE],n=12)
    ob=m.finish().objects["Body"]
    ob.data.materials[0]=paint("Body")
    ob.location=(x,y,z)


def photo(name, direction, width, height, margin=1.13):
    scene=bpy.context.scene
    scene.render.engine="CYCLES"
    scene.cycles.samples=18
    scene.cycles.use_denoising=True
    prefs=bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type="OPTIX"
        prefs.refresh_devices()
        if any(d.type=="OPTIX" for d in prefs.devices):
            for d in prefs.devices:
                d.use=d.type=="OPTIX"
            scene.cycles.device="GPU"
    except (TypeError,RuntimeError):
        pass
    scene.view_settings.view_transform="Khronos PBR Neutral"
    scene.world=bpy.data.worlds.new("Midnight blue")
    scene.world.use_nodes=True
    tree=scene.world.node_tree
    sky=tree.nodes.get("Background")
    sky.inputs[0].default_value=(.53,.58,.75,1)
    sky.inputs[1].default_value=.42
    backdrop=tree.nodes.new("ShaderNodeBackground")
    backdrop.inputs[0].default_value=mesh.linear("#1B243B")
    mix=tree.nodes.new("ShaderNodeMixShader")
    tree.links.new(tree.nodes.new("ShaderNodeLightPath").outputs["Is Camera Ray"],mix.inputs[0])
    tree.links.new(sky.outputs[0],mix.inputs[1])
    tree.links.new(backdrop.outputs[0],mix.inputs[2])
    tree.links.new(mix.outputs[0],tree.nodes.get("World Output").inputs[0])
    for label, vector, energy, color in [
        ("Softbox",(-.55,-.88,1.1),3.4,(1,.94,.86)),
        ("Cool fill",(.85,-.45,.38),1.65,(.72,.84,1)),
        ("Rim",(.4,.85,.82),2.85,(1,.9,.78))]:
        data=bpy.data.lights.new(label,"SUN")
        data.energy=energy
        data.angle=.20
        data.color=color
        ob=bpy.data.objects.new(label,data)
        bpy.context.collection.objects.link(ob)
        ob.rotation_euler=(-Vector(vector)).to_track_quat("-Z","Y").to_euler()
    bpy.context.view_layer.update()
    eye=Vector(direction).normalized()
    rotation=(-eye).to_track_quat("-Z","Y")
    pts=[rotation.inverted() @ (o.matrix_world @ v.co) for o in scene.objects
         if o.type=="MESH" for v in o.data.vertices]
    lo=Vector([min(p[i] for p in pts) for i in range(3)])
    hi=Vector([max(p[i] for p in pts) for i in range(3)])
    center=rotation @ ((lo+hi)/2)
    span=max((hi.x-lo.x)*max(1,height/width),(hi.y-lo.y)*max(1,width/height))*margin
    cam=bpy.data.cameras.new("Orthographic camera")
    cam.type="ORTHO"
    cam.ortho_scale=span
    cam.clip_end=1000
    obj=bpy.data.objects.new("Camera",cam)
    bpy.context.collection.objects.link(obj)
    obj.location=center+eye*(span+65)
    obj.rotation_euler=rotation.to_euler()
    scene.camera=obj
    scene.render.resolution_x,scene.render.resolution_y=width,height
    scene.render.resolution_percentage=100
    scene.render.image_settings.color_mode="RGB"
    scene.render.filepath=str(ROOT/"renders"/(name+".png"))
    bpy.ops.render.render(write_still=True)


def render(entries, stages):
    groups={"group_core","stack_three"}
    names={e["id"] for e in entries}
    chosen=stages & (names | groups) or (names | groups)
    for entry in entries:
        name=entry["id"]
        if name in chosen:
            mesh.reset()
            place(ROOT,name)
            photo(name, (.62,-1,-.12) if name=="core_drill_tip" else (.5,-1,.26),
                  840,1000 if name=="core_column" else 840)
    if "stack_three" in chosen:
        mesh.reset()
        for z in (0,34,68):
            place(ROOT,"core_column",(0,0,z))
        photo("stack_three",(.40,-1,.075),560,1600,1.06)
    if "group_core" in chosen:
        mesh.reset()
        for z in (0,48):
            platform(z)
            place(ROOT,"core_intake",(0,0,z))
            place(ROOT,"core_column",(0,0,z+14))
        place(ROOT,"core_drill_tip")
        place(ROOT,"core_crown",(0,0,96))
        capsule(-11.3,-6.6,48)
        photo("group_core",(.62,-1,.24),800,1800,1.07)
