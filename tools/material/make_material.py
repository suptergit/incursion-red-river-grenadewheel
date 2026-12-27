"""Generate the editable UE 5.6 post process graph, then save it for the Windows cook."""
from pathlib import Path
import unreal as u

folder = '/Game/GrenadeWheel'
tools = u.AssetToolsHelpers.get_asset_tools()
editor = u.EditorAssetLibrary
mel = u.MaterialEditingLibrary
name = 'M_GW_AdaptiveAmber'
path = folder + '/' + name
material = editor.load_asset(path) if editor.does_asset_exist(path) else tools.create_asset(name,folder,u.Material,u.MaterialFactoryNew())
assert material
mel.delete_all_material_expressions(material)
material.set_editor_property('material_domain',u.MaterialDomain.MD_POST_PROCESS)
material.set_editor_property('blendable_location',u.BlendableLocation.BL_SCENE_COLOR_AFTER_TONEMAPPING)
material.set_editor_property('blendable_priority', 75)

def node(kind, x, y, **props):
    obj = mel.create_material_expression(material, kind, x, y)
    for k,v in props.items():
        obj.set_editor_property(k,v)
    return obj

sources = {}
for i, (key, channel) in enumerate([('GWScene','POST_PROCESS_INPUT0'), ('GWSceneZ','SCENE_DEPTH')]):
    sources[key] = node(u.MaterialExpressionSceneTexture,-1000,240*i,
                        scene_texture_id=getattr(u.SceneTextureId,'PPI_'+channel))
# Each RGB parameter holds a world coordinate. Use the same point count in amber_pass.lua.
for i in range(25):
    key = f'GWPath{i:02}'
    sources[key] = node(u.MaterialExpressionVectorParameter,-1000,480+i*220,
                        parameter_name=key, default_value=u.LinearColor(0,0,0,1))
sources['GWShow'] = node(u.MaterialExpressionScalarParameter,-1000,6040,
                         parameter_name='GWImpactActive',default_value=0.0)
sources['GWNightVision'] = node(u.MaterialExpressionScalarParameter,-1000,6260,
                               parameter_name='GWNightVision',default_value=0.0)
inputs = []
for key in sources:
    pin = u.CustomInput()
    pin.set_editor_property('input_name',key)
    inputs.append(pin)
effect = node(u.MaterialExpressionCustom,-480,200, description='Adaptive amber and impact corona',
              inputs=inputs, output_type=u.CustomMaterialOutputType.CMOT_FLOAT3,
              code=(Path(u.Paths.convert_relative_path_to_full(u.Paths.project_dir()))/'amber.hlsl').read_text())
for key, src in sources.items():
    assert mel.connect_material_expressions(src,'',effect,key), key
assert mel.connect_material_property(effect,'',u.MaterialProperty.MP_EMISSIVE_COLOR)
mel.recompile_material(material)
assert editor.save_loaded_asset(material,False)
print('GW saved',material.get_path_name(),material.get_editor_property('blendable_location'))

