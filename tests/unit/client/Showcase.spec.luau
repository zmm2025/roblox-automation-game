--!strict

local Content = require("../../../src/shared/content/Content")
local Showcase = require("../../../src/client/factory/Showcase")
local Sim = require("../../../src/shared/sim/Sim")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local TICKS = 1500

describe("the showcase factory", function()
	local world = Sim.new(Content)
	world:addPlot(1, 7)
	world:apply(1, { kind = "UnlockFloor", floor = Showcase.floors })
	world:apply(1, { kind = "LoadLayout", buildings = Showcase.layout() })
	for _ = 1, TICKS do
		world:stepPlot(1)
	end
	local stats = world:drainStats(1)

	it("fits together", function()
		local count = 0
		world:forEachBuilding(1, function()
			count += 1
		end)
		expect(count).toBe(#Showcase.layout())
	end)

	it("has some of every kind of building", function()
		local found: { [string]: boolean } = {}
		world:forEachBuilding(1, function(building)
			found[building.typeId] = true
		end)
		for _, def in Content.buildings do
			expect(`{def.id} {found[def.id] == true}`).toBe(`{def.id} true`)
		end
	end)

	it("makes and sells things from every layer", function()
		-- Every Prism Crystal goes into a Solar Crown.
		local items = { "sunstone_ore", "sunstone_bar", "glowglass", "prism_ore", "sun_prism", "gem_common" }
		for _, item in { "ember_ingot", "voltite_ore", "bolt_crystal", "stardust" } do
			table.insert(items, item)
		end
		for _, item in items do
			expect(`{item} {stats.soldCount[item] ~= nil}`).toBe(`{item} true`)
		end
	end)

	it("never has a machine stuck on something it can't use", function()
		expect(simkit.refusing(world)).toEqual({})
	end)

	it("keeps its Generator fuelled and sends Stardust through its tubes", function()
		local power = world:power(1)
		expect(power > 0).toBe(true)
		-- Only the tube's catcher puts anything on the belt in front of it.
		local caught = 0
		world:forEachItem(1, 6, function(lane)
			if lane.x == 10 and lane.z == 20 then
				caught += 1
			end
		end)
		expect(caught > 0).toBe(true)
	end)

	it("fills floors 1 to 3 with enough items for the highest quality", function()
		local items = 0
		world:forEachItem(1, nil, function()
			items += 1
		end)
		expect(items > 900).toBe(true)
	end)
end)
