--!strict
-- One simulated player on layer 1.

local Bot = require("../../../tools/balance/bot")
local Content = require("../../../src/shared/content/Content")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("a simulated player on layer 1", function()
	local report = Bot.new("active", 1, 1):play()

	it("does only what the rules allow", function()
		expect(report.errors).toEqual({})
	end)

	it("gets no Hyper Vein or event while new, like any new player", function()
		local calmEnds = 0
		for _, quest in report.quests do
			if quest.layer == 1 and quest.quest == Content.events.calm.quest then
				calmEnds = quest.time
			end
		end
		expect(calmEnds > 0).toBe(true)
		for _, time in report.veins do
			expect(time > calmEnds).toBe(true)
		end
		for _, event in report.events do
			expect(event.time > calmEnds).toBe(true)
		end
	end)

	it("notes every second of the opening once", function()
		for at, moment in report.opening do
			expect(moment.time).toBeCloseTo(at, 1)
		end
		expect(#report.opening >= math.floor(math.min(report.seconds, 15 * 60)) - 1).toBe(true)
	end)

	it("counts what it used, and nothing that it hasn't reached", function()
		local count: { [string]: number } = {}
		for _, use in report.uses do
			count[use.key] = use.count
		end
		expect(count.drill > 0).toBe(true)
		expect(count.pickaxe > 0).toBe(true)
		expect(count["recipe forge_sunstone_bar"] > 0).toBe(true)
		expect(count.assembler).toBe(0)
		expect(count["recipe boost_starsteel"]).toBe(0)
	end)
end)
