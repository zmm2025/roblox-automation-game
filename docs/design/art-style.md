# Modelling for Deepbelt

Start with the closest kit FBX beside your model at game scale. Check that the outline, main colour blocks and direction of motion still read when small.

## Shape and scale

- Use one stud per Blender unit, +Z up and −Y forward. Put the origin at floor centre. Build with [Model, ring and loft](../../assets/source/kit3/scripts/mesh.py) and the [kit palette](../../assets/source/kit3/scripts/kit.py). Use flat faces, no textures and no smooth shading. Paint every corner of a face with one sRGB colour in `Col`, and keep `Tint` greyscale.
- Measure height divided by width across X: 0.75–1.14 for the generator, crafter, forge, cracker and drill, and 0.39–0.51 for ore nodes. Start with a wide foot and one clear feature (a turbine, a mouth or a cluster of three large crystals). Leave gaps around that feature.
- Build tall machines in short sections. The [Core column](../../assets/source/kit3/scripts/core.py) is 34 studs high by 13.52 wide; its cyan window is 12.65 studs high, framed by four jaws. Give each section a broad shoulder and a recessed joint. Match the end profile, normals and paint on both sides of a stack joint.
- Use 8–12 sides for bearings and one or two flat cuts on casing corners. The forge uses ~1-stud corner radii on a 7-stud case; smaller parts use a 0.15–0.30 stud bevel to catch light. Give gold bands a pale upper edge and a dark recess underneath. Core bands are 0.8–1.75 studs high across a 12–13 stud casting.
- Keep stone edges sharp, with offset and tilted rings. Give each stone 6–10 sides, with each facet a third to half the stone's width. Give each crystal 4–6 sides, a fat shoulder and a short point. Do not use a field of equal spikes or an even network of glowing polygons.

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

Measure `Glow` as its triangle area divided by total exported surface area, including hidden caps. Target shares: 0.5–4.3% for the generator through crafter, 16–20% for the Core column and intake, 12–13% for medium falls and star shards, 4–34% for ore nodes, and 100% for loose gems. Surround light with dark material. Use a white multiplier for multicolour Glow.

Run [plates.py](../../assets/source/kit5/scripts/plates.py) in Blender 4.3 with `-- stats` to measure, or with no arguments to render. It imports FBXs through [photos.Set](../../assets/source/kit3/scripts/photos.py) at emission 0.65. Renders use the kit group rig, a 5-stud capsule, orthographic view (0.24, −1, 0.46), 10% margin, a violet background, three area lights, Cycles at 20 samples and Khronos PBR Neutral. [Kit 6](../../assets/source/kit6/scripts/caves6.py) holds the layer landmarks (pit prop, hanging vines, basalt columns, vault rib, storm cloud and bolt, star ring) and builds on kit 4's helpers and palette; its [plates.py](../../assets/source/kit6/scripts/plates.py) sets each beside its nearest kit 1 to 4 relatives. Compare the Beacon, geode and meteor plates written to `assets/source/kit5/renders/` (untracked) at matching scale.

## Machine connections and upgrades

The [machine castings](../../assets/source/machines/scripts/castings.py) reuse the original upper bodies and moving assemblies. Each Belt joins a 4-stud bay. Match the Belt's 0.74-stud deck and 1.01-stud rail tops. Flare the input cheeks and pull the output cheeks in. Seat each direction light in the sloping hood. Keep the shutter separate so each outlet can close on its own.

Add [level hardware](../../assets/source/machines/scripts/upgrades.py) as one mesh around the moving assembly, in cyan `#3DE0FF` at Level 2 and gold `#FFC53D` at Level 3. Check [comparison plates](../../assets/source/machines/scripts/plates.py) from left to right against the original, with the unchanged reference at the right.

## Build floors

Most build surfaces use plain parts. The moss banks, spotted caps and cracked basalt are vertex-painted meshes sunk into the same grout, with their highest point at or below the Build plane. [FloorSurface](../../src/shared/FloorSurface.luau) lays them out, drawn on the client for the layer the player is in. They follow the same rules: flat faces, one colour to a face, relief from geometry and shade rather than textures. A plate is a pale body with a cap set into it, so two of its sides show a lit bevel, over grout a darker shade of the layer's own floor colour, never another hue. Neighbouring plates differ by a clear step of shade. Glowing marks are mixed towards the floor colour and see-through, so they read as light in the floor, quieter than belt arrows, items and ore. No single plate is ever lit on its own: glow under a floor spreads across many plates and fades out, so a lit plate is never mistaken for a selected build cell. The visible surface uses only plastic and Neon.

## Interface icons

Flat screen icons use a thick dark `#150A2B` outline around the whole silhouette (11 px on the 256 px canvas), flat saturated fills, one highlight on the top left and one shade on the bottom right, and one simple silhouette that still reads at 20 px. An icon for an idea (an upgrade, a currency, a screen, a notice, a rarity) is drawn this way, even when it shows an object such as the pickaxe or a belt. Items, buildings, ore nodes and seven small props (meteor, crown, coin, Collection book, backpack, clock and broom) use outlined renders of their models. A notice about a building (layer travel, a stuck line) gets its own flat icon instead of the building render.

Draw new flat icons in [draw.mjs](../../assets/icon-art/draw.mjs), which writes the SVG beside it and renders each to a 256 x 256 PNG in `assets/source/icons` with headless Edge; then upload them with `node scripts/assets.mjs icons`. An icon the game tints, such as the Shiny mark, is drawn in greys: white becomes the colour it is given.

Centre what an icon draws on its canvas. The atlas records each icon's drawn box, and the game centres that box rather than the canvas, so art drawn off centre still shows centred; `node scripts/assets.mjs check` (part of `check.mjs`) fails when an icon's drawing is more than 3% of the canvas off centre and nothing records it.

Check a new icon at 20, 32 and 64 px on a dark (`#24125C`) and a mid (`#8A6FD6`) panel beside the icons near it. Two icons that mean different things never share a shape: Sparks is a four-point star shard and the Shiny mark an eight-ray starburst. The layer signs on the layer buttons (`layer_1` to `layer_6`) are a crystal shelf, a mushroom, a prism, a lava drop, a storm cloud with a bolt (not the bare bolt of power) and a star with twinkles (not the plain star of the Golden mark), each in its layer's colours.
