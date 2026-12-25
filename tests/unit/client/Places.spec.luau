--!strict

local Places = require("../../../src/client/guide/Places")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- A search that takes `turns` slices to find something, on a clock that goes on by one each time it is asked.
local function searching(turns: number): (Places.Places, (rest: () -> ()) -> string?)
	local tick = 0
	local places = Places.new(1, function()
		tick += 1
		return tick
	end)
	return places, function(rest: () -> ()): string?
		for _ = 1, turns do
			rest()
		end
		return "here"
	end
end

describe("what the guide has worked out from the buildings", function()
	it("is kept until something is built", function()
		local places = Places.new(1)
		local asked = 0
		local function find(): number?
			asked += 1
			return nil
		end
		places:look("1")
		places:of("survey", find)
		places:of("survey", find)
		expect(asked).toBe(1)
		places:look("1")
		places:of("survey", find)
		expect(asked).toBe(1)
		places:look("2")
		places:of("survey", find)
		expect(asked).toBe(2)
	end)

	it("begins a search again when something is built, and drops the old one", function()
		local places, work = searching(6)
		places:look("1")
		local found, isSearching = places:search("forge", work)
		expect(found).toBe(nil)
		expect(isSearching).toBe(true)
		places:look("2")
		local began = 0
		local function again(rest: () -> ()): string?
			began += 1
			return work(rest)
		end
		places:search("forge", again)
		expect(began).toBe(1)
		expect(places:run(1)).toBe(true)
		for _ = 1, 20 do
			places:run(1)
		end
		-- Then a frame has its time for something else.
		expect(places:run(1)).toBe(false)
		found, isSearching = places:search("forge", again)
		expect(found).toBe("here")
		expect(isSearching).toBe(false)
		expect(began).toBe(1)
	end)

	-- What was built could change between the step and its arrow. The arrow then got "nothing" from a search that had only
	-- just begun, and kept that for as long as nothing else was built: 7 in 500 Forges had no arrow.
	it("doesn't keep an arrow at nothing while the search for its place goes on", function()
		local places, work = searching(6)
		places:look("1")
		local function find(): (string?, boolean?)
			return places:search("forge", work)
		end
		expect(places:mark("place_forge", find)).toBe(nil)
		for _ = 1, 20 do
			places:run(1)
		end
		expect(places:mark("place_forge", find)).toBe("here")
	end)

	it("keeps an arrow where it is for the same step, and moves it for another or when something is built", function()
		local places = Places.new(1)
		local at = 0
		local function find(): (number?, boolean?)
			at += 1
			return at, nil
		end
		places:look("1")
		expect(places:mark("place_drill", find)).toBe(1)
		expect(places:mark("place_drill", find)).toBe(1)
		expect(places:mark("draw_belt", find)).toBe(2)
		places:look("2")
		expect(places:mark("draw_belt", find)).toBe(3)
		places:unmark()
		expect(places:mark("draw_belt", find)).toBe(4)
	end)
end)
