--!strict
-- What belongs to play on the pads is out of the way while a camera scene plays, and back after it.

local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- Something that can be asked for anything, which is enough for how a sign is dressed.
local function newThing(class: string): any
	local thing: { [string]: any } = { ClassName = class, Enabled = true, LocalTransparencyModifier = 0, inside = {} }
	function thing.IsA(_, name: string): boolean
		return name == class or (class == "Part" and name == "BasePart") or (class == "PointLight" and name == "Light")
	end
	function thing.GetDescendants()
		return thing.inside
	end
	function thing.FindFirstChild(_, name: string): any
		return thing[name]
	end
	thing.WaitForChild = thing.FindFirstChild
	thing.Activated = { Connect = function() end }
	return thing
end

describe("ScenePads", function()
	it("hides the Top Level's pad with everything in it, and puts it all back", function()
		local pad, ring, light = newThing("Part"), newThing("Part"), newThing("PointLight")
		pad.inside = { ring, light }
		local shaft = newThing("Folder")
		shaft.RimSpawn = pad
		local world = newThing("Folder")
		world.Shaft = shaft
		local workspace = newThing("Workspace")
		workspace.World = world
		local ScenePads = place.loadWith({ workspace = workspace })("src/client/juice/ScenePads")
		ScenePads.hide()
		expect(pad.LocalTransparencyModifier).toBe(1)
		expect(ring.LocalTransparencyModifier).toBe(1)
		expect(light.Enabled).toBe(false)
		ScenePads.show()
		expect(pad.LocalTransparencyModifier).toBe(0)
		expect(ring.LocalTransparencyModifier).toBe(0)
		expect(light.Enabled).toBe(true)
	end)
end)

-- Signs by itself: its player is on layer 2 of 3, with an Item Lift there.
local function newSigns()
	local scene = { cinematic = nil :: any, guis = {} :: { any }, beat = nil :: any, now = 0 }
	local function answer(value: any): () -> any
		return function()
			return value
		end
	end
	local gui = newThing("PlayerGui")
	local localPlayer = newThing("Player")
	localPlayer.PlayerGui = gui
	local workspace = newThing("Workspace")
	workspace.Terrain = newThing("Terrain")
	local lift = { typeId = "lift", floor = 2, x = 4, z = 4, rot = 0, config = 0 }
	local stubs: { [string]: any } = {
		["src/client/state/Store.luau"] = {
			cinematic = function()
				return scene.cinematic
			end,
			deepestFloor = answer(3),
			currentFloor = answer(2),
			inputMode = answer("mouse"),
		},
		["src/client/sim/SimClient.luau"] = { localPlot = answer(1) },
		["src/client/play/Travel.luau"] = { onRim = answer(false) },
		["src/client/build/Orders.luau"] = {
			preview = answer({
				each = function(_, visit)
					visit(lift)
				end,
			}),
		},
		["src/client/build/Ports.luau"] = { kindOf = answer("lift") },
		["src/client/guide/Trace.luau"] = { follow = answer({ taken = true }) },
		["src/client/factory/Colors.luau"] = { of = answer("yellow") },
		["src/client/factory/Kinds.luau"] = {
			size = function()
				return 1, 1
			end,
		},
		["src/client/factory/Layout.luau"] = { liftFloor = answer(3) },
		["src/client/ui/Theme.luau"] = { fonts = {}, colors = { ink = "ink" } },
		["src/client/ui/WorldLabels.luau"] = {
			add = function(made: any)
				table.insert(scene.guis, made)
			end,
			resize = function() end,
			setRows = function() end,
			button = function() end,
			setBase = function() end,
		},
		["src/client/FrameProbe.luau"] = {
			wrap = function(_, frame)
				return frame
			end,
		},
	}
	local load = place.loadWith({
		services = {
			Players = { LocalPlayer = localPlayer },
			RunService = {
				Heartbeat = {
					Connect = function(_, frame)
						scene.beat = frame
					end,
				},
			},
		},
		workspace = workspace,
		now = function()
			return scene.now
		end,
		globals = {
			Instance = {
				new = function(class: string)
					local made = newThing(class)
					if class == "Frame" then
						made.Ring = newThing("UIStroke")
					end
					return made
				end,
			},
		},
		stubs = stubs,
	})
	load("src/client/world/Signs").start()
	return scene
end

describe("Signs", function()
	it("has none up while a camera scene plays, from its first beat to its last", function()
		local scene = newSigns()
		local function showing(): number
			local count = 0
			for _, gui in scene.guis do
				count += if gui.Enabled then 1 else 0
			end
			return count
		end
		local function beat()
			scene.now += 1 / 60
			scene.beat()
		end
		beat()
		-- The buttons over the Lift pad, and the words by the Item Lift.
		expect(#scene.guis).toBe(2)
		expect(showing()).toBe(2)
		scene.cinematic = { layer = 1, stage = "finale" }
		for _ = 1, 200 do
			beat()
			expect(showing()).toBe(0)
		end
		scene.cinematic = nil
		beat()
		expect(showing()).toBe(2)
	end)
end)
