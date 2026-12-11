# Models

The 3D models in the game, and the source files they are made from.

| Path | What it holds |
| --- | --- |
| `source/<kit>/export/*.fbx` | One FBX file per model. |
| `source/<kit>/manifest.json` | Lists the kit's models, with their sizes, pivots and glow colours. |
| `source/<kit>/scripts/` | The Blender scripts that make the FBX files and the manifest. |
| `assets.lock.json` | The uploaded asset and meshes of each model. Written by the commands below. |
| `models/*.model.json` | The finished models. Generated, so don't edit them. |

In the game, the models are in `ReplicatedStorage.Assets.Models`. Get a copy of one with `Assets.model("drill")`, from
[`src/shared/Assets.luau`](../src/shared/Assets.luau).

## Adding or changing a kit

1. Put the kit in a new folder under `source`, or replace files in an existing one. A model's name has to be unique
   across all kits.
2. Open Roblox Studio. Any place will do, and nothing in it changes.
3. Set `ROBLOX_ASSETS_KEY_FILE` to the path of a file holding an Open Cloud API key that can read and write assets.
4. Run `node scripts/assets.mjs all`.
5. Commit the lock file and the models.

| Command | What it does | Needs |
| --- | --- | --- |
| `node scripts/assets.mjs upload` | Uploads new and changed FBX files to Roblox. They stay private. | The key |
| `node scripts/assets.mjs import` | Reads the uploaded meshes back. | Studio |
| `node scripts/assets.mjs generate` | Writes the files in `models`. | |
| `node scripts/assets.mjs all` | All three, in that order. | Both, if anything is new |

Each one skips what is already done, so running it again after a failure carries on from there.

Never commit the key. The scripts read it from the file and don't print it.

## In Blender

- 1 unit is 1 stud, up is +Z, and the front faces -Y. In Roblox the front faces -Z.
- The origin is the middle of the model's footprint, at floor level.
- Use vertex colours only, with no textures.
- Apply rotation and scale to every object.

Name each object by what it does:

| Object | What it is | In the manifest |
| --- | --- | --- |
| `Body` | The part that doesn't move. | |
| `Glow` | The glowing part. Paint it white. Its colour is set in the manifest. | The model's `glow_tint` |
| `Spin` | A part that rotates about its own origin. | `origin_studs`, `spin_axis_local` |
| `Bob` | A part that slides back and forth. | `origin_studs`, `bob_axis_local`, `bob_offset_range_studs` |

A model with several of one kind can number them, such as `Spin1` and `Spin2`. Models whose names start with `item_` are
treated as items: they cast no shadow and use simpler detail.

## In the game

Each model has the attributes `Kit`, `FootprintX` and `FootprintZ` (in 4-stud cells), and `SourceHash`. Each part has
`Role`, which is one of the names above without the number.

A `Spin` part's pivot is its spindle, and its `SpinAxis` is the axis to turn about:

```luau
local axis = spin:GetAttribute("SpinAxis")
spin:PivotTo(spin:GetPivot() * CFrame.fromAxisAngle(axis, angle))
```

A `Bob` part slides along `BobAxis`, from `BobMin` to `BobMax` studs away from where it starts.
