--!strict

local Content = require("../../../src/shared/content/Content")
local Showcase = require("../../../src/client/factory/Showcase")
local Sim = require("../../../src/shared/sim/Sim")
local Visuals = require("../../../src/shared/content/Visuals")
local harness = require("../../harness")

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

	it("has some of every kind of building there is a model for", function()
		local found: { [string]: boolean } = {}
		world:forEachBuilding(1, function(building)
			found[building.typeId] = true
		end)
		for _, def in Content.buildings do
			expect(found[def.id] == true).toBe(not Visuals.buildings[def.id].placeholder)
		end
	end)

	it("makes and sells things from every layer", function()
		for _, item in { "sunstone_ore", "sunstone_bar", "glowglass", "prism_lens", "sun_prism", "gem_common" } do
			expect(stats.soldCount[item] ~= nil).toBe(true)
		end
	end)

	it("fills floors 1 to 3 with enough items for the highest quality", function()
		local items = 0
		world:forEachItem(1, nil, function()
			items += 1
		end)
		expect(items > 900).toBe(true)
	end)
end)
