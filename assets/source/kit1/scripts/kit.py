"""Mesh profiles, vertex paint, export and the product-photo lighting rig."""
import math
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[1]
FRAME, BELT, YELLOW, TEAL = '#2B2140', '#3A3358', '#FFD23D', '#19D3C5'
ORANGE, SILVER, ROSE, FIRE = '#FF8A1F', '#E9F1FF', '#FF4D6D', '#FF9B2E'
WHITE, GOLD, PINK, CYAN = '#F4F0FF', '#FFC53D', '#FF4DF0', '#3DE0FF'
PALE, ROCK, BACK = '#FFE9A6', '#5B3A8C', '#2A1A4A'
TAU = math.tau


def rgb(color):
    return [int(color[i:i+2], 16) / 255 for i in (1, 3, 5)] + [1.0]


def linear(color):
    return [v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4 for v in rgb(color)[:3]] + [1]


def circle(n, rx, ry=None, phase=0):
    ry = rx if ry is None else ry
    return [(rx*math.cos(phase+TAU*i/n), ry*math.sin(phase+TAU*i/n)) for i in range(n)]


def rounded(w, d, radius, steps=2):
    r = min(radius, w/2-.0001, d/2-.0001)
    points = []
    for k, (cx, cy) in enumerate(((w/2-r,d/2-r),(-w/2+r,d/2-r),(-w/2+r,-d/2+r),(w/2-r,-d/2+r))):
        for j in range(steps+1):
            a = (k+j/steps)*math.pi/2
            points.append((cx+r*math.cos(a), cy+r*math.sin(a)))
    return points


def transform(x=0,y=0,z=0, rz=0, rx=0, ry=0):
    return (Matrix.Translation((x,y,z)) @ Matrix.Rotation(rz,4,'Z') @
            Matrix.Rotation(ry,4,'Y') @ Matrix.Rotation(rx,4,'X'))


class Kit:
    def __init__(self, name, footprint, tint, spin=None):
        self.name, self.footprint, self.tint = name, footprint, tint
        self.origins = spin or {}
        self.parts = {}
        self.objects = {}
        self.colors = set()
        self.cutters = {}

    def solid(self, rings, colors, role='Body', mat=None, cap=None):
        """CCW equal-size section loops. Each adjacent pair shares one boundary."""
        verts, faces, paint = self.parts.setdefault(role, ([], [], []))
        M = Matrix.Identity(4) if mat is None else mat
        start, n = len(verts), len(rings[0])
        for ring in rings:
            assert len(ring) == n
            verts.extend(tuple(M @ Vector(p)) for p in ring)
        def face(indices, color):
            faces.append(tuple(start+i for i in indices))
            self.colors.add(self.tint if role=='Glow' else color)
            paint.append('#FFFFFF' if role=='Glow' else color)
        face(reversed(range(n)), colors[0] if isinstance(colors[0], str) else colors[0][0])
        for j, color in enumerate(colors):
            for i in range(n):
                a, b = j*n+i, j*n+(i+1)%n
                face((a,b,b+n,a+n), color if isinstance(color,str) else color[i])
        face(range((len(rings)-1)*n,len(rings)*n), cap or (colors[-1] if isinstance(colors[-1],str) else colors[-1][0]))

    def profile(self, layers, colors, role='Body', mat=None, cap=None):
        self.solid([[(x,y,z) for x,y in loop] for z,loop in layers], colors, role, mat, cap)

    def drum(self, levels, colors, role='Body', mat=None, n=16, cap=None):
        self.profile([(z,circle(n,r,phase=math.pi/n)) for z,r in levels],colors,role,mat,cap)

    def case(self, levels, colors, role='Body', mat=None, steps=2, cap=None):
        self.profile([(z,rounded(w,d,r,steps)) for z,w,d,r in levels],colors,role,mat,cap)

    def block(self, w,d,h,b,color, mat=None, role='Body',steps=1):
        b = min(w/4,d/4,h/2.1,b)
        self.case([(0,w-2*b,d-2*b,b), (b,w,d,2*b),(h-b,w,d,2*b),
                   (h,w-2*b,d-2*b,b)],[color]*3,role,mat,steps)

    def finish(self):
        for role,(verts,faces,paint) in self.parts.items():
            mesh = bpy.data.meshes.new(self.name+'_'+role)
            origin = Vector(self.origins.get(role,(0,0,0)))
            mesh.from_pydata([Vector(v)-origin for v in verts],[],faces)
            mesh.update()
            obj = bpy.data.objects.new(role,mesh)
            bpy.context.collection.objects.link(obj)
            obj.location = origin
            # Integer face labels survive solid union and keep enamel islands crisp.
            colors=list(dict.fromkeys(paint))
            for color in colors:
                mesh.materials.append(bpy.data.materials.get(color) or bpy.data.materials.new(color))
            for poly, color in zip(mesh.polygons, paint):
                poly.material_index=colors.index(color)
            bpy.ops.object.select_all(action='DESELECT')
            obj.select_set(True)
            bpy.context.view_layer.objects.active=obj
            bpy.ops.object.mode_set(mode='EDIT')
            bpy.ops.mesh.select_all(action='SELECT')
            if self.name=='splitter' and role=='Body':
                bpy.ops.mesh.remove_doubles(threshold=.00001)
            bpy.ops.mesh.intersect_boolean(operation='UNION',use_self=True,solver='EXACT')
            bpy.ops.object.mode_set(mode='OBJECT')
            if role in self.cutters:
                cut_verts,cut_faces,cut_color=self.cutters[role]
                cutter_mesh=bpy.data.meshes.new('Opening')
                cutter_mesh.from_pydata(cut_verts,[],cut_faces)
                cutter_mesh.materials.append(bpy.data.materials[cut_color])
                cutter=bpy.data.objects.new('Opening',cutter_mesh)
                bpy.context.collection.objects.link(cutter)
                difference=obj.modifiers.new('Recess','BOOLEAN')
                difference.operation='DIFFERENCE'
                # The forge's sockets overlap each other. The core intake's opening only cuts cleanly without this.
                difference.use_self=self.name=='forge'
                difference.object=cutter
                difference.material_mode='TRANSFER'
                bpy.ops.object.modifier_apply(modifier=difference.name)
                bpy.data.objects.remove(cutter,do_unlink=True)
                bpy.data.meshes.remove(cutter_mesh)
                mesh=obj.data
            bm = bmesh.new()
            bm.from_mesh(mesh)
            bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00001)
            bmesh.ops.dissolve_degenerate(bm,edges=list(bm.edges),dist=.000001)
            bmesh.ops.dissolve_limit(bm,angle_limit=.0001,verts=list(bm.verts),
                edges=list(bm.edges),delimit={'MATERIAL'})
            straight=[v for v in bm.verts if len(v.link_edges)==2 and
                      abs(v.calc_edge_angle(0)-math.pi)<.0004]
            bmesh.ops.dissolve_verts(bm,verts=straight)
            bm.normal_update()
            for f in bm.faces:
                f.smooth = True
            for e in bm.edges:
                e.smooth = e.is_manifold and e.calc_face_angle(0) < math.radians(32)
            bmesh.ops.triangulate(bm,faces=list(bm.faces))
            bm.to_mesh(mesh)
            bm.free()
            mesh.update()
            col = mesh.color_attributes.new(name='Col',type='BYTE_COLOR',domain='CORNER')
            for poly in mesh.polygons:
                color=rgb(colors[poly.material_index])
                for li in poly.loop_indices:
                    col.data[li].color_srgb=color
                poly.material_index=0
            mesh.materials.clear()
            mesh.color_attributes.active_color_index = 0
            mesh.color_attributes.render_color_index = 0
            obj.data.materials.append(surface())
            self.objects[role] = obj
        bpy.context.view_layer.update()
        return self


def surface(tint=None):
    name = 'Vertex paint' if tint is None else 'Lamp '+tint
    if mat := bpy.data.materials.get(name):
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    shader = nt.nodes.get('Principled BSDF')
    shader.inputs['Roughness'].default_value = .42
    shader.inputs['Specular IOR Level'].default_value = .28
    if tint:
        shader.inputs['Base Color'].default_value = linear(tint)
        shader.inputs['Emission Color'].default_value = linear(tint)
        shader.inputs['Emission Strength'].default_value = .38 if tint in (GOLD,PALE) else .85
    else:
        vc = nt.nodes.new('ShaderNodeVertexColor')
        vc.layer_name = 'Col'
        nt.links.new(vc.outputs['Color'],shader.inputs['Base Color'])
    return mat


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export(asset):
    bpy.ops.object.select_all(action='DESELECT')
    for ob in asset.objects.values():
        ob.select_set(True)
    folder = ROOT/'export'
    folder.mkdir(exist_ok=True)
    bpy.ops.export_scene.fbx(filepath=str(folder/(asset.name+'.fbx')), use_selection=True,
        object_types={'MESH'}, axis_forward='-Z',axis_up='Y', add_leaf_bones=False,
        colors_type='SRGB', bake_anim=False, apply_unit_scale=True,
        apply_scale_options='FBX_SCALE_UNITS', mesh_smooth_type='EDGE')
    bpy.ops.export_scene.gltf(filepath=str(folder/(asset.name+'.glb')),use_selection=True,
        export_format='GLB',export_animations=False,export_vertex_color='ACTIVE',export_all_vertex_colors=False)
    pts = [o.matrix_world @ v.co for o in asset.objects.values() for v in o.data.vertices]
    lo = [min(v[i] for v in pts) for i in range(3)]
    hi = [max(v[i] for v in pts) for i in range(3)]
    def fmt(arr):
        return [round(x,4) for x in arr]
    return dict(id=asset.name,files={e:'export/'+asset.name+'.'+e for e in ('fbx','glb')},
        preview='renders/'+asset.name+'.png', footprint_studs=asset.footprint,
        bounds_studs=dict(min=fmt(lo),max=fmt(hi),size=fmt([b-a for a,b in zip(lo,hi)])),
        objects={k:dict(triangles=len(o.data.polygons),role={'Body':'static vertex-painted shell',
        'Glow':'tintable neon','Spin':'rotating assembly','Bob':'vertical piston'}[k],origin_studs=fmt(o.location),
        **({'bob_axis_local':[0,0,1],'bob_travel_studs':asset.travel,'bob_offset_range_studs':[-asset.travel,0]} if k=='Bob' else {}),
        **({'spin_axis_local':[0,0,1]} if k.startswith('Spin') else {})) for k,o in asset.objects.items()},
        palette=sorted(asset.colors),glow_tint=asset.tint if 'Glow' in asset.objects else None)


def preview_lamp(name,tint):
    if name.startswith('item_gem_') or name in ('item_prism_lens','cash_portal','item_glowglass'):
        key='Cut glass '+tint
        if mat:=bpy.data.materials.get(key):
            return mat
        mat=surface(tint).copy()
        mat.name=key
        shader=mat.node_tree.nodes.get('Principled BSDF')
        shader.inputs['Roughness'].default_value=.23
        shader.inputs['Metallic'].default_value=.31
        shader.inputs['Emission Strength'].default_value=.19
        return mat
    return surface(tint)


def preview_colors(asset):
    if obj := asset.objects.get('Glow'):
        obj.data.materials[0] = preview_lamp(asset.name,asset.tint)


def render(path, objects, direction, width=1024, height=1024, margin=1.16,
           transparent=False, grid=False):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 20
    scene.cycles.use_denoising = True
    prefs = bpy.context.preferences.addons['cycles'].preferences
    try:
        prefs.compute_device_type = 'OPTIX'
        prefs.refresh_devices()
        gpu = [d for d in prefs.devices if d.type=='OPTIX']
        if gpu:
            for d in prefs.devices:
                d.use = d in gpu
            scene.cycles.device = 'GPU'
    except (RuntimeError,TypeError):
        pass
    scene.view_settings.view_transform = 'Khronos PBR Neutral'
    scene.view_settings.look = 'None'
    world = bpy.data.worlds.new('Violet studio')
    scene.world = world
    world.use_nodes=True
    world.node_tree.nodes['Background'].inputs[0].default_value=(.53,.49,.68,1)
    world.node_tree.nodes['Background'].inputs[1].default_value=.48
    camera = bpy.data.cameras.new('Orthographic')
    cam = bpy.data.objects.new('Product view',camera)
    scene.collection.objects.link(cam)
    scene.camera=cam
    direction=Vector(direction).normalized()
    rot=(-direction).to_track_quat('-Z','Y')
    pts=[rot.inverted() @ (o.matrix_world @ v.co) for o in objects for v in o.data.vertices]
    lo=Vector([min(v[i] for v in pts) for i in range(3)])
    hi=Vector([max(v[i] for v in pts) for i in range(3)])
    center=rot @ ((lo+hi)/2)
    span=max(hi.x-lo.x,(hi.y-lo.y)*width/height)*margin
    camera.type='ORTHO'
    camera.ortho_scale=span
    camera.clip_end=1500
    cam.rotation_euler=rot.to_euler()
    cam.location=center+direction*(span*1.8+8)
    ground=min((o.matrix_world @ v.co).z for o in objects for v in o.data.vertices)
    bpy.ops.mesh.primitive_plane_add(size=1000,location=(0,0,ground-.008))
    floor=bpy.context.object
    mat=bpy.data.materials.new('Backdrop')
    mat.diffuse_color=linear(BACK)
    mat.use_nodes=True
    bs=mat.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value=linear(BACK)
    bs.inputs['Roughness'].default_value=1
    bs.inputs['Specular IOR Level'].default_value=0
    # The shadow catcher leaves unlit pixels transparent for an exact violet backdrop.
    floor.is_shadow_catcher=True
    scene.render.film_transparent=True
    target=linear(BACK)[:3]
    low=min(target)
    pedestal=math.sqrt(low/6.25)-low
    floor.data.materials.append(mat)
    if transparent:
        floor.hide_render=True
    if grid:
        floor.is_shadow_catcher=False
        # A four-stud grid in world coordinates stays aligned with the belt ends.
        nodes=mat.node_tree.nodes
        links=mat.node_tree.links
        position=nodes.new('ShaderNodeNewGeometry')
        axes=nodes.new('ShaderNodeSeparateXYZ')
        links.new(position.outputs['Position'],axes.inputs[0])
        lines=[]
        for axis in ('X','Y'):
            ping=nodes.new('ShaderNodeMath')
            ping.operation='PINGPONG'
            ping.inputs[1].default_value=2
            links.new(axes.outputs[axis],ping.inputs[0])
            lines.append(ping.outputs[0])
        nearest=nodes.new('ShaderNodeMath')
        nearest.operation='MINIMUM'
        for i,line in enumerate(lines):
            links.new(line,nearest.inputs[i])
        ramp=nodes.new('ShaderNodeValToRGB')
        ramp.color_ramp.elements[0].position=.015
        ramp.color_ramp.elements[0].color=linear('#61567F')
        ramp.color_ramp.elements[1].position=.058
        ramp.color_ramp.elements[1].color=linear('#382E51')
        links.new(nearest.outputs[0],ramp.inputs[0])
        links.new(ramp.outputs[0],bs.inputs['Base Color'])
    for name,xyz,power,size,color in (
        ('Softbox',(-.55,-.7,1.2),15,.85,(1,.9,.78)),
        ('Fill',(.8,-.4,.72),7,.9,(.76,.86,1)),
        ('Rim',(.2,.9,1.05),12,.65,(1,.83,.98))):
        data=bpy.data.lights.new(name,'AREA')
        data.energy=power*span**2
        data.shape='DISK'
        data.size=size*span
        data.color=color
        light=bpy.data.objects.new(name,data)
        scene.collection.objects.link(light)
        light.location=center+Vector(xyz)*span
        light.rotation_euler=(center-light.location).to_track_quat('-Z','Y').to_euler()
    scene.use_nodes=True
    nt=scene.node_tree
    nt.nodes.clear()
    layers=nt.nodes.new('CompositorNodeRLayers')
    glare=nt.nodes.new('CompositorNodeGlare')
    glare.glare_type='FOG_GLOW'
    glare.quality='MEDIUM'
    glare.threshold=1.05
    glare.size=7 if width<=1024 else 8
    out=nt.nodes.new('CompositorNodeComposite')
    plate=nt.nodes.new('CompositorNodeAlphaOver')
    plate.inputs[1].default_value=[v+pedestal for v in target]+[1]
    nt.links.new(layers.outputs['Image'],plate.inputs[2])
    nt.links.new(plate.outputs[0],glare.inputs['Image'])
    # A soft second pass gives the neon its halo even on the low-energy ore facets.
    scene.view_layers[0].use_pass_emit=True
    halo=nt.nodes.new('CompositorNodeBlur')
    halo.filter_type='GAUSS'
    halo.size_x=halo.size_y=round(height*.020)
    nt.links.new(layers.outputs['Emit'],halo.inputs[0])
    mix=nt.nodes.new('CompositorNodeMixRGB')
    mix.blend_type='ADD'
    mix.inputs[0].default_value=.52
    nt.links.new(glare.outputs[0],mix.inputs[1])
    nt.links.new(halo.outputs[0],mix.inputs[2])
    nt.links.new(mix.outputs[0],out.inputs['Image'])
    scene.render.resolution_x,scene.render.resolution_y=width,height
    scene.render.resolution_percentage=100
    scene.render.image_settings.color_mode='RGB'
    if transparent:
        scene.use_nodes=False
        scene.render.image_settings.color_mode='RGBA'
    scene.render.filepath=str(path)
    bpy.ops.render.render(write_still=True)




