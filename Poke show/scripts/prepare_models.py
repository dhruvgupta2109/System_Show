"""Rebuild bundled USDZ models with Blender 5. No Blender dependency at runtime.
Run: Blender --background --factory-startup --disable-autoexec --python scripts/prepare_models.py
Sources and hashes are recorded in assets-source/models/sources.json.
"""
from pathlib import Path
import bpy

ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT/'assets-source/models'
OUTPUT=ROOT/'Sources/PokeShow/Resources/Models'


def material(texture):
    mat=bpy.data.materials.new(texture.stem)
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    nodes.clear()
    out=nodes.new('ShaderNodeOutputMaterial')
    bsdf=nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Roughness'].default_value=0.64
    image=nodes.new('ShaderNodeTexImage')
    image.image=bpy.data.images.load(str(texture),check_existing=True)
    mat.node_tree.links.new(image.outputs['Color'],bsdf.inputs['Base Color'])
    mat.node_tree.links.new(bsdf.outputs['BSDF'],out.inputs['Surface'])
    return mat


def export(name):
    bpy.ops.object.select_all(action='SELECT')
    for obj in bpy.context.scene.objects:
        obj.animation_data_clear()
        if obj.type=='ARMATURE': obj.data.pose_position='REST'
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    bpy.ops.wm.usd_export(filepath=str(OUTPUT/f'{name}.usdz'),export_animation=False,
        export_armatures=True,convert_orientation=True,export_global_up_selection='Y')


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(SOURCE/'gyarados/gyarados.glb'))
for obj in list(bpy.context.scene.objects):
    if obj.type=='MESH' and obj.name=='Icosphere': bpy.data.objects.remove(obj,do_unlink=True)
export('gyarados')

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=str(SOURCE/'lapras/Lapras.fbx'))
for mat in list(bpy.data.materials):
    texture=SOURCE/'lapras/tex'/('0131_Eyes.png' if mat.name.endswith('063') else '0131_Body.png')
    replacement=material(texture)
    for obj in bpy.context.scene.objects:
        if obj.type=='MESH':
            for slot in obj.material_slots:
                if slot.material==mat: slot.material=replacement
export('lapras')

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=str(SOURCE/'mantine/pm0226_00_Rig.fbx'))
body=material(SOURCE/'mantine/pm0226_00_Body1.png')
face=material(SOURCE/'mantine/pm0226_00_Face.png')
for obj in bpy.context.scene.objects:
    if obj.type!='MESH': continue
    mesh=obj.data
    mesh.materials.clear()
    mesh.materials.append(body)
    mesh.materials.append(face)
    uv=mesh.uv_layers.active.data
    for polygon in mesh.polygons:
        tile=sum(uv[i].uv.y for i in polygon.loop_indices)/len(polygon.loop_indices)
        polygon.material_index=1 if tile>=1 else 0
        for i in polygon.loop_indices: uv[i].uv.y %= 1.0
export('mantine')
