--!strict

local harness = require("../../harness")
local place = require("../../place")
local roblox = require("@lune/roblox")

local describe, it, expect = harness.describe, harness.it, harness.expect

local CFrame, Vector3 = (roblox :: any).CFrame, (roblox :: any).Vector3

local PLOT, FLOOR, CELL_X, CELL_Z = 1, 2, 8, 8
local ID, KEY = 7, 77
local FRAME = 1 / 60

-- A machine 4 studs across and 6 high, with a low base and a tall body.
local function newDrawn(): any
	local WorldConfig = place.loadWith({})("src/shared/WorldConfig")
	local origin = WorldConfig.cellToWorld(PLOT, FLOOR, CELL_X, CELL_Z)
	local function part(y: number, height: number): any
		return {
			LocalTransparencyModifier = 0,
			Size = Vector3.new(4, height, 4),
			CFrame = origin * CFrame.new(0, y, 0),
		}
	end
	return {
		model = {},
		origin = origin,
		parts = { part(0.5, 1), part(3.5, 5) },
		sizes = { Vector3.new(4, 1, 4), Vector3.new(4, 5, 4) },
		offsets = { CFrame.new(0, 0.5, 0), CFrame.new(0, 3.5, 0) },
		shapes = { { at = CFrame.new(), boxes = { { min = { -2, 0, -2 }, max = { 2, 6, 2 } } } } },
	}
end

-- MachineFade by itself, with one machine and a camera.
local function newScene()
	local scene = {
		drawn = newDrawn(),
		-- The copy that stands in for it, and whether it has been taken down for a change that's on its way.
		early = nil :: any,
		isAway = false,
		isThere = true,
		building = false,
		-- Whether a tool is pointed at it, and when it was put down.
		isMarked = false,
		placedAt = nil :: number?,
		-- What Machines and FactoryView were last told of each model.
		arrows = {} :: { [any]: any },
		gone = {} :: { [any]: boolean },
		camera = { CFrame = CFrame.new() },
		fade = nil :: any,
	}
	local load = place.loadWith({
		workspace = { CurrentCamera = scene.camera },
		stubs = {
			["src/client/factory/BuildingModel.luau"] = {},
			["src/client/factory/PlotView.luau"] = {},
			["src/client/build/Ghosts.luau"] = {
				isMarked = function()
					return scene.isMarked
				end,
			},
			["src/client/factory/FactoryView.luau"] = {
				building = function()
					return if scene.isThere
						then { kind = "machine", key = KEY, drawn = scene.drawn, placedAt = scene.placedAt }
						else nil
				end,
				early = function(_, key: number)
					return if key == KEY then scene.early else nil
				end,
				isAway = function()
					return scene.isAway
				end,
				setGone = function(model, isGone: boolean)
					scene.gone[model] = isGone
				end,
			},
			["src/client/factory/Machines.luau"] = {
				setFaded = function(model, arrowGone)
					scene.arrows[model] = arrowGone
				end,
			},
			["src/client/sim/SimClient.luau"] = {
				localPlot = function()
					return PLOT
				end,
				isSubscribed = function()
					return true
				end,
				world = function()
					return {
						buildingAt = function(_, _, floor: number, x: number, z: number)
							return if floor == FLOOR and x == CELL_X and z == CELL_Z then { id = ID } else nil
						end,
					}
				end,
			},
			["src/client/state/Store.luau"] = {
				buildActive = function()
					return scene.building
				end,
			},
		},
	})
	scene.fade = load("src/client/camera/MachineFade")
	return scene
end

local function run(scene: any, frames: number)
	for _ = 1, frames do
		scene.fade.frame(FRAME)
	end
end

-- Puts the camera in the machine, or a long way off.
local function look(scene: any, isInside: boolean)
	local middle = scene.drawn.origin * CFrame.new(0, 3, 0)
	scene.camera.CFrame = if isInside then middle else middle * CFrame.new(0, 0, 30)
end

local function alphaOf(drawn: any): number
	return drawn.parts[2].LocalTransparencyModifier
end

describe("MachineFade", function()
	it("takes the arrow of a machine that goes with it, and brings it back", function()
		for _, building in { false, true } do
			local scene = newScene()
			scene.building = building
			look(scene, true)
			run(scene, 2)
			expect(scene.arrows[scene.drawn.model] < 1).toBe(true)
			run(scene, 20)
			expect(alphaOf(scene.drawn)).toBe(1)
			expect(scene.arrows[scene.drawn.model]).toBe(1)
			look(scene, false)
			run(scene, 2)
			expect(scene.arrows[scene.drawn.model] < 1).toBe(true)
			run(scene, 20)
			expect(alphaOf(scene.drawn)).toBe(0)
			expect(scene.arrows[scene.drawn.model]).toBe(nil)
		end
	end)

	it("fades one in front of what a shot is of to a ghost, with its whole arrow", function()
		local scene = newScene()
		look(scene, false)
		local eye = scene.camera.CFrame.Position
		for _ = 1, 20 do
			scene.fade.clear()
			scene.fade.between(PLOT, FLOOR, eye, eye + (scene.drawn.origin.Position + Vector3.yAxis * 3 - eye) * 1.2)
			run(scene, 1)
		end
		expect(alphaOf(scene.drawn)).toBeCloseTo(0.6, 1e-5)
		expect(scene.arrows[scene.drawn.model]).toBe(0)
	end)

	-- Looks from `away` studs in front of the machine at a player `behind` studs past it and `across` to one side, for a
	-- number of looks.
	local function watch(scene: any, away: number, behind: number, across: number, looks: number)
		local middle = scene.drawn.origin * CFrame.new(0, 3, 0)
		local eye, body = (middle * CFrame.new(0, 0, away)), {}
		for x = -1, 1 do
			for y = -2, 1 do
				table.insert(body, (middle * CFrame.new(across + x, y, -behind)).Position)
			end
		end
		scene.camera.CFrame = eye
		for _ = 1, looks do
			scene.fade.clear()
			scene.fade.look(PLOT, FLOOR, { eye = eye, depth = away + behind - 1, wide = 1.24, high = 0.7 }, body)
			run(scene, 5)
		end
	end

	it("fades one that hides the player well out, but not its base", function()
		local scene = newScene()
		watch(scene, 24, 8, 0, 5)
		expect(alphaOf(scene.drawn)).toBeCloseTo(0.8, 1e-5)
		expect(scene.drawn.parts[1].LocalTransparencyModifier).toBe(0)
		expect(scene.arrows[scene.drawn.model]).toBe(0)
	end)

	it("leaves one solid that only stands beside the player", function()
		local scene = newScene()
		watch(scene, 24, 3, 4.5, 5)
		expect(alphaOf(scene.drawn)).toBe(0)
	end)

	it("fades one that fills the view near the camera to a trace, base and all", function()
		local scene = newScene()
		watch(scene, 6, 8, 5, 5)
		expect(alphaOf(scene.drawn)).toBeCloseTo(0.94, 1e-5)
		expect(scene.drawn.parts[1].LocalTransparencyModifier).toBeCloseTo(0.94, 1e-5)
		expect(scene.gone[scene.drawn.model]).toBe(true)
	end)

	it("keeps one that a tool is pointed at plain to see, and under the pointer", function()
		local scene = newScene()
		scene.isMarked = true
		watch(scene, 6, 8, 0, 5)
		expect(alphaOf(scene.drawn)).toBeCloseTo(0.6, 1e-5)
		expect(scene.gone[scene.drawn.model]).toBe(false)
	end)

	it("leaves one solid that was just put down, unless it hides the player completely", function()
		local scene = newScene()
		scene.placedAt = os.clock()
		watch(scene, 24, 3, 1.6, 5)
		expect(alphaOf(scene.drawn)).toBe(0)
		scene.placedAt = os.clock() - 10
		watch(scene, 24, 3, 1.6, 5)
		expect(alphaOf(scene.drawn)).toBeCloseTo(0.8, 1e-5)
		local other = newScene()
		other.placedAt = os.clock()
		watch(other, 24, 3, 0, 5)
		expect(alphaOf(other.drawn)).toBeCloseTo(0.8, 1e-5)
	end)

	it("stays as it is for a moment once it is out of the way", function()
		local scene = newScene()
		watch(scene, 24, 8, 0, 5)
		watch(scene, 24, 8, 12, 2)
		expect(alphaOf(scene.drawn)).toBeCloseTo(0.8, 1e-5)
		watch(scene, 24, 8, 12, 8)
		expect(alphaOf(scene.drawn)).toBe(0)
	end)

	it("carries the fade over the player's own upgrade", function()
		for _, waits in { false, true } do
			local scene = newScene()
			look(scene, true)
			run(scene, 20)
			local old = scene.drawn
			-- It is taken down, and a copy of what it will be stands there, at once or in a moment.
			scene.isThere, scene.isAway = false, true
			if waits then
				run(scene, 5)
			end
			scene.early = newDrawn()
			run(scene, 1)
			expect(alphaOf(scene.early)).toBe(1)
			expect(scene.arrows[scene.early.model]).toBe(1)
			expect(scene.gone[scene.early.model]).toBe(true)
			expect(scene.gone[old.model]).toBe(false)
			-- Then the real one.
			scene.drawn = newDrawn()
			scene.isThere, scene.isAway, scene.early = true, false, nil
			run(scene, 1)
			expect(alphaOf(scene.drawn)).toBe(1)
			look(scene, false)
			run(scene, 20)
			expect(alphaOf(scene.drawn)).toBe(0)
		end
	end)

	it("forgets a machine that is sold", function()
		local scene = newScene()
		look(scene, true)
		run(scene, 20)
		scene.isThere = false
		run(scene, 1)
		expect(scene.gone[scene.drawn.model]).toBe(false)
		expect(scene.arrows[scene.drawn.model]).toBe(nil)
	end)
end)
