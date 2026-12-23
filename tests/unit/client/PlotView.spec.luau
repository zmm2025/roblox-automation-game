--!strict
-- A plot's version goes up with every building drawn, drawn anew or taken down. The search for the building under the
-- pointer keeps its boxes until it does (see Footprints), so a change that left it alone would leave the pointer on what
-- was there before. The simulation is real; the models and effects are stand-ins, as there's no 3D world here.

local roblox = require("@lune/roblox") :: any

local harness = require("../../harness")
local place = require("../../place")

local it, expect = harness.it, harness.expect

local function nothing() end

local drawings = 0
local STUBS: { [string]: any } = {
	["src/client/factory/BuildingModel.luau"] = {
		new = function(props: any): any
			drawings += 1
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

local load = place.loader(STUBS, {
	Instance = roblox.Instance,
	Vector3 = roblox.Vector3,
	CFrame = roblox.CFrame,
	Ray = roblox.Ray,
})
local Content = load("src/shared/content/Content")
local PlotView = load("src/client/factory/PlotView")
local Sim = load("src/shared/sim/Sim")

local PLOT = 1

-- A plot drawn as FactoryView draws it: loaded once, then given each tick's changes.
local function plot(): any
	local world = Sim.new(Content)
	world:addPlot(PLOT, 1)
	local view = PlotView.new(PLOT, roblox.Instance.new("Folder"), world, { cue = nothing, disturbed = nothing })
	PlotView.load(view, world, true)
	local self = { world = world, view = view }
	-- Runs a command and draws the tick it lands in. Returns how much the version went up.
	function self.run(command: any): number
		local before = view.version
		world:drainStats(PLOT)
		world:apply(PLOT, command)
		world:step()
		PlotView.apply(view, world, world:drainStats(PLOT).events)
		return view.version - before
	end
	function self.idOf(typeId: string): number
		for _, building in view.buildings do
			if building.typeId == typeId then
				return building.id
			end
		end
		error(`no {typeId} is drawn`)
	end
	return self
end

local FORGE = { kind = "Place", typeId = "forge", floor = 1, x = 2, z = 14, rot = 0, tier = 1 }

it("raises the plot's version when a building is added", function()
	local here = plot()
	expect(here.run(FORGE) > 0).toBe(true)
	expect(here.idOf("forge") > 0).toBe(true)
end)

it("raises it when a building is upgraded, with the new model under the same key", function()
	local here = plot()
	here.run(FORGE)
	local id = here.idOf("forge")
	local before = PlotView.find(here.view, id)
	expect(here.run({ kind = "SetTier", id = id, tier = 2 }) > 0).toBe(true)
	local after = PlotView.find(here.view, id)
	expect(after.tier).toBe(2)
	expect(after == before).toBe(false)
end)

it("raises it when a building is removed", function()
	local here = plot()
	here.run(FORGE)
	expect(here.run({ kind = "Remove", id = here.idOf("forge") }) > 0).toBe(true)
	expect((next(here.view.buildings))).toBe(nil)
end)

it("raises it when a building is taken down ahead of time, and when it is put back", function()
	local here = plot()
	here.run(FORGE)
	local id = here.idOf("forge")
	local before = here.view.version
	PlotView.vanish(here.view, id, true)
	local between = here.view.version
	expect(between > before).toBe(true)
	PlotView.unvanish(here.view, id)
	expect(here.view.version > between).toBe(true)
end)

it("leaves it alone when nothing changes", function()
	local here = plot()
	here.run(FORGE)
	local before, drawn = here.view.version, drawings
	for _ = 1, 20 do
		here.world:step()
		PlotView.apply(here.view, here.world, here.world:drainStats(PLOT).events)
	end
	expect(here.view.version).toBe(before)
	expect(drawings).toBe(drawn)
end)
