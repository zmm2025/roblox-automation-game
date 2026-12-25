--!strict
-- How long the inspect card stays up for the mouse, with the real card's rules, simulation and plot drawing. The screen,
-- the camera, the models and the items are stand-ins, as there's no 3D world here: the camera looks straight down, and a
-- cell is 100 pixels wide.

local roblox = require("@lune/roblox") :: any

local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local PLOT = 1
local FRAME = 1 / 60
local PIXELS = 100
local STUDS = 4
-- The cell in the screen's top left corner.
local CORNER = { x = -2, z = 10 }
local SCREEN = { X = 1600, Y = 1000 }
local CARD = { X = 300, Y = 150 }
local BUTTON = 50
-- A Forge covers cells 2 and 3 both ways from its corner.
local FORGE = { kind = "Place", typeId = "forge", floor = 1, x = 2, z = 14, rot = 0, tier = 1 }
local ON_FORGE = { 500, 500 }
-- The last pixel that is on it, to the right.
local FORGE_EDGE = { 600, 500 }

local function nothing() end

local function source(value: any): any
	return function(...: any): any
		if select("#", ...) > 0 then
			value = ...
		end
		return value
	end
end

-- The game with one Forge on floor 1 and the player standing there, the mouse away from it.
local function start(): any
	local self: any = {
		mouse = roblox.Vector2.new(50, 50),
		-- Where the player stands.
		floor = 1,
		-- An item drawn in front of whatever the mouse is on, by its id.
		inFront = nil,
		upgrades = 0,
		buildOpened = 0,
		isDragging = false,
		-- How big the card is, and a part of the HUD that takes the mouse: left, top, right and bottom.
		size = CARD,
		screen = SCREEN,
		isLaidOut = false,
		compact = false,
		-- Roblox's jump button, if there is one.
		jump = nil,
		-- Where the picker of a Sorter's or a Cargo Tube's choices is, while it is open.
		picker = nil,
		-- Where the button that builds a floor again is, while it shows.
		rebuild = nil,
		-- Where a notice is, while one is up.
		notice = nil,
		panel = nil,
		-- Which card has the notices' place: "moment" is the big one for something new.
		newThing = nil,
	}
	local clock = 100
	local step: () -> ()
	local pressed: { [string]: () -> () } = {}
	local card: () -> any
	local offer: () -> any
	-- Whether clicks stop at the card.
	local solid: () -> boolean
	local aside: () -> boolean
	-- Commands the server hasn't answered.
	local pending: { any } = {}
	local world: any, view: any
	local PlotView: any, Preview: any, Layout: any, WorldConfig: any

	local function preview(): any
		local now = Preview.new(world, PLOT)
		for _, command in pending do
			now:run(command)
		end
		return now
	end

	local frame = setmetatable({} :: any, {
		__index = function(_, name: string)
			if name == "AbsoluteSize" then
				-- What it says is laid out only once the frame that shows it is over.
				return roblox.Vector2.new(self.size.X, if self.isLaidOut then self.size.Y else self.size.Y / 2)
			end
			return if name == "Visible" then card() ~= nil else nil
		end,
	})
	frame.IsDescendantOf = function()
		return false
	end
	frame.IsA = frame.IsDescendantOf
	-- A button in the card's top right corner.
	local button = {
		IsDescendantOf = function(_, other: any): boolean
			return other == frame
		end,
		IsA = function(_, class: string): boolean
			return class == "GuiButton"
		end,
	}
	frame.Parent = { AbsolutePosition = roblox.Vector2.zero }
	local playerGui = {
		GetGuiObjectsAtPosition = function(_, x: number, y: number): { any }
			local at = frame.Position
			if card() == nil or at == nil then
				return {}
			end
			-- It hangs from its bottom left corner.
			local left, bottom = at.X.Offset, at.Y.Offset
			local right, top = left + self.size.X, bottom - frame.AbsoluteSize.Y
			if x < left or x >= right or y < top or y >= bottom then
				return {}
			end
			return if x >= right - BUTTON and y < top + BUTTON then { button, frame } else { frame }
		end,
	}

	local Store = {
		inputMode = source("mouse"),
		buildActive = source(false),
		buildPart = source(nil),
		buildTool = source("place"),
		buildCarry = source(nil),
		buildTarget = source(nil),
		screen = source(nil),
		cinematic = source(nil),
		hudAway = source(false),
		banner = source(nil),
		cash = source(1e9),
		guide = source(nil),
		unlocks = source({ forge = true }),
		tiers = source({ forge = 3 }),
		upgrades = source({}),
		deepestFloor = source(1),
		quest = source(1),
	}
	self.store = Store

	local stubs: { [string]: any } = {
		["src/client/build/Aim.luau"] = {
			standing = function(): (number, number)
				return PLOT, self.floor
			end,
			mouse = function()
				return self.mouse
			end,
			isOverUi = function(point: any): boolean
				local panel = self.panel
				if
					panel
					and point.X >= panel[1]
					and point.X < panel[3]
					and point.Y >= panel[2]
					and point.Y < panel[4]
				then
					return true
				end
				return solid() and #playerGui:GetGuiObjectsAtPosition(point.X, point.Y) > 0
			end,
			ray = function(point: any): any
				local x = (CORNER.x + point.X / PIXELS) * STUDS
				local z = (CORNER.z + point.Y / PIXELS) * STUDS
				local corner = WorldConfig.floorOrigin(PLOT, self.floor)
				return roblox.Ray.new(
					corner:PointToWorldSpace(roblox.Vector3.new(x, 20, z)),
					roblox.Vector3.new(0, -1, 0)
				)
			end,
			cell = function(_, _, _): (number, number)
				return CORNER.x + self.mouse.X / PIXELS, CORNER.z + self.mouse.Y / PIXELS
			end,
		},
		["src/client/build/BuildMode.luau"] = {
			pointed = function(): number?
				return self.under()
			end,
			isDragging = function()
				return self.isDragging
			end,
			ghosts = function()
				return {}
			end,
			-- What Orders and FactoryView do with an upgrade: the old model goes and the next is drawn ahead of the server.
			buyUpgrade = function(id: number)
				self.upgrades += 1
				local before = preview():building(id)
				table.insert(pending, { kind = "SetTier", id = id, tier = before.tier + 1 })
				local after = preview()
				PlotView.vanish(view, id, true)
				PlotView.foresee(view, after:building(id), Layout.look(after.layout, after:building(id)), true)
			end,
			upgradeHere = function()
				self.buildOpened += 1
			end,
		},
		["src/client/build/HoverMark.luau"] = { item = nothing, cells = nothing, hide = nothing },
		["src/client/build/Orders.luau"] = {
			preview = preview,
			owed = function()
				return 0
			end,
			isPaused = function(id: number): boolean?
				return preview():building(id).paused
			end,
		},
		["src/client/factory/FactoryView.luau"] = {
			buildingFromRay = function(_, floor: number, ray: any): (number?, number)
				local building, along = PlotView.hit(view, floor, ray, {})
				return if building then building.id else nil, along
			end,
			buildingModel = nothing,
		},
		["src/client/factory/Items.luau"] = {
			nearestAt = nothing,
			info = nothing,
			nearestTo = function(ray: any): (string?, string?, any)
				if self.inFront then
					return self.inFront, "plain", ray.Origin + ray.Direction
				end
				return nil, nil, nil
			end,
		},
		["src/client/input/Input.luau"] = {
			onPressed = function(name: string, act: () -> ())
				pressed[name] = act
			end,
		},
		["src/client/sim/BuildClient.luau"] = {},
		["src/client/sim/SimDebugClient.luau"] = { add = nothing },
		["src/client/state/Store.luau"] = Store,
		["src/client/ui/Theme.luau"] = { zIndex = { overlay = 1 } },
		["src/client/ui/Viewport.luau"] = {
			size = function()
				return self.screen
			end,
			scale = function()
				return 1
			end,
			compact = function()
				return self.compact
			end,
			jumpButton = function()
				return self.jump
			end,
		},
		["src/client/ui/components/ScalingRoot.luau"] = nothing,
		["src/client/ui/hud/InspectCard.luau"] = function(
			says: () -> any,
			sells: () -> any,
			_,
			_,
			_,
			isAside: () -> boolean,
			isSolid: () -> boolean
		): any
			card, offer, aside, solid = says, sells, isAside, isSolid
			return frame
		end,
		["src/client/ui/hud/Lane.luau"] = {
			REGULAR = { width = 330 },
			COMPACT = { width = 220 },
			newCard = function()
				return self.notice
			end,
			cardKind = function()
				return self.newThing
			end,
		},
		["Packages/Vide.lua"] = {
			source = source,
			mount = function(make: () -> any)
				make()
			end,
		},
		["src/client/factory/BuildingModel.luau"] = {
			new = function(props: any): any
				return { origin = props.origin, height = 4, model = {}, shapes = {}, parts = {}, shaped = {} }
			end,
			origin = function()
				return roblox.CFrame.new()
			end,
			cutsVersion = function()
				return 0
			end,
			destroy = nothing,
		},
		["src/client/factory/Effects.luau"] = { dust = nothing, ring = nothing, burst = nothing },
		["src/client/factory/Pops.luau"] = { placed = nothing, removed = nothing, upgraded = nothing },
		["src/client/factory/FloorProps.luau"] = {
			new = function()
				return {}
			end,
			cover = nothing,
			destroy = nothing,
		},
	}
	local load: (path: string) -> any
	local function jumpRect(): any
		local jump = self.jump
		return if jump
			then { left = jump.left, top = jump.top, right = jump.left + jump.width, bottom = jump.top + jump.height }
			else nil
	end
	stubs["src/client/ui/hud/Placed.luau"] = {
		picker = function()
			return self.picker
		end,
		rebuild = function()
			return self.rebuild
		end,
		pickerKind = function()
			return if self.picker then "sorter" else nil
		end,
		now = function()
			return load("src/client/ui/HudLayout").place({
				compact = self.compact,
				width = self.screen.X,
				height = self.screen.Y,
				strip = { left = 164, right = self.screen.X, height = 58 },
				order = true,
				guide = false,
				rush = false,
				building = Store.buildActive(),
				touch = Store.inputMode() == "touch",
				jump = jumpRect(),
				railButtons = 4,
			})
		end,
	}
	self.placed = stubs["src/client/ui/hud/Placed.luau"]

	-- As in the real one.
	stubs["src/client/ui/hud/Placed.luau"].jump = jumpRect
	load = place.loadWith({
		stubs = stubs,
		globals = {
			Instance = roblox.Instance,
			Ray = roblox.Ray,
			workspace = {
				CurrentCamera = {
					-- What is aimed at is where the aim is.
					WorldToViewportPoint = function()
						return { X = self.mouse.X, Y = self.mouse.Y, Z = 1 }
					end,
				},
			},
		},
		now = function()
			return clock
		end,
		services = {
			GuiService = {
				GetGuiInset = function()
					return roblox.Vector2.zero
				end,
			},
			Players = {
				LocalPlayer = {
					WaitForChild = function()
						return playerGui
					end,
					FindFirstChildOfClass = function()
						return playerGui
					end,
				},
			},
			RunService = {
				PreRender = {
					Connect = function(_, run: () -> ())
						step = run
					end,
				},
			},
			UserInputService = { TouchTapInWorld = { Connect = nothing } },
		},
	})
	local Sim = load("src/shared/sim/Sim")
	PlotView = load("src/client/factory/PlotView")
	Preview = load("src/client/build/Preview")
	Layout = load("src/client/factory/Layout")
	WorldConfig = load("src/shared/WorldConfig")
	world = Sim.new(load("src/shared/content/Content"))
	world:addPlot(PLOT, 2)
	view = PlotView.new(PLOT, roblox.Instance.new("Folder"), world, { cue = nothing, disturbed = nothing })
	PlotView.load(view, world, true)

	local function run(command: any)
		world:drainStats(PLOT)
		world:apply(PLOT, command)
		world:step()
		PlotView.apply(view, world, world:drainStats(PLOT).events)
	end
	run(FORGE)
	for id in view.keys do
		self.forge = id
	end

	-- What the card is about in each of the frames that go by in this many seconds, as "Forge" or "Forge, nothing, Forge".
	function self.watch(seconds: number, everyFrame: ((frame: number) -> ())?): string
		local seen: { string } = {}
		for index = 1, math.round(seconds / FRAME) do
			if everyFrame then
				everyFrame(index)
			end
			clock += FRAME
			step()
			local says = card()
			self.isLaidOut = says ~= nil
			local title = if says then says.title else "nothing"
			if seen[#seen] ~= title then
				table.insert(seen, title)
			end
		end
		return table.concat(seen, ", ")
	end
	function self.point(at: { number })
		self.mouse = roblox.Vector2.new(at[1], at[2])
	end
	-- Where the card is: its left, top, right and bottom.
	function self.cardAt(): (number, number, number, number)
		local left, bottom = frame.Position.X.Offset, frame.Position.Y.Offset
		return left, bottom - self.size.Y, left + self.size.X, bottom
	end
	function self.level(): string?
		local says = card()
		return if says then says.tag else nil
	end
	-- What it makes a minute, and what its Upgrade button says that would change.
	function self.rates(): (string, string)
		for _, line in card().lines do
			local out = if line.flow then line.flow.outputs[1] else nil
			if out and out.count then
				return out.text, offer().gives
			end
		end
		error("no rate")
	end
	-- The plot sped up, as by an overcharge, in permille.
	function self.speedUp(permille: number)
		run({ kind = "SetSpeed", permille = permille })
	end
	-- How many lines it has under the name.
	function self.lines(): number
		return #card().lines
	end
	-- Whether it steps out of the way for now.
	function self.isAside(): boolean
		return aside()
	end
	function self.isSolid(): boolean
		return solid()
	end
	function self.press(name: string)
		pressed[name]()
	end
	-- The building that a click in build mode would be for: none on the HUD, as in BuildMode.
	function self.under(): number?
		if stubs["src/client/build/Aim.luau"].isOverUi(self.mouse) then
			return nil
		end
		local building = PlotView.hit(view, self.floor, stubs["src/client/build/Aim.luau"].ray(self.mouse), {})
		return if building then building.id else nil
	end
	-- The server's answer to the first command that waits for one, and the real thing drawn.
	function self.answer()
		run(table.remove(pending, 1))
	end
	function self.place(typeId: string, x: number, z: number)
		run({ kind = "Place", typeId = typeId, floor = 1, x = x, z = z, rot = 0, tier = 1 })
	end
	function self.remove()
		run({ kind = "Remove", id = self.forge })
	end
	load("src/client/build/Inspect").start()
	self.watch(0.1)
	self.load = load
	return self
end

describe("The inspect card, with the mouse at rest on a machine", function()
	it("stays through an upgrade, however slow the server, and a second quick press buys the next Level", function()
		local game = start()
		game.point(ON_FORGE)
		expect(game.watch(2)).toBe("Forge")
		game.press("UpgradeHere")
		expect(game.watch(0.1)).toBe("Forge")
		game.press("UpgradeHere")
		expect(game.watch(3)).toBe("Forge")
		expect(game.level()).toBe("Level 3")
		game.answer()
		expect(game.watch(0.5)).toBe("Forge")
		game.answer()
		expect(game.watch(2)).toBe("Forge")
		expect(game.upgrades).toBe(2)
		expect(game.buildOpened).toBe(0)
	end)

	it("stays away while the card for something new is up, and comes up once that has gone", function()
		local game = start()
		game.point(ON_FORGE)
		expect(game.watch(1)).toBe("Forge")
		game.newThing = "moment"
		expect(game.watch(3)).toBe("nothing")
		-- With no card there is no button, so its key does nothing.
		game.press("UpgradeHere")
		expect(game.upgrades).toBe(0)
		game.newThing = nil
		expect(game.watch(0.1)).toBe("Forge")
		-- A find's card is small and to the side of nothing: only the big one sends it away.
		game.newThing = "summary"
		expect(game.watch(1)).toBe("Forge")
	end)

	it("says the rate it runs at now on its Upgrade button too, while something speeds the plot up", function()
		local game = start()
		game.point(ON_FORGE)
		game.watch(1)
		expect({ game.rates() }).toEqual({ "60/min", "60 → 120/min" })
		game.speedUp(1700)
		game.watch(1)
		expect({ game.rates() }).toEqual({ "102/min", "102 → 204/min" })
	end)

	it("lets go of a machine being upgraded once the mouse leaves it", function()
		local game = start()
		game.point(ON_FORGE)
		game.watch(1)
		game.press("UpgradeHere")
		game.watch(0.1)
		game.point({ 200, 200 })
		expect(game.watch(0.1)).toBe("nothing")
	end)

	it("doesn't flip to the items that pass in front of it", function()
		local game = start()
		game.point(ON_FORGE)
		game.watch(2)
		-- Two kinds of item by turns, close together and then with gaps, for 10 seconds.
		expect(game.watch(5, function(frame: number)
			game.inFront = if frame // 15 % 2 == 0 then "sunstone_ore" else "sunstone_bar"
		end)).toBe("Forge")
		expect(game.watch(5, function(frame: number)
			game.inFront = if frame // 15 % 2 == 0 then "sunstone_ore" else nil
		end)).toBe("Forge")
	end)
end)

describe("The inspect card, on the mouse's way to it", function()
	it("waits for a slow start from the very edge of the machine", function()
		local game = start()
		game.point(FORGE_EDGE)
		expect(game.watch(2)).toBe("Forge")
		-- A pixel a frame, down and to the right, onto the card and on across it.
		expect(game.watch(2, function(frame: number)
			game.point({ FORGE_EDGE[1] + frame, FORGE_EDGE[2] + frame })
		end)).toBe("Forge")
		-- At rest on the card, it stays.
		expect(game.watch(5)).toBe("Forge")
	end)

	it("isn't taken on the way by an item under the mouse", function()
		local game = start()
		game.point(FORGE_EDGE)
		game.watch(2)
		game.inFront = "sunstone_ore"
		game.point({ FORGE_EDGE[1] + 5, FORGE_EDGE[2] + 5 })
		expect(game.watch(0.45)).toBe("Forge")
		expect(game.watch(0.1)).toBe("Forge, Sunstone")
	end)

	it("goes half a second after the mouse left the machine, at rest or moving", function()
		for _, moves in { 0, 1 } do
			local game = start()
			game.point(FORGE_EDGE)
			game.watch(2)
			local function off(frame: number)
				game.point({ FORGE_EDGE[1] + 5, FORGE_EDGE[2] + frame % 2 * moves })
			end
			expect(game.watch(0.45, off)).toBe("Forge")
			expect(game.watch(0.1, off)).toBe("Forge, nothing")
			expect(game.watch(2, off)).toBe("nothing")
		end
	end)

	it("keeps waiting for a slow mouse that comes closer, for two seconds at the most", function()
		-- The card is 33 pixels from the machine's edge: at 25 pixels a second that is over a second away, and at 12
		-- nearly three.
		local function go(speed: number): (any, string)
			local game = start()
			game.point(FORGE_EDGE)
			game.watch(1)
			local seen = game.watch(3, function(frame: number)
				local along = math.min(frame * FRAME * speed, 60) * math.sqrt(0.5)
				game.point({ FORGE_EDGE[1] + along, FORGE_EDGE[2] + along })
			end)
			return game, seen
		end
		local slow, seen = go(25)
		expect(seen).toBe("Forge")
		expect(slow.watch(2)).toBe("Forge")
		local _, slowest = go(12)
		expect(slowest).toBe("Forge, nothing")
	end)

	it("goes once a mouse that was coming closer stops or turns back", function()
		for _, back in { 0, 1 } do
			local game = start()
			game.point(FORGE_EDGE)
			game.watch(1)
			expect(game.watch(0.3, function(frame: number)
				game.point({ FORGE_EDGE[1] + frame * 0.7, FORGE_EDGE[2] + frame * 0.7 })
			end)).toBe("Forge")
			local function off(frame: number)
				local along = math.max(18 - frame * back, 2) * 0.7
				game.point({ FORGE_EDGE[1] + along, FORGE_EDGE[2] + along })
			end
			expect(game.watch(0.35, off)).toBe("Forge")
			expect(game.watch(0.2, function(frame: number)
				off(frame + 21)
			end)).toBe("Forge, nothing")
		end
	end)

	it(
		"gives way to another machine at once, or within half a second where that is between the mouse and the card",
		function()
			for _, isBuilding in { false, true } do
				-- On the Forge, with another machine on each side of it.
				local function between(x: number): any
					local game = start()
					game.store.buildActive(isBuilding)
					game.place("cracker", 4, 14)
					game.place("cracker", 0, 14)
					game.point({ x, 500 })
					expect(game.watch(1)).toBe("Forge")
					return game
				end
				local left = between(410)
				left.point({ 380, 500 })
				expect(left.watch(FRAME)).toBe("Geode Cracker")

				-- Over the other one, on to the card.
				local over = between(590)
				expect(over.watch(1, function(frame: number)
					local along = math.min(frame, 30)
					over.point({ 602 + along, 502 + along })
				end)).toBe("Forge")

				-- To rest on it instead.
				local onto = between(590)
				onto.point({ 605, 505 })
				expect(onto.watch(0.45)).toBe("Forge")
				expect(onto.watch(0.1)).toBe("Forge, Geode Cracker")
			end
		end
	)

	it("goes at once when the mouse leaves some other way", function()
		local game = start()
		game.point(ON_FORGE)
		game.watch(1)
		game.point({ 200, 500 })
		expect(game.watch(0.1)).toBe("nothing")
	end)
end)

describe("The inspect card, with the HUD in front of its machine", function()
	it("goes half a second after the mouse is on the HUD, as when it leaves the machine", function()
		for _, isBuilding in { false, true } do
			local game = start()
			game.store.buildActive(isBuilding)
			-- Over the right half of the Forge.
			game.panel = { 520, 400, 700, 600 }
			game.point({ 510, 500 })
			expect(game.watch(1)).toBe("Forge")
			game.point({ 530, 510 })
			expect(game.watch(0.45)).toBe("Forge")
			expect(game.watch(0.1)).toBe("Forge, nothing")
			expect(game.watch(10)).toBe("nothing")
			-- Straight on to it, there is no card at all.
			game.point({ 560, 500 })
			expect(game.watch(1)).toBe("nothing")
			game.point({ 450, 500 })
			expect(game.watch(FRAME)).toBe("Forge")
		end
	end)
end)

describe("The inspect card, on leaving build mode with the mouse on the machine", function()
	it("has its Upgrade button at once, and F buys", function()
		for _, tool in { "place", "remove" } do
			local game = start()
			game.store.buildActive(true)
			game.store.buildTool(tool)
			game.point(ON_FORGE)
			expect(game.watch(1)).toBe("Forge")
			game.store.buildActive(false)
			expect(game.watch(FRAME)).toBe("Forge")
			game.press("UpgradeHere")
			expect(game.upgrades).toBe(1)
			expect(game.buildOpened).toBe(0)
			expect(game.watch(0.3)).toBe("Forge")
			expect(game.level()).toBe("Level 2")
		end
	end)

	it("has it with the mouse on the card too", function()
		local game = start()
		game.store.buildActive(true)
		game.point(FORGE_EDGE)
		game.watch(1)
		game.point({ FORGE_EDGE[1] + 40, FORGE_EDGE[2] + 40 })
		expect(game.watch(1)).toBe("Forge")
		game.store.buildActive(false)
		expect(game.watch(5)).toBe("Forge")
		game.press("UpgradeHere")
		expect(game.upgrades).toBe(1)
		expect(game.buildOpened).toBe(0)
	end)
end)

describe("The inspect card, where there's little room", function()
	it("is off the mouse near the corner, so the next machine gets its card and its clicks", function()
		for _, isBuilding in { false, true } do
			for _, height in { 150, 300, 420 } do
				local game = start()
				game.store.buildActive(isBuilding)
				-- Side by side, low on the right.
				game.screen = { X = 1600, Y = 800 }
				game.size = { X = 300, Y = height }
				game.place("forge", 10, 14)
				game.place("cracker", 12, 14)
				game.point({ 1390, 590 })
				expect(game.watch(1)).toBe("Forge")
				local left, top, right, bottom = game.cardAt()
				expect(1390 > left and 1390 < right and 590 > top and 590 < bottom).toBe(false)
				game.point({ 1410, 590 })
				-- At once, or after the wait where the card has gone up and to the right.
				game.watch(0.55)
				expect(game.watch(5)).toBe("Geode Cracker")
				expect(game.isSolid()).toBe(false)
				expect(game.under()).never.toBe(nil)
			end
		end
	end)

	it("lets the mouse through, but for its buttons, where it can only be over it", function()
		for _, isBuilding in { false, true } do
			local game = start()
			game.store.buildActive(isBuilding)
			game.size = { X = 1100, Y = 700 }
			game.place("cracker", 4, 14)
			game.point({ 590, 500 })
			expect(game.watch(1)).toBe("Forge")
			local left, top, right, bottom = game.cardAt()
			expect(590 > left and 590 < right and 500 > top and 500 < bottom).toBe(true)
			-- Its button is the card's.
			game.point({ right - 10, top + 10 })
			expect(game.watch(3)).toBe("Forge")
			expect(game.isSolid()).toBe(isBuilding)
			-- The rest of it isn't in the way of the machine under it.
			game.point({ 50, 50 })
			expect(game.watch(2)).toBe("nothing")
			game.point({ 590, 500 })
			expect(game.watch(1)).toBe("Forge")
			game.point({ 610, 500 })
			expect(game.watch(1)).toBe("Forge, Geode Cracker")
			expect(game.isSolid()).toBe(false)
			expect(game.under()).never.toBe(nil)
		end
	end)
end)

describe("The inspect card in build mode, for a machine only pointed at", function()
	local function building(): any
		local game = start()
		game.store.buildActive(true)
		game.point(FORGE_EDGE)
		expect(game.watch(1)).toBe("Forge")
		expect(game.under()).toBe(game.forge)
		return game
	end

	it("waits for the mouse, and once that is on it a click is for nothing under it", function()
		local game = building()
		expect(game.watch(2, function(frame: number)
			game.point({ FORGE_EDGE[1] + math.min(frame, 60), FORGE_EDGE[2] + math.min(frame, 60) })
		end)).toBe("Forge")
		game.point({ 500, 560 })
		expect(game.watch(FRAME)).toBe("Forge")
		-- Off the card and on the machine again: the click is the machine's, and the card is by the mouse again.
		expect(game.under()).toBe(game.forge)
		game.point({ 560, 620 })
		game.watch(FRAME)
		game.point({ 500, 560 })
		game.watch(1)
		game.point({ 640, 620 })
		expect(game.watch(1)).toBe("Forge")
		expect(game.under()).toBe(nil)
		expect(game.isSolid()).toBe(true)
	end)

	it("goes half a second after the mouse left the machine, and doesn't stop a click before that", function()
		local game = building()
		game.point({ FORGE_EDGE[1] + 5, FORGE_EDGE[2] })
		expect(game.watch(0.45)).toBe("Forge")
		expect(game.isSolid()).toBe(false)
		expect(game.watch(0.1)).toBe("Forge, nothing")
	end)

	it("doesn't wait with a tool on", function()
		for _, tool in { "upgrade", "remove" } do
			local game = building()
			game.store.buildTool(tool)
			expect(game.watch(1)).toBe("Forge")
			game.point({ FORGE_EDGE[1] + 5, FORGE_EDGE[2] })
			expect(game.watch(FRAME)).toBe("nothing")
			expect(game.isSolid()).toBe(false)
		end
	end)

	it("doesn't wait in the middle of a drag, nor with a building in hand", function()
		local game = building()
		game.isDragging = true
		game.point({ FORGE_EDGE[1] + 5, FORGE_EDGE[2] })
		expect(game.watch(FRAME)).toBe("nothing")

		local carrying = building()
		carrying.store.buildCarry("drill")
		expect(carrying.watch(FRAME)).toBe("nothing")

		-- With a part, there is only the part's card.
		local placing = building()
		placing.store.buildPart("drill")
		expect(placing.watch(1)).toBe("Drill")
		expect(placing.isSolid()).toBe(false)
	end)

	it("is short and off the picker on a phone, for a building with one", function()
		local game = building()
		game.compact = true
		game.screen = { X = 780, Y = 360 }
		game.size = { X = 182, Y = 41 }
		game.store.buildTarget({ id = game.forge })
		game.watch(1)
		expect(game.lines() > 0).toBe(true)
		game.picker = { left = 172, top = 180, right = 539, bottom = 274 }
		game.store.buildTarget(nil)
		game.watch(1)
		game.store.buildTarget({ id = game.forge })
		expect(game.watch(1)).toBe("Forge")
		expect(game.lines()).toBe(0)
		local left, top, right, bottom = game.cardAt()
		expect(left < 539 and right > 172 and top < 274 and bottom > 180).toBe(false)
		expect(left >= 0 and top >= 0 and right <= 780 and bottom <= 360).toBe(true)
	end)

	it("keeps off the Done button on a phone, for a building aimed at beside it", function()
		local game = building()
		game.store.inputMode("touch")
		game.compact = true
		-- A phone of 667 by 375, where a design pixel is 0.9 of one, with Roblox's jump button.
		game.screen = { X = 741, Y = 417 }
		game.jump = { left = 636, top = 317, width = 78, height = 78 }
		-- Forges all round Done.
		game.place("forge", 2, 12)
		game.place("forge", 4, 12)
		game.place("forge", 4, 14)
		-- A Drill's card at Level 2.
		game.size = { X = 210, Y = 80 }
		game.watch(0.1)
		-- Where Done is drawn: left of the jump button, its middle level with it.
		local done = { left = 636 - 10 - 62, top = 356 - 31, right = 636 - 10, bottom = 356 + 31 }
		local shown = 0
		for x = 400, 740, 17 do
			for y = 200, 416, 12 do
				game.point({ x, y })
				if game.watch(FRAME * 3) == "Forge" then
					shown += 1
					local left, top, right, bottom = game.cardAt()
					if left < done.right and right > done.left and top < done.bottom and bottom > done.top then
						error(`the card of a building at {x},{y} is over Done`)
					end
				end
			end
		end
		expect(shown > 300).toBe(true)
	end)

	it("keeps off the button that builds a floor again, for a building pointed at or picked", function()
		for _, screen in
			{
				{ compact = true, touch = true, size = { X = 741, Y = 417 }, card = { X = 210, Y = 80 } },
				{ compact = false, touch = false, size = SCREEN, card = CARD },
			} :: { any }
		do
			local game = building()
			local HudLayout = game.load("src/client/ui/HudLayout")
			game.store.inputMode(if screen.touch then "touch" else "mouse")
			game.compact, game.screen, game.size = screen.compact, screen.size, screen.card
			if screen.touch then
				game.jump = { left = 636, top = 317, width = 78, height = 78 }
			end
			local width, height = screen.size.X, screen.size.Y
			local look = HudLayout.of(screen.compact).rebuild
			local button =
				HudLayout.overBar(screen.compact, { width = width, height = height }, look.width, look.height)
			game.rebuild = button
			-- Forges all round it.
			for x = 0, 8, 2 do
				for z = 10, 18, 2 do
					game.place("forge", x, z)
				end
			end
			game.watch(0.1)
			local function isOver(): boolean
				local left, top, right, bottom = game.cardAt()
				return left < button.right and right > button.left and top < button.bottom and bottom > button.top
			end
			local shown = 0
			for x = button.left - 260, button.right + 40, 17 do
				for y = button.top - 160, button.bottom + 20, 12 do
					game.point({ x, y })
					if game.watch(FRAME * 3) == "Forge" then
						shown += 1
						if isOver() then
							error(`the card of a building at {x},{y} is over the button`)
						end
					end
				end
			end
			expect(shown > 200).toBe(true)
			game.store.buildTarget({ id = game.forge })
			expect(game.watch(1)).toBe("Forge")
			expect(isOver()).toBe(false)
			expect(game.isAside()).toBe(false)
			if screen.touch then
				-- With no room left but over the build bar, it steps aside rather than take the bar's presses.
				game.rebuild = { left = 0, top = 60, right = width, bottom = button.bottom }
				game.watch(1)
				expect(game.isAside()).toBe(true)
			end
		end
	end)

	it("steps aside on a phone rather than go over the build bar, while a notice is over the picker", function()
		local game = building()
		game.compact = true
		game.screen = { X = 780, Y = 360 }
		game.size = { X = 182, Y = 41 }
		-- As far as the right edge, where the Done button is on a phone.
		game.picker = { left = 164, top = 133, right = 780, bottom = 290 }
		game.store.buildTarget({ id = game.forge })
		game.watch(1)
		expect(game.isAside()).toBe(false)
		-- All the room between the picker and the top of the screen.
		game.notice = { left = 164, top = 20, right = 780, bottom = 125 }
		game.watch(1)
		expect(game.isAside()).toBe(true)
		game.notice = nil
		game.watch(1)
		expect(game.isAside()).toBe(false)
	end)

	it("says where it is while it stays put, for the pointers at the edge to keep clear of", function()
		local game = building()
		expect(game.placed.card).toBe(nil)
		game.store.buildTarget({ id = game.forge })
		game.watch(1)
		local left, top, right, bottom = game.cardAt()
		expect(game.placed.card).toEqual({ left = left, top = top, right = right, bottom = bottom })
		game.store.buildTarget(nil)
		game.point({ 50, 50 })
		game.watch(1)
		expect(game.placed.card).toBe(nil)
	end)

	it("stops clicks on the card of a machine that is picked", function()
		local game = building()
		game.store.buildTarget({ id = game.forge })
		game.watch(FRAME)
		expect(game.isSolid()).toBe(true)
		game.store.buildActive(false)
		game.store.buildTarget(nil)
		game.watch(FRAME)
		expect(game.isSolid()).toBe(false)
	end)
end)

describe("The inspect card, when the player or the machine has gone", function()
	it("goes at once, with the mouse on the card", function()
		for _, leave in { "floor", "remove" } do
			local game = start()
			game.point(FORGE_EDGE)
			game.watch(1)
			game.point({ FORGE_EDGE[1] + 60, FORGE_EDGE[2] + 60 })
			expect(game.watch(1)).toBe("Forge")
			if leave == "floor" then
				game.floor = 2
			else
				game.remove()
			end
			expect(game.watch(FRAME)).toBe("nothing")
		end
	end)

	it("goes at once for a machine picked in build mode, and the tools let go of it", function()
		local game = start()
		game.store.buildActive(true)
		game.store.buildTarget({ id = game.forge })
		expect(game.watch(2)).toBe("Forge")
		game.floor = 2
		expect(game.watch(FRAME)).toBe("nothing")
		expect(game.store.buildTarget()).toBe(nil)
		-- And it doesn't come back with the player.
		game.floor = 1
		expect(game.watch(1)).toBe("nothing")
	end)
end)
