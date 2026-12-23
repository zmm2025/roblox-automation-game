--!strict

local NoticeQueue = require("../../../src/client/state/NoticeQueue")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function say(
	queue: NoticeQueue.Queue,
	text: string,
	tone: string?,
	variant: string?
): (NoticeQueue.Added, boolean)
	return NoticeQueue.add(queue, { text = text, tone = tone or "info", variant = variant })
end

describe("the queue of toasts", function()
	it("shows one at a time, in the order they were said", function()
		local queue = NoticeQueue.new()
		expect((say(queue, "one"))).toBe("queued")
		expect((say(queue, "two"))).toBe("queued")
		local first = NoticeQueue.next(queue) :: NoticeQueue.Notice
		expect(first.text).toBe("one")
		expect(queue.showing).toBe(first)
		expect(#queue.waiting).toBe(1)
		NoticeQueue.finish(queue)
		expect((NoticeQueue.next(queue) :: NoticeQueue.Notice).text).toBe("two")
		NoticeQueue.finish(queue)
		expect(NoticeQueue.next(queue)).toBe(nil)
	end)

	it("counts up when the same thing is said again, instead of adding another", function()
		local queue = NoticeQueue.new()
		say(queue, "+1 Sunstone")
		NoticeQueue.next(queue)
		expect((say(queue, "+1 Sunstone"))).toBe("bumped")
		expect((queue.showing :: NoticeQueue.Notice).count).toBe(2)
		say(queue, "Sold bag")
		expect((say(queue, "Sold bag"))).toBe("merged")
		expect(#queue.waiting).toBe(1)
		expect(queue.waiting[1].count).toBe(2)
	end)

	it("gives one more time alone than when others wait behind it", function()
		local queue = NoticeQueue.new()
		say(queue, "one")
		NoticeQueue.next(queue)
		expect(NoticeQueue.seconds(queue)).toBe(NoticeQueue.SECONDS)
		say(queue, "two")
		expect(NoticeQueue.seconds(queue)).toBe(NoticeQueue.BUSY_SECONDS)
		expect(NoticeQueue.BUSY_SECONDS < NoticeQueue.SECONDS).toBe(true)
	end)

	it("drops nothing, and shows each for less time when many wait", function()
		local queue = NoticeQueue.new()
		say(queue, "showing")
		NoticeQueue.next(queue)
		for index = 1, NoticeQueue.MOST_WAITING do
			expect((say(queue, `waiting {index}`))).toBe("queued")
		end
		expect(NoticeQueue.seconds(queue)).toBe(NoticeQueue.BUSY_SECONDS)
		expect((say(queue, "Shiny find", "rare", "shiny"))).toBe("queued")
		expect(#queue.waiting).toBe(NoticeQueue.MOST_WAITING + 1)
		expect(NoticeQueue.seconds(queue)).toBe(NoticeQueue.QUICK_SECONDS)
		expect(NoticeQueue.QUICK_SECONDS < NoticeQueue.BUSY_SECONDS).toBe(true)
	end)

	it("counts the cards waiting for the same place as waiting too", function()
		local queue = NoticeQueue.new()
		say(queue, "one")
		NoticeQueue.next(queue)
		expect(NoticeQueue.seconds(queue, 1)).toBe(NoticeQueue.BUSY_SECONDS)
		expect(NoticeQueue.seconds(queue, NoticeQueue.MOST_WAITING + 1)).toBe(NoticeQueue.QUICK_SECONDS)
	end)

	it("puts a warning next, and cuts the one showing short for it", function()
		local queue = NoticeQueue.new()
		say(queue, "showing")
		NoticeQueue.next(queue)
		say(queue, "waiting")
		local added, cut = say(queue, "Bag full", "warning")
		expect(added).toBe("queued")
		expect(cut).toBe(true)
		expect(queue.waiting[1].text).toBe("Bag full")
		-- A second warning goes after the first, and one warning doesn't cut another.
		say(queue, "Not enough cash", "warning")
		expect(queue.waiting[2].text).toBe("Not enough cash")
		NoticeQueue.finish(queue)
		NoticeQueue.next(queue)
		local _, cutAgain = say(queue, "Can't build there", "warning")
		expect(cutAgain).toBe(false)
	end)

	it("doesn't cut anything short when nothing is showing", function()
		local queue = NoticeQueue.new()
		local _, cut = say(queue, "Bag full", "warning")
		expect(cut).toBe(false)
	end)

	it("takes back something that no longer holds", function()
		local queue = NoticeQueue.new()
		say(queue, "Bag full", "warning")
		NoticeQueue.next(queue)
		say(queue, "other")
		say(queue, "Bag full again", "warning")
		expect(NoticeQueue.unsay(queue, "Bag full again")).toBe(false)
		expect(#queue.waiting).toBe(1)
		-- The one showing is the caller's to take down.
		expect(NoticeQueue.unsay(queue, "Bag full")).toBe(true)
	end)

	it("clears everything", function()
		local queue = NoticeQueue.new()
		say(queue, "one")
		NoticeQueue.next(queue)
		say(queue, "two")
		NoticeQueue.clear(queue)
		expect(queue.showing).toBe(nil)
		expect(#queue.waiting).toBe(0)
	end)
end)
