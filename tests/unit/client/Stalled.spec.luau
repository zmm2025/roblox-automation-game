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
local WANTED = { "sunstone_ore" }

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
		expect((stalled:look(3, "a", preview, WANTED, askOf(world, asked)))).toBe(nil)
		-- One more counts.
		stalled:count(3, QUEST, 6)
		expect((stalled:look(6, "a", preview, WANTED, askOf(world, asked)))).toBe(nil)
		expect(asked[1]).toBe(0)
		stalled:count(8, QUEST, 6)
		expect(stalled:look(8, "a", preview, WANTED, askOf(world, asked)).id).toBe("draw_belt")
		expect(asked[1]).toBe(1)
	end)

	it("is not looked at again in every frame", function()
		local world, stalled = gapped()
		local preview = Preview.new(world, 1)
		local asked = { 0 }
		stalled:count(0, QUEST, 5)
		for tenth = 100, 140 do
			stalled:look(tenth / 10, "a", preview, WANTED, askOf(world, asked))
		end
		expect(asked[1]).toBe(1)
		stalled:look(10 + Stalled.AGAIN_SECONDS, "a", preview, WANTED, askOf(world, asked))
		expect(asked[1]).toBe(2)
		-- And less and less often while nothing changes, but at once when something does.
		for second = 16, 615 do
			stalled:look(second, "a", preview, WANTED, askOf(world, asked))
		end
		expect(asked[1] >= 600 // Stalled.MOST_AGAIN_SECONDS and asked[1] <= 20).toBe(true)
		local before = asked[1]
		stalled:look(616, "b", preview, WANTED, askOf(world, asked))
		expect(asked[1]).toBe(before + 1)
		stalled:look(616 + Stalled.AGAIN_SECONDS, "b", preview, WANTED, askOf(world, asked))
		expect(asked[1]).toBe(before + 2)
	end)

	it("is left alone from when the line runs again", function()
		local world, stalled = gapped()
		stalled:count(0, QUEST, 5)
		expect(stalled:look(10, "a", Preview.new(world, 1), WANTED, askOf(world)).id).toBe("draw_belt")
		kit.apply(world, { { kind = "Place", typeId = "belt", floor = 1, x = 11, z = 20, rot = kit.S, tier = 1 } })
		expect((stalled:look(11, "b", Preview.new(world, 1), WANTED, askOf(world)))).toBe(nil)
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
		stalled:look(10, "a", preview, WANTED, askOf(world))
		for _ = 1, 10_000 do
			stalled:run(1)
		end
		expect(stalled:look(10, "a", preview, WANTED, askOf(world)).id).toBe("draw_belt")
		-- Something else is built.
		kit.apply(world, { { kind = "Place", typeId = "belt", floor = 1, x = 2, z = 2, rot = kit.S, tier = 1 } })
		expect(stalled:look(11, "b", Preview.new(world, 1), WANTED, askOf(world)).id).toBe("draw_belt")
		-- The Belt it asked for is.
		kit.apply(world, { { kind = "Place", typeId = "belt", floor = 1, x = 11, z = 20, rot = kit.S, tier = 1 } })
		expect((stalled:look(12, "c", Preview.new(world, 1), WANTED, askOf(world)))).toBe(nil)
	end)

	it(
		"goes on looking no longer once the count goes up or nothing asks for it, and shows nothing it found by then",
		function()
			local world = gapped()
			local preview = Preview.new(world, 1)
			for _, ends in { "count", "stop" } do
				local at = 0
				local stalled = Stalled.new(1, function()
					at += 1
					return at
				end)
				local function finish()
					for _ = 1, 10_000 do
						stalled:run(1)
					end
				end
				local function halt(now: number, count: number)
					if ends == "count" then
						stalled:count(now, QUEST, count)
					else
						stalled:stop()
					end
				end
				local asked = { 0 }
				stalled:count(0, QUEST, 5)
				expect((stalled:look(10, "a", preview, WANTED, askOf(world, asked)))).toBe(nil)
				halt(10, 6)
				-- Not one slice more.
				local before = at
				finish()
				expect(at).toBe(before)
				-- It looks again from the start, and the answer to that is another.
				expect((stalled:look(20, "a", preview, WANTED, askOf(world, asked)))).toBe(nil)
				expect(asked[1]).toBe(2)
				finish()
				expect(stalled:look(20, "a", preview, WANTED, askOf(world, asked)).id).toBe("draw_belt")
				halt(21, 7)
				expect((stalled:look(30, "a", preview, WANTED, askOf(world, asked)))).toBe(nil)
				expect(asked[1]).toBe(3)
			end
		end
	)

	it("waits for as long as its line has ever taken, by itself, from one sale to the next", function()
		local world, stalled = gapped()
		local preview = Preview.new(world, 1)
		local function isTold(now: number): boolean
			return (stalled:look(now, "a", preview, WANTED, askOf(world))) ~= nil
		end
		stalled:count(0, QUEST, 0)
		for _, at in { 0, 10, 14, 34 } do
			stalled:sold(at, "sunstone_ore", 1)
		end
		stalled:sold(34, "glowglass", 1)
		stalled:sold(1_000, "glowglass", 1)
		expect(isTold(34 + 20 * Stalled.SLOW_TIMES - 1)).toBe(false)
		expect(isTold(34 + 20 * Stalled.SLOW_TIMES)).toBe(true)
		-- Not what it took the player to put something right.
		stalled:sold(300, "sunstone_ore", 2)
		expect(isTold(329)).toBe(false)
		expect(isTold(330)).toBe(true)
		-- And only the last few.
		for at = 331, 331 + Stalled.GAPS do
			stalled:sold(at, "sunstone_ore", 2)
		end
		expect(isTold(333 + Stalled.GAPS)).toBe(true)
	end)

	it("goes before a quest's own step that only sends the player to where the item is made", function()
		expect(Stalled.leads(nil)).toBe(true)
		expect(Stalled.leads({ id = "go_floor" })).toBe(true)
		expect(Stalled.leads({ id = "watch" })).toBe(true)
		expect(Stalled.leads({ id = "go_home" })).toBe(false)
		expect(Stalled.leads({ id = "draw_belt", target = "beltPath" })).toBe(false)
	end)

	-- The Belt that is missing is laid and gone again, over and over.
	it("says the same in the same place twice, and then the next best", function()
		local world, stalled = gapped()
		local now, built = 0, 0
		local function told(): string
			now += 10
			local fix = stalled:look(now, `{built}`, Preview.new(world, 1), WANTED, askOf(world))
			return if fix == nil then "nothing" else `{fix.id} {fix.path and fix.path[1].z}`
		end
		local function lay(x: number, z: number)
			built += 1
			kit.apply(world, { { kind = "Place", typeId = "belt", floor = 1, x = x, z = z, rot = kit.S, tier = 1 } })
		end
		local function take(x: number, z: number)
			built += 1
			kit.apply(world, { { kind = "Remove", id = world:buildingAt(1, 1, x, z).id } })
		end
		local function again(): string
			lay(11, 20)
			expect(told()).toBe("nothing")
			take(11, 20)
			return told()
		end
		stalled:count(0, QUEST, 5)
		expect(told()).toBe("draw_belt 20")
		-- For as long as it takes them.
		expect(told()).toBe("draw_belt 20")
		expect(told()).toBe("draw_belt 20")
		expect(again()).toBe("draw_belt 20")
		expect(again() ~= "draw_belt 20").toBe(true)
		-- Something else changes there.
		lay(12, 20)
		expect(told()).toBe("draw_belt 20")
		take(12, 20)
		expect(told() ~= "draw_belt 20").toBe(true)
		-- It goes on for a while: whatever stops it then is something new.
		lay(11, 20)
		expect(told()).toBe("nothing")
		stalled:count(now + Stalled.SETTLED_SECONDS, QUEST, 6)
		now += Stalled.SETTLED_SECONDS
		take(11, 20)
		expect(told()).toBe("draw_belt 20")
	end)

	-- The player sells some by hand, or walks off, over and over before the Belt is laid.
	for _, how in { "counts", "stops" } do
		it(`says the same until it is done, however often it {how} in between`, function()
			local world, stalled = gapped()
			local progress = 5
			stalled:count(0, QUEST, progress)
			for time = 1, 6 do
				local now = time * 20
				local fix = stalled:look(now, "a", Preview.new(world, 1), WANTED, askOf(world))
				expect(if fix then `{fix.id} {fix.path[1].z}` else "nothing").toBe("draw_belt 20")
				if how == "counts" then
					progress += 1
					stalled:count(now + 1, QUEST, progress)
				else
					stalled:stop()
				end
			end
		end)
	end

	-- A Drill on any rock is placed and gone again, over and over.
	it("asks for a part in no place of its own twice, and no more", function()
		local world, stalled = kit.world({}), Stalled.new(math.huge)
		local now, built = 0, 0
		local function told(): string
			now += 10
			local fix = stalled:look(now, `{built}`, Preview.new(world, 1), WANTED, askOf(world))
			return if fix == nil then "nothing" else fix.id
		end
		stalled:count(0, QUEST, 5)
		for _ = 1, 2 do
			expect(told()).toBe("place_drill")
			built += 1
			kit.apply(world, { { kind = "Place", typeId = "drill", floor = 1, x = 11, z = 17, rot = kit.S, tier = 1 } })
			expect(told() ~= "place_drill").toBe(true)
			built += 1
			kit.apply(world, { { kind = "Remove", id = world:buildingAt(1, 1, 11, 17).id } })
		end
		expect(told() ~= "place_drill").toBe(true)
	end)

	it("counts what is on its way to be sold as selling, for two minutes and no longer", function()
		local world, stalled = gapped()
		local last = world:buildingAt(1, 1, 11, 21).id
		local function look(now: number, isOnWay: boolean): any
			return stalled:look(now, "a", Preview.new(world, 1), WANTED, function()
				local asked = askOf(world)()
				asked.options.carries = function(id: number): string?
					return if isOnWay and id == last then "sunstone_ore" else nil
				end
				return asked
			end)
		end
		stalled:count(0, QUEST, 5)
		expect(look(10, true)).toBe(nil)
		expect(look(Stalled.COMING_SECONDS - 1, true)).toBe(nil)
		expect(look(Stalled.COMING_SECONDS + Stalled.AGAIN_SECONDS, true).id).toBe("draw_belt")
		-- And no longer than it is.
		stalled:count(200, QUEST, 6)
		expect(look(210, false).id).toBe("draw_belt")
	end)

	it("forgets what it said for another quest", function()
		local world, stalled = gapped()
		stalled:count(0, QUEST, 5)
		stalled:look(10, "a", Preview.new(world, 1), WANTED, askOf(world))
		stalled:count(11, "2 1", 0)
		expect((stalled:look(12, "a", Preview.new(world, 1), WANTED, askOf(world)))).toBe(nil)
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
