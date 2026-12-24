--!strict
-- A player's hands on the real build mode, with the real HUD state, input contexts, cinematics, simulation and server.
-- The screen is a stand-in, as there's no 3D world here: the camera looks straight down, and a cell is 100 pixels wide
-- with cell 0 at the left and top.

local roblox = require("@lune/roblox") :: any

local instances = require("./instances")
local place = require("../../place")
local simkit = require("../../simkit")

local PIXELS = 100
local SIZE = 24

local hands = {}

local function nothing() end

local VIDE = "Packages/_Index/centau_vide@0.4.1/vide/src/lib"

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
		-- When keys that are held as their input context turns off are let go: "now", while it is being turned off, or
		-- "later", once the code that turned it off is done.
		letGo = "now",
		-- What the server says of the Star Beacon as a cinematic about it begins: what it was, and is.
		beacon = { 0, 1 },
		-- The most of the floor that is in view, in cells, and whether a button is over a cell.
		view = { x = 24, z = 24 },
		isUnderUi = nil :: ((x: number, z: number) -> boolean)?,
	}
	local pointer = roblox.Vector2.new(0, 0)
	local preRender, began, changed = instances.signal(), instances.signal(), instances.signal()
	local ended, selected = instances.signal(), instances.signal()
	local world: any
	local renderSteps: { [string]: (number) -> () } = {}
	local keys: any
	local guiService: any
	local client: any
	local vide: any
	local gui: any = {}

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
			services.RunService.IsStudio = function()
				return false
			end
			services.RunService.BindToRenderStep = function(_, name: string, _, draw: (number) -> ())
				renderSteps[name] = draw
			end
			services.RunService.UnbindFromRenderStep = function(_, name: string)
				renderSteps[name] = nil
			end
			services.UserInputService = {
				InputBegan = began,
				InputChanged = changed,
				InputEnded = ended,
				IsKeyDown = isDown,
				IsGamepadButtonDown = isDown,
				GetFocusedTextBox = nothing,
				PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse,
				GetPropertyChangedSignal = instances.signal,
			}
			guiService = {
				ReducedMotionEnabled = false,
				MenuOpened = instances.signal(),
				GetPropertyChangedSignal = function()
					return selected
				end,
			}
			services.GuiService = guiService
			client = services.Players.LocalPlayer
			client.WaitForChild = nothing
			client.FindFirstChild = function(_, name: string): any
				return if name == "PlayerGui" then gui else nil
			end
			for _, name in
				{
					"Vector2",
					"Vector3",
					"CFrame",
					"ColorSequence",
					"NumberSequence",
					"NumberSequenceKeypoint",
					"NumberRange",
				}
			do
				globals[name] = roblox[name]
			end
			globals.RaycastParams = {
				new = function()
					return {}
				end,
			}
			globals.Random = {
				new = function()
					return {
						NextNumber = function(_, low: number, high: number): number
							return (low + high) / 2
						end,
					}
				end,
			}
			keys = instances.new(globals.task.defer, function()
				return self.letGo == "later"
			end)
			globals.Instance = keys.Instance
			globals.debug = setmetatable({ profilebegin = nothing, profileend = nothing }, { __index = debug :: any })
			globals.workspace.Terrain = {}
			globals.workspace.FindFirstChild = nothing
			self.camera = globals.workspace.CurrentCamera
			self.camera.CameraType = roblox.Enum.CameraType.Custom
			self.camera.CFrame = roblox.CFrame.new(0, 0, 0)
			self.camera.FieldOfView = 70
			self.camera.ViewportSize = roblox.Vector2.new(1920, 1080)
			self.camera.WorldToScreenPoint = function()
				return roblox.Vector3.new(0, 0, 0), false
			end
		end,
		clientStubs = {
			-- The real one, but for what it draws.
			["Packages/Vide.lua"] = setmetatable({ mount = nothing }, {
				__index = function(_, name: string): any
					vide = vide or client.client(VIDE)
					return vide[name]
				end,
			}),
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
				isOverUi = function(at: any): boolean
					local isUnder = self.isUnderUi
					return isUnder ~= nil and isUnder(cellOf(at))
				end,
				isOverStick = function()
					return false
				end,
				onScreen = function(_, _, x: number, z: number): any
					local isSeen = x <= self.view.x and z <= self.view.z
					return if isSeen then roblox.Vector2.new(x * PIXELS, z * PIXELS) else nil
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
			["src/client/factory/Effects.luau"] = { dust = nothing, ring = nothing },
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
			-- What the cinematics show, besides moving the camera.
			["src/client/camera/SeeThrough.luau"] = { aim = nothing },
			["src/client/camera/Clearing.luau"] = {
				nearParts = function()
					return {}
				end,
				caveParts = function()
					return {}
				end,
				count = function()
					return 0
				end,
			},
			["src/client/factory/Pieces.luau"] = {
				block = function()
					return { Destroy = nothing }
				end,
			},
			["src/client/juice/CoreGlow.luau"] = { surge = nothing },
			["src/client/juice/Shake.luau"] = { add = nothing, setRumble = nothing },
			["src/client/world/CoreTier.luau"] = {
				isPending = function()
					return true
				end,
				reveal = nothing,
				crownAt = function()
					return roblox.Vector3.new(0, 40, 0)
				end,
			},
			["src/client/world/StarBeacons.luau"] = {
				takePending = function(): (number?, number?)
					return self.beacon[1], self.beacon[2]
				end,
				groundOf = function()
					return roblox.CFrame.new(0, 40, 0)
				end,
				starAt = function()
					return roblox.Vector3.new(0, 90, 0)
				end,
				grow = nothing,
				flare = nothing,
				finish = nothing,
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
	Store.opening(false)
	local Input = player.client("src/client/input/Input")
	player.client("Packages/Vide").root(Input.start)
	player.client("src/client/build/BuildMode").start()

	local WorldConfig = player.client("src/shared/WorldConfig")
	local root: any = { Position = roblox.Vector3.new(0, 0, 0) }
	root.Parent = {
		PrimaryPart = root,
		FindFirstChildOfClass = function()
			return { Health = 100, Died = { Once = nothing } }
		end,
		GetDescendants = function()
			return {}
		end,
		PivotTo = function(_, at: any)
			root.CFrame, root.Position = at, at.Position
			self.floor = WorldConfig.layerOfY(at.Position.Y)
		end,
	}
	player.Character = root.Parent

	-- Lets this much time go by, drawing every frame.
	function self.run(seconds: number)
		session:run(seconds, function()
			for _, draw in table.clone(renderSteps) do
				draw(1 / 60)
			end
			preRender:Fire(1 / 60)
		end)
	end
	-- Points the mouse, or the middle of the screen, at the middle of a cell.
	function self.point(x: number, z: number)
		pointer = roblox.Vector2.new((x + 0.5) * PIXELS, (z + 0.5) * PIXELS)
		self.run(0.02)
	end
	function self.press(name: string)
		keys.press(name)
		self.run(0.02)
	end
	function self.release(name: string)
		keys.release(name)
		self.run(0.02)
	end
	-- Presses the gamepad's Select, which puts its selection on the HUD.
	function self.select()
		guiService.SelectedObject = {
			IsDescendantOf = function()
				return true
			end,
			Name = "Hud",
			Parent = gui,
		}
		selected:Fire()
	end
	function self.setReducedMotion(on: boolean)
		guiService.ReducedMotionEnabled = on
	end
	-- Pushes the camera in towards a find, for 3 seconds.
	function self.lookAtFind()
		player.client("src/client/juice/LookAt").play(function()
			return roblox.Vector3.new(20, 0, 20)
		end, 3, false)
	end
	-- Starts each of the cinematics. They return how long it goes on, at most.
	self.cinematics = {
		breakthrough = function(): number
			session.task.spawn(player.client("src/client/juice/Breakthrough").play, 2, 1000)
			return 10
		end,
		finale = function(): number
			session.task.spawn(player.client("src/client/juice/Finale").play, 5, 1)
			return 14
		end,
		recore = function(): number
			player.client("src/client/juice/Finale").recored(3, 1)
			return 14
		end,
	}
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
