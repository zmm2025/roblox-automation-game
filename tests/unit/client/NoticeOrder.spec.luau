--!strict
-- Toasts and the cards for finds and rewards share the notices' place: first come, first shown, a warning at once, a
-- Golden or better find with its camera look, and Shiny finds that wait together on one card.

local NoticeOrder = require("../../../src/client/state/NoticeOrder")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("which goes next in the notices' place", function()
	it("shows the toasts and the cards in the order they came", function()
		expect(NoticeOrder.next({ ticket = 1 }, { ticket = 2 })).toBe("toast")
		expect(NoticeOrder.next({ ticket = 3 }, { ticket = 2 })).toBe("card")
		expect(NoticeOrder.next({ ticket = 3 }, nil)).toBe("toast")
		expect(NoticeOrder.next(nil, { ticket = 2 })).toBe("card")
		expect(NoticeOrder.next(nil, nil)).toBe(nil)
	end)

	it("never holds a toast for a card that came after it", function()
		-- Card A is up; toast T (ticket 2) waits; card B (ticket 3) comes. Once A goes, T is next, not B.
		local toast, cardB = { ticket = 2 }, { ticket = 3 }
		expect(NoticeOrder.toastGoes(toast, cardB, true)).toBe(false)
		expect(NoticeOrder.toastGoes(toast, cardB, false)).toBe(true)
		expect(NoticeOrder.cardGoes(cardB, toast, false)).toBe(false)
		-- And with T up, B waits for it to go.
		expect(NoticeOrder.cardGoes(cardB, nil, true)).toBe(false)
		expect(NoticeOrder.cardGoes(cardB, nil, false)).toBe(true)
	end)

	it("shows a warning at once, even with a card up or older ones waiting", function()
		local warning = { ticket = 9, urgent = true }
		expect(NoticeOrder.toastGoes(warning, { ticket = 1 }, true)).toBe(true)
		expect(NoticeOrder.next(warning, { ticket = 1 })).toBe("toast")
	end)

	it(
		"lets a card for something new finish before the next reward card, and a Golden find still go at once",
		function()
			-- Cards A and B queued, a "New item!" card up in the gap between them: B waits for it rather than cutting it off.
			expect(NoticeOrder.cardGoes({ ticket = 2 }, nil, false, true)).toBe(false)
			expect(NoticeOrder.cardGoes({ ticket = 2 }, nil, false, false)).toBe(true)
			expect(NoticeOrder.cardGoes({ ticket = 2, urgent = true }, nil, false, true)).toBe(true)
		end
	)

	it("puts a Golden or better find's card in front of a toast that waits", function()
		local golden = { ticket = 9, urgent = true }
		expect(NoticeOrder.cardGoes(golden, { ticket = 1 }, true)).toBe(true)
		expect(NoticeOrder.next({ ticket = 1 }, golden)).toBe("card")
		-- But not in front of a warning.
		expect(NoticeOrder.next({ ticket = 1, urgent = true }, golden)).toBe("toast")
	end)
end)

describe("Shiny finds that wait together", function()
	local cards: { { variant: string? } } = {
		{ variant = "shiny" }, -- up now
		{ variant = nil }, -- a reward
		{ variant = "shiny" },
	}

	it("fold into the Shiny card that waits, not the one that is up", function()
		expect(NoticeOrder.foldAt(cards, 2, "shiny")).toBe(3)
		expect(NoticeOrder.foldAt(cards, 1, "shiny")).toBe(1)
	end)

	it("wait a turn of their own when no Shiny card waits, and never fold a rarer find", function()
		local alone: { { variant: string? } } = { { variant = "shiny" }, { variant = nil } }
		expect(NoticeOrder.foldAt(alone, 2, "shiny")).toBe(nil)
		expect(NoticeOrder.foldAt(cards, 2, "golden")).toBe(nil)
	end)
end)
