--!strict

local fs = require("@lune/fs")

local harness = require("../../harness")
local kit = require("../build/kit")
local place = require("../../place")

local Preview = place.load("src/client/build/Preview")
local Stalled = place.load("src/client/guide/Stalled")
local Strings = place.load("src/shared/content/Strings")

local describe, it, expect = harness.describe, harness.it, harness.expect

local QUEST = "1 9"

-- A Drill whose Belts go into the Core, but for one, with the plot looked over all at once.
local function gapped(): (any, any)
	local belts: { { any } } = { { "drill", 11, 17, kit.S } }
	for z = 19, 21 do
		if z ~= 20 then
			table.insert(belts, { "belt" :: any, 11, z, kit.S })
		end
	end
	return kit.world(belts), Stalled.new(math.huge)
end

local function askOf(world: any, asked: { number }?): () -> any
	return function()
		if asked then
			asked[1] += 1
		end
		return {
			preview = Preview.new(world, 1),
			wanted = { "sunstone_ore" },
			options = {
				knows = function()
					return false
				end,
				has = function()
					return true
				end,
				floors = 1,
				standing = 1,
				jams = world:jams(1),
			},
		}
	end
end

describe("a quest that has stopped", function()
	it("is only looked at once nothing has counted for a while", function()
		local world, stalled = gapped()
		local preview = Preview.new(world, 1)
		local asked = { 0 }
		stalled:count(0, QUEST, 5)
		expect((stalled:look(3, "a", preview, askOf(world, asked)))).toBe(nil)
		-- One more counts.
		stalled:count(3, QUEST, 6)
		expect((stalled:look(6, "a", preview, askOf(world, asked)))).toBe(nil)
		expect(asked[1]).toBe(0)
		stalled:count(8, QUEST, 6)
		expect(stalled:look(8, "a", preview, askOf(world, asked)).id).toBe("draw_belt")
		expect(asked[1]).toBe(1)
	end)

	it("is not looked at again in every frame", function()
		local world, stalled = gapped()
		local preview = Preview.new(world, 1)
		local asked = { 0 }
		stalled:count(0, QUEST, 5)
		for tenth = 100, 140 do
			stalled:look(tenth / 10, "a", preview, askOf(world, asked))
		end
		expect(asked[1]).toBe(1)
		stalled:look(10 + Stalled.AGAIN_SECONDS, "a", preview, askOf(world, asked))
		expect(asked[1]).toBe(2)
	end)

	it("is left alone from when the line runs again", function()
		local world, stalled = gapped()
		stalled:count(0, QUEST, 5)
		expect(stalled:look(10, "a", Preview.new(world, 1), askOf(world)).id).toBe("draw_belt")
		kit.apply(world, { { kind = "Place", typeId = "belt", floor = 1, x = 11, z = 20, rot = kit.S, tier = 1 } })
		expect((stalled:look(11, "b", Preview.new(world, 1), askOf(world)))).toBe(nil)
	end)

	it("keeps what it said while it looks again, unless that is done", function()
		local world = gapped()
		-- A search that takes many frames.
		local at = 0
		local stalled = Stalled.new(1, function()
			at += 1
			return at
		end)
		local preview = Preview.new(world, 1)
		stalled:count(0, QUEST, 5)
		stalled:look(10, "a", preview, askOf(world))
		for _ = 1, 10_000 do
			stalled:run(1)
		end
		expect(stalled:look(10, "a", preview, askOf(world)).id).toBe("draw_belt")
		-- Something else is built.
		kit.apply(world, { { kind = "Place", typeId = "belt", floor = 1, x = 2, z = 2, rot = kit.S, tier = 1 } })
		expect(stalled:look(11, "b", Preview.new(world, 1), askOf(world)).id).toBe("draw_belt")
		-- The Belt it asked for is.
		kit.apply(world, { { kind = "Place", typeId = "belt", floor = 1, x = 11, z = 20, rot = kit.S, tier = 1 } })
		expect((stalled:look(12, "c", Preview.new(world, 1), askOf(world)))).toBe(nil)
	end)

	it("forgets what it said for another quest", function()
		local world, stalled = gapped()
		stalled:count(0, QUEST, 5)
		stalled:look(10, "a", Preview.new(world, 1), askOf(world))
		stalled:count(11, "2 1", 0)
		expect((stalled:look(12, "a", Preview.new(world, 1), askOf(world)))).toBe(nil)
	end)
end)

describe("the step to get it going", function()
	local function step(fix: any, changes: { [string]: any }?): any
		local state: any = {
			goal = { kind = "sell", item = "glow_lantern", count = 100 },
			left = 50,
			bag = 0,
			bagSize = 10,
			isBuilding = false,
			price = 100,
			cash = 1_000,
			part = nil,
			standing = 3,
			earns = true,
		}
		for key, value in (changes or {}) :: { [string]: any } do
			state[key] = if value == "none" then nil else value
		end
		return Stalled.step(fix, state)
	end
	local SPOT = { x = 5, z = 5, width = 2, depth = 2 }
	local crafter = { id = "place_machine", floor = 3, pick = "assembler", part = "assembler", item = "glow_lantern" }

	it("sends the player home, and to the floor it is on", function()
		expect(step(crafter, { standing = "none" }).id).toBe("go_home")
		local go = step(crafter, { standing = 1 })
		expect(`{go.id} {go.anchor}`).toBe("go_floor floor3")
	end)

	it("never asks for what they can't pay for", function()
		expect(step(crafter, { cash = 99 }).id).toBe("wait_part")
		expect(step(crafter, { cash = 99 }).part).toBe("assembler")
		-- With nothing that sells, there is only the pickaxe.
		local mine = step(crafter, { cash = 99, earns = false })
		expect(`{mine.id} {mine.target}`).toBe("save_part ore")
		expect(step(crafter, { cash = 99, earns = false, bag = 10 }).id).toBe("first_sale")
		expect(step(crafter, { cash = 100 }).id).toBe("place_crafter")
	end)

	it("says to pick the part until it is in hand", function()
		expect(step(crafter).pick).toBe("assembler")
		expect(step(crafter, { part = "assembler" }).pick).toBe(nil)
	end)

	it("says it in layer 1's words where it can", function()
		local function idOf(fix: any): string
			fix.floor = 3
			return step(fix).id
		end
		expect(idOf({ id = "place_machine", pick = "forge", part = "forge", spot = SPOT, onBelt = true })).toBe(
			"place_forge"
		)
		expect(idOf({ id = "place_machine", pick = "forge", part = "forge", spot = SPOT })).toBe("place_forge_drill")
		expect(idOf({ id = "place_machine", pick = "forge", part = "forge" })).toBe("place_machine")
		expect(idOf({ id = "place_drill", pick = "drill", item = "sunstone_ore", rocks = { SPOT } })).toBe(
			"place_drill"
		)
		expect(idOf({ id = "place_drill", pick = "drill", item = "geode", rocks = { SPOT } })).toBe("gem_drill")
		expect(idOf({ id = "place_drill", pick = "drill", item = "prism_ore", rocks = { SPOT } })).toBe(
			"place_drill_on"
		)
	end)

	it("is another step in another place, and points nowhere when any place will do", function()
		local one = step({ id = "draw_belt", floor = 3, pick = "belt", path = { { x = 1, z = 1 }, { x = 1, z = 2 } } })
		local other =
			step({ id = "draw_belt", floor = 3, pick = "belt", path = { { x = 4, z = 1 }, { x = 4, z = 2 } } })
		expect(one.at ~= other.at).toBe(true)
		expect(one.target).toBe("fix")
		expect(step(crafter).target).toBe(nil)
	end)

	it("has words for everything there is to say", function()
		local source = fs.readFile("src/client/guide/Mend.luau") .. fs.readFile("src/client/guide/Stalled.luau")
		local seen = 0
		for id in string.gmatch(source, 'id = "([%w_]+)"') do
			seen += 1
			expect(`{id} {Strings.tutorial[id] ~= nil}`).toBe(`{id} true`)
		end
		expect(seen > 8).toBe(true)
	end)
end)
