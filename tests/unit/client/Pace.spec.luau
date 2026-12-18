--!strict

local Pace = require("../../../src/client/guide/Pace")
local Steps = require("../../../src/client/guide/Steps")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function step(id: string, changes: { [string]: any }?): Steps.Step
	local made: any = { id = id, patient = false }
	for key, value in (changes or {}) :: { [string]: any } do
		made[key] = value
	end
	return made
end

-- A player who does nothing, from time 0, but for what's in each call's `changes`.
local function player()
	local pace = Pace.new()
	local input: Pace.Input = {
		now = 0,
		step = nil,
		acts = "",
		busy = "",
		built = 0,
		held = nil,
		dragging = false,
		quest = "1 4",
		forced = false,
	}
	local said = {}
	-- Moves the clock on to `at`, a tenth of a second at a time, with `changes` from the start. Returns the id said. A
	-- part in hand of `false` is none.
	function said.at(at: number, changes: { [string]: any }?): string?
		for key, value in (changes or {}) :: { [string]: any } do
			(input :: any)[key] = if key == "held" and value == false then nil else value
		end
		local shown: Steps.Step? = nil
		repeat
			input.now = math.min(input.now + 0.1, at)
			shown = pace:update(input)
		until input.now >= at
		return if shown then shown.id else nil
	end
	-- Something the player does, other than mining.
	function said.act(name: string)
		input.acts ..= name
		input.busy ..= name
	end
	function said.mine()
		input.acts ..= "m"
	end
	function said.build()
		input.built += 1
		said.act("b")
	end
	return said
end

describe("a lesson", function()
	it("shows at once", function()
		local said = player()
		expect(said.at(0.1, { step = step("draw_belt") })).toBe("draw_belt")
	end)

	it("goes quiet when left on screen while the player gets on with other things", function()
		local said = player()
		said.at(1, { step = step("draw_belt") })
		for time = 2, 18, 2 do
			said.act(`x{time}`)
			expect(said.at(time)).toBe("draw_belt")
		end
		said.act("y")
		expect(said.at(Pace.IGNORED_SECONDS + 2)).toBe(nil)
		-- And stays quiet while they keep going.
		said.act("z")
		expect(said.at(Pace.IGNORED_SECONDS + 4)).toBe(nil)
		-- Until they stop for a while.
		expect(said.at(Pace.IGNORED_SECONDS + 4 + Pace.PATIENCE_SECONDS + 0.2)).toBe("draw_belt")
	end)

	it("stays for a player who is only mining, as asked", function()
		local said = player()
		said.at(0.1, { step = step("mine_ore") })
		for time = 1, 30 do
			said.mine()
			expect(said.at(time)).toBe("mine_ore")
		end
	end)

	it("stays for a player who does nothing", function()
		local said = player()
		expect(said.at(60, { step = step("draw_belt") })).toBe("draw_belt")
	end)
end)

describe("a suggestion", function()
	it("waits until the player has stopped", function()
		local said = player()
		said.act("a")
		expect(said.at(1, { step = step("join_drill", { patient = true }) })).toBe(nil)
		expect(said.at(1 + Pace.PATIENCE_SECONDS)).toBe("join_drill")
	end)

	it("goes away as soon as they do anything", function()
		local said = player()
		expect(said.at(Pace.PATIENCE_SECONDS + 1, { step = step("join_drill", { patient = true }) })).toBe("join_drill")
		said.mine()
		expect(said.at(Pace.PATIENCE_SECONDS + 1.2)).toBe(nil)
	end)

	it("to spend on more is made once a quest", function()
		local said = player()
		local drill = step("second_drill", { patient = true, once = true, pick = "drill", target = "drillSpot" })
		expect(said.at(Pace.PATIENCE_SECONDS + 1, { step = drill })).toBe("second_drill")
		said.act("look")
		expect(said.at(10)).toBe(nil)
		-- Not again, however long they stop.
		expect(said.at(60)).toBe(nil)
		-- Until the next quest.
		expect(said.at(60.2, { quest = "1 5" })).toBe("second_drill")
	end)

	it("comes back after a quest-card press", function()
		local said = player()
		local drill = step("second_drill", { patient = true, once = true })
		said.at(Pace.PATIENCE_SECONDS + 1, { step = drill })
		said.act("look")
		expect(said.at(12)).toBe(nil)
		expect(said.at(12.2, { forced = true })).toBe("second_drill")
	end)
end)

describe("one step at a time", function()
	it("keeps the step whose part is in hand until it's put down", function()
		local said = player()
		local drill = step("place_drill", { target = "drillSpot" })
		said.at(1, { step = drill, held = "drill" })
		-- A quest finishes and the Shop is on offer, while the Drill is still in hand.
		local shop = step("open_shop", { anchor = "menu" })
		expect(said.at(3, { step = shop })).toBe("place_drill")
		expect(said.at(10)).toBe("place_drill")
		-- Placed: a beat, then the next thing.
		said.build()
		expect(said.at(10.2)).toBe(nil)
		expect(said.at(10.2 + Pace.BEAT_SECONDS)).toBe("open_shop")
	end)

	it("lets go if they put the part down", function()
		local said = player()
		said.at(1, { step = step("place_drill", { target = "drillSpot" }), held = "drill" })
		expect(said.at(2, { step = step("open_shop"), held = false })).toBe("open_shop")
	end)

	it("doesn't switch while a belt is being dragged", function()
		local said = player()
		said.at(1, { step = step("draw_belt", { target = "beltPath" }), held = "belt", dragging = true })
		expect(said.at(3, { step = step("place_forge", { target = "forgeSpot" }) })).toBe("draw_belt")
		-- Let go of, and put down.
		expect(said.at(5, { dragging = false, held = false })).toBe("place_forge")
	end)

	it("follows on from picking the part it asked for", function()
		local said = player()
		said.at(1, { step = step("place_drill", { pick = "drill", target = "drillSpot" }) })
		said.act("pick")
		expect(said.at(1.2, { step = step("place_drill", { target = "drillSpot" }), held = "drill" })).toBe(
			"place_drill"
		)
	end)
end)
