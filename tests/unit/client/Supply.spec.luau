--!strict

local factories = require("./factories")
local harness = require("../../harness")
local mending = require("./mending")
local place = require("../../place")

local Preview = place.load("src/client/build/Preview")
local Supply = place.load("src/client/guide/Supply")

local describe, it, expect = harness.describe, harness.it, harness.expect

local RUN_TICKS = 1_500

local function names(list: { [string]: any }): string
	local items: { string } = {}
	for item in list do
		table.insert(items, item)
	end
	table.sort(items)
	return table.concat(items, " ")
end

describe("what a whole plot sells", function()
	-- Sorters, Bridges, Lifts, Splitters, Cash Portals and machines that take two things are all in these.
	for _, case in
		{
			{ 2, 7, { "2-rich-forge", "2-geode-left-cracker" } },
			{ 3, 8, { "3-crown", "3-lantern-1" } },
			{ 4, 8, { "4-engine", "4-power" } },
			{ 5, 9, { "5-battery", "4-magma" } },
		} :: { { any } }
	do
		it(`is what the simulation sells, on layer {case[1]}`, function()
			local factory = factories.by(case[1], case[2], case[3])
			local world = factory.world
			local supply = Supply.of(Preview.new(world, 1), { knows = factory.knows })
			mending.run(world, mending.WARM_TICKS)
			world:drainStats(1)
			mending.run(world, RUN_TICKS)
			local sold = world:drainStats(1).soldCount
			-- The rarest Gems may not have come up.
			for item in supply.sold do
				if string.find(item, "^gem_") then
					supply.sold[item], sold[item] = nil, nil
				end
			end
			expect(names(sold)).toBe(names(supply.sold))
		end)
	end

	it("stops with what is stuck on a belt, but for what a machine takes more of", function()
		local factory = factories.by(3, 8, { "3-crown" })
		local preview = Preview.new(factory.world, 1)
		local function sells(stuck: any): boolean
			return Supply.of(preview, { knows = factory.knows, stuck = stuck }).sold.sun_prism ~= nil
		end
		local open = Supply.of(preview, { knows = factory.knows })
		local crafter: any = nil
		preview:each(function(building)
			crafter = if building.typeId == "assembler" then building else crafter
		end)
		local lens = open.joined.brought[crafter].prism_lens.building
		expect(sells({ [lens] = true })).toBe(false)
		expect(sells({ [lens] = "prism_ore" })).toBe(false)
		expect(sells({ [lens] = "prism_lens" })).toBe(true)
	end)
end)
