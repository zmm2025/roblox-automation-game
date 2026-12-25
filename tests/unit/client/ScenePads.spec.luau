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
	thing.Activated = {
		Connect = function(_, press)
			thing.press = press
		end,
	}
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
	local scene = {
		cinematic = nil :: any,
		looking = nil :: string?,
		guis = {} :: { any },
		buttons = {} :: { any },
		rides = {} :: { number },
		beat = nil :: any,
		now = 0,
	}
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
			hudAway = function()
				return scene.cinematic ~= nil or scene.looking ~= nil
			end,
			deepestFloor = answer(3),
			currentFloor = answer(2),
			inputMode = answer("mouse"),
		},
		["src/client/sim/SimClient.luau"] = { localPlot = answer(1) },
		["src/client/play/Travel.luau"] = {
			onRim = answer(false),
			go = function(floor: number)
				table.insert(scene.rides, floor)
			end,
		},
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
					elseif class == "TextButton" then
						made.TextTransparency, made.BackgroundTransparency = 0, 0
						table.insert(scene.buttons, made)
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
			scene.beat(1 / 60)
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

	it(
		"fades a pad's buttons out while the camera is at a find, leaves the other words, and fades them back",
		function()
			local scene = newSigns()
			local function beat(times: number)
				for _ = 1, times do
					scene.now += 1 / 60
					scene.beat(1 / 60)
				end
			end
			beat(1)
			local pad, words, button = nil :: any, nil :: any, scene.buttons[1]
			for _, gui in scene.guis do
				if gui.Name == "PadSign" then
					pad = gui
				else
					words = gui
				end
			end
			expect(button.TextTransparency).toBe(0)
			button.press()
			expect(#scene.rides).toBe(1)

			scene.looking = "there"
			beat(5)
			-- Part of the way.
			expect(pad.Enabled).toBe(true)
			expect(button.TextTransparency > 0.3 and button.TextTransparency < 0.6).toBe(true)
			expect(button.BackgroundTransparency).toBe(button.TextTransparency)
			-- The press that skips the find isn't also a ride.
			button.press()
			expect(#scene.rides).toBe(1)
			-- Gone by 0.2 seconds, and for as long as the camera is away or on its way back, with the looks round between.
			beat(7)
			for step = 1, 200 do
				expect(pad.Enabled).toBe(false)
				expect(words.Enabled).toBe(true)
				if step == 150 then
					scene.looking = "back"
				end
				beat(1)
			end

			scene.looking = nil
			beat(1)
			expect(pad.Enabled).toBe(true)
			expect(button.TextTransparency > 0.8).toBe(true)
			beat(12)
			expect(button.TextTransparency).toBe(0)
			button.press()
			expect(#scene.rides).toBe(2)
		end
	)
end)
