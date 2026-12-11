"""Face-painted hard-surface meshes. All positions are in Blender studs."""
from pathlib import Path
from math import sin, cos, tau, radians, ceil
from collections import defaultdict
from types import SimpleNamespace
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
import kit
from kit import GOLD, WHITE, FRAME, CYAN, PINK, linear, rgb, reset, surface

def grey(v):
    return '#'+('%02x' % round(min(255,max(0,v))))*3

def ring(n, radius, z, x=0, y=0, aspect=1, angle=0):
    if radius == 0:
        return [(x,y,z)]
    return [(x+radius*cos(angle+tau*i/n),y+aspect*radius*sin(angle+tau*i/n),z) for i in range(n)]

def vary(colors, i):
    return colors if isinstance(colors,str) else colors[i % len(colors)]

class Model:
    def __init__(self,name,limit,tint=None,**meta):
        self.name,self.limit,self.tint,self.meta=name,limit,tint,meta
        self.faces=defaultdict(list)
        self.pivots={}
        self.objects={}
        self.colors=set()

    def face(self,role,points,color):
        self.faces[role].append((points,color))
        self.colors.add(color)

    def loft(self, role, rings, paints, cap=None, bottom=True, top=True):
        if bottom and len(rings[0])>2:
            self.face(role,rings[0][::-1],vary(paints[0],0))
        for a,b,paint in zip(rings,rings[1:],paints):
            n=max(len(a),len(b))
            for i in range(n):
                j=(i+1)%n
                face=([a[0],b[j],b[i]] if len(a)==1 else
                      [a[i],a[j],b[0]] if len(b)==1 else [a[i],a[j],b[j],b[i]])
                self.face(role,face,vary(paint,i))
        if top and len(rings[-1])>2:
            self.face(role,rings[-1],cap or vary(paints[-1],0))

    def drum(self, role, levels, paints, n=12, **kwargs):
        self.loft(role,[ring(n,r,z) for z,r in levels],paints,**kwargs)

    def finish(self):
        for role, faces in self.faces.items():
            verts,lookup,polys,paints=[],{},[],[]
            pivot=Vector(self.pivots.get(role,(0,0,0)))
            for points,color in faces:
                indices=[]
                for p in points:
                    key=tuple(round(float(v),6) for v in p)
                    if key not in lookup:
                        lookup[key]=len(verts)
                        verts.append(Vector(key)-pivot)
                    indices.append(lookup[key])
                polys.append(indices)
                paints.append(color)
            mesh=bpy.data.meshes.new(role)
            mesh.from_pydata(verts,[],polys)
            mesh.calc_loop_triangles()
            tri=[tuple(t.vertices) for t in mesh.loop_triangles]
            tri_paints=[paints[t.polygon_index] for t in mesh.loop_triangles]
            mesh.clear_geometry()
            mesh.from_pydata(verts,[],tri)
            mesh.update()
            obj=bpy.data.objects.new(role,mesh)
            bpy.context.collection.objects.link(obj)
            obj.location=pivot
            col=mesh.color_attributes.new(name='Col',type='BYTE_COLOR',domain='CORNER')
            for face,color in zip(mesh.polygons,tri_paints):
                for li in face.loop_indices:
                    col.data[li].color_srgb=rgb(color)
            mesh.materials.append(surface())
            self.objects[role]=obj
        bpy.context.view_layer.update()
        return self

def export(a):
    for ob in a.objects.values():
        ob.select_set(True)
    path=ROOT/'export'/a.name
    bpy.ops.export_scene.fbx(filepath=str(path.with_suffix('.fbx')),use_selection=True,object_types={'MESH'},
        axis_forward='-Z',axis_up='Y',add_leaf_bones=False,colors_type='SRGB',bake_anim=False,
        apply_unit_scale=True,apply_scale_options='FBX_SCALE_UNITS',mesh_smooth_type='FACE')
    bpy.ops.export_scene.gltf(filepath=str(path.with_suffix('.glb')),use_selection=True,export_format='GLB',
        export_animations=False,export_vertex_color='ACTIVE',export_all_vertex_colors=False)
    pts=[o.matrix_world@v.co for o in a.objects.values() for v in o.data.vertices]
    lo=[min(p[i] for p in pts) for i in range(3)]
    hi=[max(p[i] for p in pts) for i in range(3)]
    fmt=lambda seq:[round(x,4) for x in seq]
    roles={'Body':'static vertex-painted shell','Tint':'layer-tinted greyscale relief','Glow':'tintable neon','Spin':'rotating assembly'}
    footprint=[ceil(2*max(abs(lo[i]),abs(hi[i]))-.00001) for i in range(2)]
    if a.name.startswith('rock_wall') or a.name in ('shaft_lantern','glowcap_shelf'):
        footprint[1]=ceil(hi[1]-lo[1]-.00001)
    return dict(id=a.name,files={ext:'export/'+a.name+'.'+ext for ext in ('fbx','glb')},preview='renders/'+a.name+'.png',
        footprint_studs=footprint,
        bounds_studs=dict(min=fmt(lo),max=fmt(hi),size=fmt([y-x for x,y in zip(lo,hi)])),
        objects={r:dict(triangles=len(o.data.polygons),role=roles[r],origin_studs=fmt(o.location),
            **({'spin_axis_local':[0,0,1]} if r=='Spin' else {})) for r,o in a.objects.items()},
        palette=sorted(a.colors),glow_tint=a.tint,triangle_budget=a.limit,**a.meta)
