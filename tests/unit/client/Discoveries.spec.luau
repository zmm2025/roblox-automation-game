--!strict

local Discoveries = require("../../../src/client/play/Discoveries")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("Discoveries", function()
	it("shows one card at a time, in the order they came", function()
		local queue = Discoveries.new()
		Discoveries.push(queue, "sunstone_ore", "none")
		Discoveries.push(queue, "sunstone_bar", "none")
		local first = Discoveries.next(queue, false)
		expect(first and first.item).toBe("sunstone_ore")
		expect(Discoveries.next(queue, false)).toBe(nil)
		Discoveries.finish(queue)
		local second = Discoveries.next(queue, false)
		expect(second and second.item).toBe("sunstone_bar")
		Discoveries.finish(queue)
		expect(Discoveries.next(queue, false)).toBe(nil)
	end)

	it("waits while something else is on the screen", function()
		local queue = Discoveries.new()
		Discoveries.push(queue, "sunstone_ore", "none")
		expect(Discoveries.next(queue, true)).toBe(nil)
		expect(#queue.waiting).toBe(1)
		expect(Discoveries.next(queue, false) ~= nil).toBe(true)
	end)

	it("never queues the same discovery twice", function()
		local queue = Discoveries.new()
		Discoveries.push(queue, "sunstone_ore", "none")
		Discoveries.push(queue, "sunstone_ore", "none")
		Discoveries.push(queue, "sunstone_ore", "shiny")
		expect(#queue.waiting).toBe(2)
		Discoveries.next(queue, false)
		Discoveries.push(queue, "sunstone_ore", "none")
		expect(#queue.waiting).toBe(1)
	end)

	it("hurries when more are waiting", function()
		local queue = Discoveries.new()
		Discoveries.push(queue, "sunstone_ore", "none")
		Discoveries.push(queue, "sunstone_bar", "none")
		Discoveries.next(queue, false)
		expect(Discoveries.seconds(queue)).toBe(Discoveries.QUICK_SECONDS)
		Discoveries.finish(queue)
		Discoveries.next(queue, false)
		expect(Discoveries.seconds(queue)).toBe(Discoveries.SECONDS)
	end)

	it("counts a flood of plain ones on the last card, but keeps every rare one", function()
		local queue = Discoveries.new()
		for index = 1, Discoveries.MOST + 3 do
			Discoveries.push(queue, `item{index}`, "none")
		end
		expect(#queue.waiting).toBe(Discoveries.MOST)
		Discoveries.push(queue, "sunstone_bar", "golden")
		expect(#queue.waiting).toBe(Discoveries.MOST)
		expect(queue.waiting[Discoveries.MOST].variant).toBe("golden")

		local cards = {}
		local card = Discoveries.next(queue, false)
		while card do
			table.insert(cards, card)
			Discoveries.finish(queue)
			card = Discoveries.next(queue, false)
		end
		expect(#cards).toBe(Discoveries.MOST)
		expect(cards[#cards].variant).toBe("golden")
		expect(cards[#cards].more).toBe(4)
		for index = 1, #cards - 1 do
			expect(cards[index].more).toBe(0)
		end
	end)

	it("shows a card again when something bigger cut it short", function()
		local queue = Discoveries.new()
		Discoveries.push(queue, "sunstone_ore", "voidheart")
		Discoveries.push(queue, "sunstone_bar", "none")
		local card = Discoveries.next(queue, false) :: Discoveries.Card
		expect(card.variant).toBe("voidheart")
		Discoveries.putBack(queue)
		expect(Discoveries.next(queue, true)).toBe(nil)
		local again = Discoveries.next(queue, false) :: Discoveries.Card
		expect(again.item).toBe("sunstone_ore")
		expect(again.variant).toBe("voidheart")
		Discoveries.finish(queue)
		expect((Discoveries.next(queue, false) :: Discoveries.Card).item).toBe("sunstone_bar")
	end)

	it("forgets what is waiting when cleared", function()
		local queue = Discoveries.new()
		Discoveries.push(queue, "sunstone_ore", "none")
		Discoveries.clear(queue)
		expect(Discoveries.next(queue, false)).toBe(nil)
	end)
end)
