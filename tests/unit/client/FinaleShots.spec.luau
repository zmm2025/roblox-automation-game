--!strict
-- The finale and a Recore's scene, played whole on stand-ins on all six plots: what is in the picture on the Top Level,
-- held against the crown's, the Beacon's and the leaderboards' real shapes, the dark bars and the words.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox") :: any
local serde = require("@lune/serde")

local BeaconStack = require("../../../src/shared/BeaconStack")
local Boards = require("../../../src/shared/content/LeaderboardBoards")
local StarBeacon = require("../../../src/shared/content/StarBeacon")
local Visuals = require("../../../src/shared/content/Visuals")
local WorldConfig = require("../../../src/shared/WorldConfig")
local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local none = function() end
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
-- A computer's screen, a phone's, the widest window the pictures are taken in, and the widest screens there are.
local SHAPES = { 16 / 9, 667 / 375, 1913 / 865, 21 / 9 }
local NARROWEST, WIDEST = math.min(table.unpack(SHAPES)), math.max(table.unpack(SHAPES))
-- The dark bars, each a share of the picture's height.
local BAR = 0.06

-- Longer than in the game, as the camera is slow here.
local FRAME = 1 / 8

type Frame = { camera: any, field: number }
type Played = {
	-- While the crown grows and is held on, and while the words are up over the Beacon.
	crown: { Frame },
	star: { Frame },
	-- The words, from the top of the picture, as shares of its height.
	words: { top: number, bottom: number },
	-- Whether the words were still up when the scene was over.
	left: boolean,
}

local lock = serde.decode("json", fs.readFile("assets/assets.lock.json"))

local function partOf(model: string, name: string): any
	for _, part in lock[model].parts do
		if part.name == name then
			return part
		end
	end
	error(`no {name} in {model}`)
end

local function inWorld(plot: number, x: number, y: number, z: number): any
	return Vector3.new(WorldConfig.plotToWorldXYZ(plot, x, y, z))
end

-- The rims of an upright cylinder that a part turns inside, in the plot's own space.
local function round(plot: number, x: number, z: number, low: number, high: number, radius: number): { any }
	local list = {}
	for step = 1, 24 do
		local angle = step / 24 * 2 * math.pi
		for _, y in { low, high } do
			table.insert(list, inWorld(plot, x + radius * math.cos(angle), y, z + radius * math.sin(angle)))
		end
	end
	return list
end

-- The crown on its stand, `scale` times as big as modelled about the foot of its body (see CoreTier).
local function crownPoints(plot: number, scale: number): { any }
	local cellX, cellZ = WorldConfig.rectCentre(WorldConfig.CORE)
	local body, gem = partOf("core_crown", "Body"), partOf("core_crown", "Spin")
	local x = (cellX + 0.5) * WorldConfig.CELL + body.cframe[1]
	local z = (cellZ + 0.5) * WorldConfig.CELL + body.cframe[3]
	local list = {}
	for _, part in { body, gem } do
		local middle, half = part.cframe[2], part.size[2] / 2
		local low = WorldConfig.RIM_Y + (middle - half) * scale
		local high = WorldConfig.RIM_Y + (middle + half) * scale
		local radius = math.max(part.size[1], part.size[3]) / 2 * scale
		table.move(round(plot, x, z, low, high, radius), 1, 48, #list + 1, list)
	end
	return list
end

-- The star on a finished Beacon.
local function starPoints(plot: number, tier: number): { any }
	local plan = BeaconStack.plan(tier)
	local star = partOf(Visuals.beacon.crown, "Spin")
	local foot = WorldConfig.RIM_Y + BeaconStack.crownY(plan, plan.segments)
	local low = foot + (star.cframe[2] - star.size[2] / 2) * plan.crownScale
	return round(
		plot,
		WorldConfig.FLOOR_SIZE / 2,
		Visuals.beacon.backStuds,
		low,
		WorldConfig.RIM_Y + plan.height,
		star.size[1] / 2 * plan.across
	)
end

-- Where a point is in a picture: from its left and its top, as shares of its height, with its middle at 0 across. Nil
-- when it is behind the camera.
local function seen(frame: Frame, point: any): (number?, number)
	local at = frame.camera:Inverse() * point
	if at.Z > -0.1 then
		return nil, 0
	end
	local high = 2 * math.tan(math.rad(frame.field) / 2) * -at.Z
	return at.X / high, 0.5 - at.Y / high
end

-- How high and low some points come in a picture, or an error when one is off its side in the narrowest. Every shape sees
-- as far up and down.
local function spread(frame: Frame, points: { any }, what: string): (number, number)
	local top, bottom = math.huge, -math.huge
	for _, point in points do
		local x, y = seen(frame, point)
		if x == nil or math.abs(x) > NARROWEST / 2 then
			error(`{what} is off the side`)
		end
		top, bottom = math.min(top, y), math.max(bottom, y)
	end
	return top, bottom
end

-- The name of a leaderboard whose back can be seen in the widest picture, if any.
local function backSeen(frame: Frame): string?
	local board = partOf("board", "Body")
	local reach, high, deep = board.size[1] / 2, board.size[2], board.size[3] / 2
	for _, stand in Boards.stands do
		local x, z = Boards.position(stand.angle)
		local at = CFrame.new(x, WorldConfig.RIM_Y, z) * CFrame.Angles(0, math.rad(stand.angle), 0)
		-- Its screen is on the side it looks to.
		if (at:Inverse() * frame.camera.Position).Z > 0 then
			for across = -4, 4 do
				for up = 0, 4 do
					local acrossAt, y = seen(frame, at * Vector3.new(across / 4 * reach, up / 4 * high, deep))
					if acrossAt and math.abs(acrossAt) < WIDEST / 2 and y > BAR and y < 1 - BAR then
						return stand.name
					end
				end
			end
		end
	end
	return nil
end

-- Plays a scene on a plot: the full finale when `from` is 0, or a Recore's, which grows the crown and, when there is a
-- `to`, the Beacon.
local function play(plot: number, from: number?, to: number?, full: boolean): Played
	local ui: any
	local played: Played = { crown = {}, star = {}, words = { top = 1, bottom = 0 }, left = true }
	local list: { Frame }? = nil
	local isLit = false
	-- What is to happen later, and when.
	local now = 0
	local later: { { at: number, what: () -> () } } = {}
	ui = uikit.new({
		["src/client/state/Comfort.luau"] = {
			still = function()
				return false
			end,
			shake = function()
				return 0
			end,
			particles = function()
				return 0
			end,
		},
		["src/client/camera/CameraHold.luau"] = {
			field = function()
				return 70
			end,
			take = none,
			give = none,
		},
		["src/client/factory/Effects.luau"] = { ring = none },
		["src/client/juice/CoreGlow.luau"] = { surge = none },
		["src/client/juice/SceneClock.luau"] = {
			new = function()
				return function()
					return now
				end
			end,
		},
		["src/client/juice/ScenePads.luau"] = { hide = none, show = none },
		["src/client/juice/Shake.luau"] = { setRumble = none, add = none },
		["src/client/play/Cues.luau"] = { play = none },
		["src/client/sim/SimClient.luau"] = {
			localPlot = function()
				return plot
			end,
			isSubscribed = function()
				return false
			end,
		},
		["src/client/world/CoreTier.luau"] = {
			isPending = function()
				return true
			end,
			-- What Finale used to ask.
			crownAt = function()
				local x, z = WorldConfig.rectCentre(WorldConfig.CORE)
				return inWorld(plot, (x + 0.5) * WorldConfig.CELL, WorldConfig.RIM_Y, (z + 0.5) * WorldConfig.CELL)
			end,
			reveal = function(_, wait: number)
				if wait > 0.5 then
					list = played.crown
					table.insert(later, {
						at = now + wait,
						what = function()
							if to then
								-- On the way to the Beacon.
								list = nil
							end
						end,
					})
				end
				return nil
			end,
		},
		["src/client/world/StarBeacons.luau"] = {
			takePending = function(): (number?, number?)
				return from, to
			end,
			groundOf = function()
				local at = inWorld(plot, WorldConfig.FLOOR_SIZE / 2, WorldConfig.RIM_Y, Visuals.beacon.backStuds)
				return CFrame.lookAt(at, Vector3.new(0, at.Y, 0))
			end,
			starAt = function(_, tier: number)
				local plan = BeaconStack.plan(tier)
				local up = WorldConfig.RIM_Y + plan.height - Visuals.beacon.crownStuds * plan.crownScale * 0.38
				return inWorld(plot, WorldConfig.FLOOR_SIZE / 2, up, Visuals.beacon.backStuds)
			end,
			grow = function(_, _, _, wait: number, hooks: any)
				table.insert(later, {
					at = now + wait,
					what = function()
						hooks.lit(Vector3.zero)
					end,
				})
			end,
			flare = none,
			finish = none,
		},
	})
	local camera = ui.newInstance("Camera", true)
	local x, y, z = WorldConfig.plotToWorldXYZ(plot, 30, -30, 60)
	camera.CFrame = CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(0, y, 0))
	camera.FieldOfView = 70
	camera.ViewportSize = roblox.Vector2.new(1920, 1080)
	ui.workspace.CurrentCamera = camera
	local root: any = { Position = Vector3.new(x, y, z), CFrame = CFrame.new(x, y, z) }
	ui.services.Players.LocalPlayer.Character = { PrimaryPart = root }
	ui.services.Players.LocalPlayer.WaitForChild = none

	local Store = ui.load("src/client/state/Store")
	local Vide = ui.load("Packages/Vide")
	local gui = ui.newInstance("ScreenGui", true)
	Vide.mount(function()
		return ui.load("src/client/ui/hud/FinaleView")()
	end, gui)
	local lit: any = nil
	for _, one in ui.inside(gui) do
		if one.Name == "Lit" then
			lit = one
		end
	end
	assert(lit, "the words over the finale")
	for _, line in lit:GetChildren() do
		if line.Name == "Title" or line.Name == "Level" then
			local high = lit.Size.Y.Scale
			local top = lit.Position.Y.Scale
				- lit.AnchorPoint.Y * high
				+ (line.Position.Y.Scale - line.AnchorPoint.Y * line.Size.Y.Scale) * high
			played.words.top = math.min(played.words.top, top)
			played.words.bottom = math.max(played.words.bottom, top + line.Size.Y.Scale * high)
		end
	end

	-- The last way through the shaft is the one back.
	local ShaftPath = ui.load("src/client/juice/ShaftPath")
	local way, ways = ShaftPath.way, 0
	ShaftPath.way = function(...)
		ways += 1
		if ways == 2 then
			list = nil
		end
		return way(...)
	end

	local drawing: thread? = nil
	ui.services.RunService.PreRender.Wait = function()
		drawing = coroutine.running()
		coroutine.yield()
	end
	local Finale = ui.load("src/client/juice/Finale")
	local began = false
	coroutine.wrap(function()
		if full then
			Finale.play(5, 1)
		else
			Finale.recored(3, 1)
		end
	end)()
	repeat
		local finale = Store.finale()
		if finale and finale.lit and not isLit then
			isLit = true
			list = played.star
		end
		began = began or Store.cinematic() ~= nil
		if list then
			table.insert(list, { camera = camera.CFrame, field = camera.FieldOfView })
		end
		-- Whether there is anything of the words as the HUD comes back.
		played.left = lit.Visible
		ui.run(FRAME)
		now += FRAME
		for index = #later, 1, -1 do
			if later[index].at <= now then
				local due = later[index].what
				table.remove(later, index)
				due()
			end
		end
		local waiting = drawing
		if waiting then
			drawing = nil
			assert(coroutine.resume(waiting))
		end
	until (began and Store.cinematic() == nil) or now > 30
	expect(began and now < 30).toBe(true)
	return played
end

describe("the finale's and a Recore's shots", function()
	local TIERS = #StarBeacon
	-- On each plot, the finale, and a Recore before there is a Beacon and with the lowest and the tallest that one gives.
	-- The ones between are played on one plot, as the plots only differ by where the camera stands.
	local recores: { { Played } } = {}
	local finales: { Played } = {}
	for plot = 1, WorldConfig.PLOT_COUNT do
		recores[plot] = { [0] = play(plot, nil, nil, false) }
		for tier = 2, TIERS, if plot == 1 then 1 else TIERS - 2 do
			recores[plot][tier] = play(plot, tier - 1, tier, false)
		end
		finales[plot] = play(plot, 0, 1, true)
	end

	it("has the whole gem on its stand between the bars, from as modelled to its biggest", function()
		local scales = Visuals.coreRecore.crownScales
		for plot, list in recores do
			for _, played in list do
				expect(#played.crown > 5).toBe(true)
				for _, scale in { scales[1], scales[#scales] + 0.04 } do
					local points = crownPoints(plot, scale)
					for _, frame in played.crown do
						local top, bottom = spread(frame, points, "the crown")
						if top < BAR + 0.01 or bottom > 1 - BAR - 0.01 then
							error(string.format("plot %d: the crown is at %.2f to %.2f", plot, top, bottom))
						end
					end
				end
			end
		end
	end)

	it("never shows the back of a leaderboard", function()
		for plot = 1, WorldConfig.PLOT_COUNT do
			local all = table.clone(recores[plot])
			table.insert(all, finales[plot])
			for _, played in all do
				for _, list in { played.crown, played.star } do
					for _, frame in list do
						local name = backSeen(frame)
						if name then
							error(`plot {plot}: the back of {name}`)
						end
					end
				end
			end
		end
	end)

	it("has the whole star under the bar and over the words, on a Beacon of any height", function()
		local function check(plot: number, tier: number, played: Played)
			expect(#played.star > 5).toBe(true)
			expect(played.words.bottom < 1 - BAR).toBe(true)
			local points = starPoints(plot, tier)
			for _, frame in played.star do
				local top, bottom = spread(frame, points, "the star")
				if top < BAR + 0.02 or bottom > played.words.top - 0.05 then
					error(
						string.format(
							"plot %d, level %d: the star is at %.2f to %.2f, the words at %.2f to %.2f",
							plot,
							tier,
							top,
							bottom,
							played.words.top,
							played.words.bottom
						)
					)
				end
			end
		end
		for plot = 1, WorldConfig.PLOT_COUNT do
			check(plot, 1, finales[plot])
			for tier, played in recores[plot] do
				if tier > 0 then
					check(plot, tier, played)
				end
			end
		end
	end)

	it("doesn't have the crown standing in front of the Beacon or behind the middle of the words", function()
		local scales = Visuals.coreRecore.crownScales
		local function check(plot: number, tier: number, played: Played)
			local points = crownPoints(plot, scales[#scales])
			for _, frame in played.star do
				for _, point in points do
					local x = seen(frame, point)
					if x and math.abs(x) < 0.45 then
						error(string.format("plot %d, level %d: the crown is %.2f from the middle", plot, tier, x))
					end
				end
			end
		end
		for plot = 1, WorldConfig.PLOT_COUNT do
			check(plot, 1, finales[plot])
			for tier, played in recores[plot] do
				if tier > 0 then
					check(plot, tier, played)
				end
			end
		end
	end)

	it("has the words gone by when the HUD is back", function()
		for plot = 1, WorldConfig.PLOT_COUNT do
			expect(finales[plot].left).toBe(false)
			expect(recores[plot][2].left).toBe(false)
		end
	end)
end)
