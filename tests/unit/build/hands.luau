--!strict
-- A player's hands on the real build mode, with the real HUD state, simulation and server. The screen is a stand-in, as
-- there's no 3D world here: the camera looks straight down, and a cell is 100 pixels wide with cell 0 at the left and top.

local roblox = require("@lune/roblox") :: any

local place = require("../../place")
local simkit = require("../../simkit")

local PIXELS = 100
local SIZE = 24

local hands = {}

local function nothing() end

local function signal(): any
	local handlers: { (...any) -> () } = {}
	return {
		Connect = function(_, handler: (...any) -> ())
			table.insert(handlers, handler)
		end,
		Fire = function(_, ...: any)
			for _, handler in handlers do
				handler(...)
			end
		end,
	}
end

local function source(value: any): any
	return function(...: any): any
		if select("#", ...) > 0 then
			value = ...
		end
		return value
	end
end

-- A player in build mode on layer 1, with everything unlocked, layers down to 3 open and plenty of cash.
function hands.start(latency: number?): any
	local self = {
		-- Where they stand.
		floor = 1,
		-- What is held down on the keyboard and the gamepad.
		held = {} :: { [any]: boolean },
		camera = nil :: any,
		-- What is drawn over the floor, how often it has shaken, and what the notices have said.
		scene = nil :: any,
		shakes = 0,
	}
	local pointer = roblox.Vector2.new(0, 0)
	local pressed: { [string]: () -> () } = {}
	local released: { [string]: () -> () } = {}
	local preRender, began, changed, ended = signal(), signal(), signal(), signal()
	local world: any

	local function cellOf(at: any): (number, number)
		return at.X / PIXELS, at.Y / PIXELS
	end
	local function isDown(_, first: any, second: any?): boolean
		return self.held[second or first] == true
	end
	local color = roblox.Color3.new(1, 1, 1)

	local session = place.start({
		latency = latency or 0.05,
		clientSetup = function(services, globals)
			services.RunService.PreRender = preRender
			services.UserInputService = {
				InputBegan = began,
				InputChanged = changed,
				InputEnded = ended,
				IsKeyDown = isDown,
				IsGamepadButtonDown = isDown,
			}
			services.GuiService = { ReducedMotionEnabled = false }
			services.Players.LocalPlayer.WaitForChild = nothing
			for _, name in { "Vector2", "Vector3", "CFrame", "Instance" } do
				globals[name] = roblox[name]
			end
			self.camera = globals.workspace.CurrentCamera
			self.camera.CameraType = roblox.Enum.CameraType.Custom
			self.camera.WorldToScreenPoint = function()
				return roblox.Vector3.new(0, 0, 0), false
			end
		end,
		clientStubs = {
			["Packages/Vide.lua"] = {
				source = source,
				mount = nothing,
				untrack = function(read: () -> any): any
					return read()
				end,
			},
			["src/shared/Assets.luau"] = {},
			["src/client/FrameProbe.luau"] = {
				wrap = function(_, run: any): any
					return run
				end,
			},
			["src/client/build/Aim.luau"] = {
				standing = function(): (number?, number?)
					return 1, self.floor
				end,
				centre = function()
					return pointer
				end,
				mouse = function()
					return pointer
				end,
				touch = function(input: any)
					return input.Position
				end,
				ray = function(at: any)
					return at
				end,
				cell = function(_, _, at: any): (number, number)
					return cellOf(at)
				end,
				core = nothing,
				clamp = function(x: number, z: number): (number, number)
					return math.clamp(x, 0, SIZE - 0.01), math.clamp(z, 0, SIZE - 0.01)
				end,
				isInside = function(x: number, z: number): boolean
					return x >= 0 and z >= 0 and x < SIZE and z < SIZE
				end,
				isOverUi = function()
					return false
				end,
				isOverStick = function()
					return false
				end,
				onScreen = function(_, _, x: number, z: number)
					return roblox.Vector2.new(x * PIXELS, z * PIXELS)
				end,
			},
			["src/client/build/ChannelTags.luau"] = { show = nothing, hide = nothing },
			["src/client/build/Ghosts.luau"] = {
				GOOD = color,
				BAD = color,
				BLUE = color,
				GOLD = color,
				WHITE = color,
				start = nothing,
				frame = nothing,
				footprint = function()
					return {}
				end,
				show = function(scene: any)
					self.scene = scene
				end,
				shake = function()
					self.shakes += 1
				end,
			},
			["src/client/build/Joined.luau"] = { check = nothing },
			["src/client/build/Links.luau"] = {
				show = function()
					return 0
				end,
				hide = nothing,
			},
			["src/client/build/Popups.luau"] = { show = nothing },
			["src/client/build/Rebuild.luau"] = { start = nothing, request = nothing },
			["src/client/factory/Effects.luau"] = { dust = nothing },
			["src/client/factory/FactoryView.luau"] = {
				foresee = function()
					return nothing
				end,
				buildingFromRay = function(_, floor: number, at: any): number?
					local x, z = cellOf(at)
					local found = world:buildingAt(1, floor, x // 1, z // 1)
					return if found and found.id > 0 then found.id else nil
				end,
				buildingModel = function()
					return {}
				end,
			},
			["src/client/input/Input.luau"] = {
				onPressed = function(name: string, act: () -> ())
					pressed[name] = act
				end,
				onReleased = function(name: string, act: () -> ())
					released[name] = act
				end,
			},
			["src/client/play/BackedUpTip.luau"] = { cleared = nothing },
			["src/client/play/Cues.luau"] = { play = nothing },
			["src/client/state/Remembered.luau"] = {
				onArrived = nothing,
				isLoaded = function()
					return false
				end,
				hotbar = function()
					return {}
				end,
			},
			["src/client/ui/Theme.luau"] = { colors = {} },
			["src/client/ui/hud/BuildTip.luau"] = nothing,
		},
	})
	local player = session:join()
	session:run(1)
	session.plots.unlockFloor(1, 3)
	session:run(1)
	local sim = session.server("src/server/sim/SimService")
	world = player.client("src/client/sim/SimClient").world()
	local Store = player.client("src/client/state/Store")
	local unlocks = {}
	for _, building in player.client("src/shared/content/Content").buildings do
		unlocks[building.id] = true
	end
	Store.setUnlocks(unlocks, {}, {}, {})
	Store.setCash(1e12)
	Store.setFloors(1, 3)
	self.Store = Store
	self.sim = sim
	self.session = session
	player.client("src/client/build/BuildMode").start()

	-- Lets this much time go by, drawing every frame.
	function self.run(seconds: number)
		session:run(seconds, function()
			preRender:Fire(1 / 60)
		end)
	end
	-- Points the mouse, or the middle of the screen, at the middle of a cell.
	function self.point(x: number, z: number)
		pointer = roblox.Vector2.new((x + 0.5) * PIXELS, (z + 0.5) * PIXELS)
		self.run(0.02)
	end
	function self.press(name: string)
		pressed[name]()
		self.run(0.02)
	end
	function self.release(name: string)
		released[name]()
		self.run(0.02)
	end
	-- A finger on the screen, over a cell.
	function self.finger(x: number, z: number): any
		local input = {
			UserInputType = roblox.Enum.UserInputType.Touch,
			Position = roblox.Vector2.new((x + 0.5) * PIXELS, (z + 0.5) * PIXELS),
		}
		return {
			down = function()
				began:Fire(input, false)
				self.run(0.02)
			end,
			move = function(toX: number, toZ: number)
				input.Position = roblox.Vector2.new((toX + 0.5) * PIXELS, (toZ + 0.5) * PIXELS)
				changed:Fire(input)
				self.run(0.02)
			end,
			up = function()
				ended:Fire(input)
				self.run(0.02)
			end,
		}
	end
	-- Builds things as the server would, and waits until they show.
	function self.build(entries: { { any } })
		local list = {}
		for _, entry in entries do
			table.insert(list, simkit.put(entry[1], entry[2], entry[3], entry[4], entry[5]))
		end
		assert(#sim.place(1, list) == 0, "something doesn't fit")
		self.run(1)
	end
	-- What the server has built, as sorted text.
	function self.built(): { string }
		local list = {}
		for _, b in sim.world():layout(1) do
			table.insert(list, `{b.typeId} {b.floor} {b.x} {b.z}`)
		end
		table.sort(list)
		return list
	end

	Store.setBuildActive(true)
	self.run(0.1)
	return self
end

return hands
