# Models and icons

The 3D models and interface icons in the game, and the source files they are made from.

| Path | What it holds |
| --- | --- |
| `source/<kit>/export/*.fbx` | One FBX file per model. |
| `source/<kit>/manifest.json` | Lists the kit's models, with their sizes, pivots and glow colours. |
| `source/<kit>/scripts/` | The Blender scripts that make the FBX files and the manifest. |
| `source/icons/icon_<name>.png` | One 256 x 256 transparent image per icon. |
| `icon-art/` | The flat interface icons drawn as SVG, and [draw.mjs](icon-art/draw.mjs), which renders them into `source/icons`. |
| `assets.lock.json` | The uploaded asset and meshes of each model. Written by the commands below. |
| `icons.lock.json` | The uploaded sprite sheets, and the icons on each in order. Written by the commands below. |
| `models/*.model.json` | The finished models. Generated, so don't edit them. |

In the game, the models are in `ReplicatedStorage.Assets.Models`. Get a copy of one with `Assets.model("drill")`, from
[`src/shared/Assets.luau`](../src/shared/Assets.luau). Get an icon with `Icons.get("drill")`, from
[`src/shared/Icons.luau`](../src/shared/Icons.luau).

## Adding or changing a kit

1. Put the kit in a new folder under `source`, or replace files in an existing one. A model's name has to be unique
   across all kits.
2. Open Roblox Studio. Any place will do, and nothing in it changes.
3. Set `ROBLOX_ASSETS_KEY_FILE` to the path of a file holding an Open Cloud API key that can read and write assets.
4. Run `node scripts/assets.mjs all`.
5. Commit the lock file and the models.

For the ore nodes and small HUD props, render into an empty scratch folder with Blender 4.3
(`blender -b -P assets/icon-art/objects.py -- <folder>`). Run `python assets/icon-art/finish_objects.py <folder>`
with Pillow to outline and resize those renders into `source/icons`.

For icons, add or replace files in `source/icons` and do the same. Studio isn't needed.

| Command | What it does | Needs |
| --- | --- | --- |
| `node scripts/assets.mjs upload` | Uploads new and changed FBX files to Roblox. They stay private. | The key |
| `node scripts/assets.mjs import` | Reads the uploaded meshes back. | Studio |
| `node scripts/assets.mjs generate` | Writes the files in `models`. | |
| `node scripts/assets.mjs hitshapes` | Writes `src/shared/content/HitShapes.luau` from the FBX files. See below. | |
| `node scripts/assets.mjs icons` | Packs the icons into sprite sheets, uploads the new and changed sheets, and writes `src/shared/content/IconAtlas.luau`. They stay private. | The key |
| `node scripts/assets.mjs atlas` | Writes `IconAtlas.luau` again from the sheets already uploaded, without uploading anything. | Nothing |
| `node scripts/assets.mjs check` | Checks that every icon is uploaded as it is now and that `IconAtlas.luau` is up to date, and fails when an icon is drawn more than 3% of its canvas off centre with nothing to correct it. `check.mjs` runs it. | Nothing |
| `node scripts/assets.mjs all` | `upload`, `import`, `generate`, `hitshapes` and `icons`, in that order. | Both, if anything is new |

Each one skips what is already done, so running it again after a failure carries on from there.

Never commit the key. The scripts read it from the file and don't print it.

### Hit shapes

The game tells which building the pointer is on by testing its ray against a few boxes per building model, since Roblox
can only ray-test a mesh by its box, and a one-mesh model such as the Drill has a box much wider than its top.
`hitshapes` reads each building model's triangles from its FBX file (every model a building in `Visuals.buildings` is
drawn from, including each Level's hardware), fills in its inside on a 0.2-stud grid, and splits the box round it, again
and again where a split takes away the most empty space, into at most five boxes that between them hold all of it. It
writes them, in the model's own Roblox space, to [HitShapes.luau](../src/shared/content/HitShapes.luau). Run it after
changing a building's model, and commit the result: `node scripts/check.mjs hitshapes` fails in CI while it is out of
date. It needs nothing but Node.

## In Blender

Every new model has to match the kits already in the game. The [art style guide](../docs/design/art-style.md) gives
their shapes, proportions, colours and glow, and how to render a new model beside them to check.

- 1 unit is 1 stud, up is +Z, and the front faces -Y. In Roblox the front faces -Z.
- The origin is the middle of the model's footprint, at floor level.
- Use vertex colours only, with no textures.
- Apply rotation and scale to every object.

Name each object by what it does:

| Object | What it is | In the manifest |
| --- | --- | --- |
| `Body` | The part that doesn't move. | |
| `Tint` | A part the game colours, such as rock. Paint it in greys. | |
| `Glow` | The glowing part. Paint it white, or in colours with a white `glow_tint`. | The model's `glow_tint` |
| `Spin` | A part that rotates about its own origin. | `origin_studs`, `spin_axis_local` |
| `Bob` | A part that slides back and forth. | `origin_studs`, `bob_axis_local`, `bob_offset_range_studs` |

A model with several of one kind can number them, such as `Spin1` and `Spin2`. Models whose names start with `item_` are
treated as items: they cast no shadow and use simpler detail.

Every object is opaque unless its entry in the manifest's `objects` has a `transparency`, from 0 to under 1, which
becomes the part's `Transparency`. Glass is usually a `Body2` with a `transparency` of 0.8.

The manifest can also say where other things meet a model. These are optional:

| Field | What it is | Attribute on the model |
| --- | --- | --- |
| `output_cells_x_studs` | The middle of each cell along the front that items come out of. | `OutputCellsX` |
| `tray_deck_z_studs` | The height of the output tray, which belts line up with. | `TrayDeckY` |
| `upper_belt_base_offset_studs` | How far a bridge's upper belt is above the ground. | `UpperBeltY` |
| `tile_studs` | How far apart copies go to join up, along each axis. 0 for an axis it doesn't tile along. | `TileSize` |
| `stack_height_studs` | How far up the next model goes to join on top. | `StackHeight` |

## In the game

Each model has the attributes `Kit`, `FootprintX` and `FootprintZ` (in 4-stud cells), and `SourceHash`. Each part has
`Role`, which is one of the names above without the number.

`OutputCellsX` is a list of X offsets from the pivot in text, such as `"-2,2"`. These are the places where the tray
meets a belt:

```luau
local front = -model:GetAttribute("FootprintZ") * 4 / 2
for _, x in string.split(model:GetAttribute("OutputCellsX"), ",") do
	local edge = model:GetPivot() * CFrame.new(tonumber(x), model:GetAttribute("TrayDeckY"), front)
end
```

Neon looks brighter than its colour, so a `Glow` part's colour is its `glow_tint` at 60% brightness. Do the same when
game code gives one a different colour.

A `Tint` part comes out white. Its painted greys multiply the colour it's given, so give it one a little brighter than
it should look. [`Kit`](../src/shared/Kit.luau) places a model with its colours, sizes and collisions set.

A `Spin` part's pivot is its spindle, and its `SpinAxis` is the axis to turn about:

```luau
local axis = spin:GetAttribute("SpinAxis")
spin:PivotTo(spin:GetPivot() * CFrame.fromAxisAngle(axis, angle))
```

A `Bob` part slides along `BobAxis`, from `BobMin` to `BobMax` studs away from where it starts.

An icon's place on its sprite sheet never changes when others are added. If one is removed, its place stays empty.

```luau
local icon = Icons.get("drill")
label.Image, label.ImageRectOffset, label.ImageRectSize = icon.Image, icon.ImageRectOffset, icon.ImageRectSize
```

Some art is drawn off the middle of its square. `Icons.offCentre("drill")` says how far, as a share of the square, so
the picture can be moved back by that much; the interface's `Icon` component does this for you.
