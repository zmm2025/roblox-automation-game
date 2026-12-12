# Modelling for Deepbelt

Start with the closest kit FBX beside your model. Keep both at game scale. Check that the outline, the largest colour blocks and the direction of motion still read when the image is small.

## Shape and scale

- Use one stud per Blender unit, +Z up and −Y forward. Put the origin at floor centre. Use [Model, ring and loft](../../assets/source/kit3/scripts/mesh.py) and the [kit palette](../../assets/source/kit3/scripts/kit.py). Use flat faces and paint the corners of each face with one sRGB colour in `Col`. Keep `Tint` greyscale. Skip textures and smooth shading.
- Divide height by width across X. The generator, crafter, forge, cracker and drill span 0.75–1.14. Ore nodes span 0.39–0.51. Start with a wide foot and one obvious feature, such as a turbine, a mouth or a cluster of three large crystals. Leave gaps around the feature.
- Build tall machines in short sections. The [Core column](../../assets/source/kit3/scripts/core.py) is 34 × 13.52 studs high by wide, but its cyan window is only 12.65 high. Four jaws frame it. Give each section a broad shoulder and a recessed joint. Keep the same end profile, normals and paint on both sides of a stack joint.
- Use 8–12 sides for bearings and one or two flat cuts on a casing corner. The forge has roughly 1-stud corner radii on a 7-stud case. A 0.15–0.30 stud bevel catches light on smaller parts. Give gold bands a pale upper edge and a dark recess underneath. Core bands are 0.8–1.75 studs high across a 12–13 stud casting.
- Leave stone edges sharp. Offset and tilt successive rings. Start with 6–10 sides around a stone, roughly a third to half its width per facet. Use 4–6 sides per crystal, a fat shoulder and a short point. Avoid a field of equal spikes or an even network of luminous polygons.

## Colour and marks

| Material | sRGB swatches |
| --- | --- |
| Frame, deck, rail, belt arrow | `#2B2140` `#3A3358` `#19D3C5` `#FFD23D` |
| Core shadow, steel, silver, white | `#283653` `#596686` `#B6CBE0` `#F4F0FF` |
| Core gold, shaded edge, highlight | `#FFC53D` `#E78A19` `#FFE7A1` |
| Core window, intake, hot tip | `#3DE0FF` `#FF4DF0` `#FF742A` |
| [Kit 4](../../assets/source/kit4/scripts/forms6.py) frame, edge, gold, teal, pink | `#302642` `#514665` `#FFBF32` `#19D3C5` `#FA4FC7` |
| [Geode](../../assets/source/kit2/scripts/forms.py) shell, vein, lip | `#1F5F73` `#5BFFB0` `#FF6BD6` |

Keep machined stripes even. The [belt](../../assets/source/kit1/scripts/belt_straight.py) has one 1.84-stud chevron with a 0.60-stud stroke per 4-stud tile. Core window chevrons span 4.24 studs with a 0.61-stud white stroke and 0.57-stud shadow. Point the V in the direction of travel.

Let cracks turn with the rock. The small geode has a 0.12-stud seam on a 1.74-stud stone. [Magma Falls](../../assets/source/kit4/scripts/caves.py) varies the stream from 0.70 to 1.38 times its base width. Give the middle fifth a hot `#FFDE58` stripe with `#FF851E` and `#FF5229` banks. Taper forks into the surface.

## Light and review

Measure `Glow` as its triangle area divided by all exported surface area, including hidden caps. The generator through crafter use 0.5–4.3%, the Core column and intake 16–20%, medium falls and star shards 12–13%, ore nodes 4–34% and loose gems 100%. Keep dark material around light. Use a white multiplier for multicolour Glow.

Run [plates.py](../../assets/source/kit5/scripts/plates.py) in Blender 4.3 with `-- stats` to measure or without arguments to render. It imports FBXs with [photos.Set](../../assets/source/kit3/scripts/photos.py) at emission 0.65 and uses the kit group rig, a 5-stud capsule, orthographic view (0.24, −1, 0.46), 10% margin, violet background, three area lights, Cycles at 20 samples and Khronos PBR Neutral. Compare the Beacon, geode and meteor plates it writes to `assets/source/kit5/renders/` (not kept in the repo) at matching scale.
