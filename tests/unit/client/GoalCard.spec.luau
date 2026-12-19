--!strict

local GoalCard = require("../../../src/client/state/GoalCard")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local ABOUT = { layer = 3, quest = 4, part = 1 }

describe("a waiting card about a finished goal", function()
	it("stays as it is while the goal it names as next is under way", function()
		expect(GoalCard.fate(ABOUT, { layer = 3, quest = 4, part = 2, met = false })).toBe("keep")
	end)

	it("isn't changed by word of the goal it is about, from before it was done", function()
		expect(GoalCard.fate(ABOUT, { layer = 3, quest = 4, part = 1, met = false })).toBe("keep")
	end)

	it("drops what was next once the whole quest is met and waits to be claimed", function()
		expect(GoalCard.fate(ABOUT, { layer = 3, quest = 4, part = 2, met = true })).toBe("noNext")
	end)

	it("drops what was next once a later goal is under way", function()
		expect(GoalCard.fate(ABOUT, { layer = 3, quest = 4, part = 3, met = false })).toBe("noNext")
	end)

	it("goes once its quest has been claimed, or its layer is behind the player", function()
		expect(GoalCard.fate(ABOUT, { layer = 3, quest = 5, part = 1, met = false })).toBe("drop")
		expect(GoalCard.fate({ layer = 2, quest = 7, part = 1 }, { layer = 3, quest = 1, part = 1, met = true })).toBe(
			"drop"
		)
	end)

	it("keeps what was done and what it paid without the next line", function()
		local parts = {
			{ icon = "glow_lantern", text = "Sold 80x Prism Lantern" },
			{ icon = "sparks", text = "+1 Sparks" },
			{ icon = "glow_lantern", text = "Next: Sell 160x Prism Lantern", next = true },
		}
		local kept = GoalCard.withoutNext(parts)
		expect(#kept).toBe(2)
		expect(kept[1].text).toBe("Sold 80x Prism Lantern")
		expect(kept[2].text).toBe("+1 Sparks")
	end)
end)
