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

	-- The first ones come long after this seed's player stops being new, so being new has to last for the rule to show.
	it("gets no Hyper Vein, meteor or event while new, like any new player", function()
		local function told(of: typeof(report)): number
			local count = #of.veins
			for _, event in of.events do
				count += if event.told then 1 else 0
			end
			for _, use in of.uses do
				count += if use.key == "miniMeteor" then use.count else 0
			end
			return count
		end
		local calm = Content.events.calm
		local quest = calm.quest
		calm.quest = #Content.quests[1]
		local played, new = pcall(function()
			return Bot.new("active", 1, 1):play()
		end)
		calm.quest = quest
		assert(played, new)
		expect(#new.events > 0).toBe(true)
		expect(told(new)).toBe(0)
		expect(told(report) > 0).toBe(true)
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
