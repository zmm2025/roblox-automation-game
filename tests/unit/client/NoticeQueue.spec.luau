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

	it("gives one with a time of its own that long, whatever waits behind it", function()
		local queue = NoticeQueue.new()
		NoticeQueue.add(queue, { text = "long", tone = "info", seconds = 5 })
		NoticeQueue.next(queue)
		expect(NoticeQueue.seconds(queue)).toBe(5)
		for index = 1, NoticeQueue.MOST_WAITING + 2 do
			say(queue, `waiting {index}`)
			expect(NoticeQueue.seconds(queue)).toBe(5)
		end
		NoticeQueue.finish(queue)
		NoticeQueue.next(queue)
		expect(NoticeQueue.seconds(queue) < 5).toBe(true)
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

	it("never shows something that has stopped being true while it waited", function()
		local queue = NoticeQueue.new()
		local isWaiting = true
		local function still(): boolean
			return isWaiting
		end
		say(queue, "showing")
		NoticeQueue.next(queue)
		NoticeQueue.add(queue, { text = "Quest done! Claim it", tone = "success", still = still })
		say(queue, "other")
		expect(NoticeQueue.seconds(queue)).toBe(NoticeQueue.BUSY_SECONDS)
		isWaiting = false
		NoticeQueue.finish(queue)
		expect((NoticeQueue.next(queue) :: NoticeQueue.Notice).text).toBe("other")
		NoticeQueue.finish(queue)
		expect(NoticeQueue.next(queue)).toBe(nil)
	end)

	it("goes by the latest reason when the same thing is said of something new", function()
		local queue = NoticeQueue.new()
		local first, second = true, true
		NoticeQueue.add(queue, {
			text = "Quest done!",
			tone = "success",
			still = function()
				return first
			end,
		})
		local notice = NoticeQueue.next(queue) :: NoticeQueue.Notice
		NoticeQueue.add(queue, {
			text = "Quest done!",
			tone = "success",
			still = function()
				return second
			end,
		})
		first = false
		expect(NoticeQueue.holds(notice)).toBe(true)
		second = false
		expect(NoticeQueue.holds(notice)).toBe(false)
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

describe("a warning while the toast up is held out of sight", function()
	it("shows next, and the held toast steps back into line behind it with its full time to come", function()
		local queue = NoticeQueue.new()
		say(queue, "+1 Sunstone")
		NoticeQueue.next(queue)
		say(queue, "Sold bag")
		local _, cut = say(queue, "Not enough cash", "warning")
		expect(cut).toBe(true)
		expect(NoticeQueue.stepAside(queue)).toBe(true)
		expect(queue.showing).toBe(nil)
		expect((NoticeQueue.next(queue) :: NoticeQueue.Notice).text).toBe("Not enough cash")
		NoticeQueue.finish(queue)
		expect((NoticeQueue.next(queue) :: NoticeQueue.Notice).text).toBe("+1 Sunstone")
		NoticeQueue.finish(queue)
		expect((NoticeQueue.next(queue) :: NoticeQueue.Notice).text).toBe("Sold bag")
	end)

	it("does nothing when no toast is up", function()
		local queue = NoticeQueue.new()
		expect(NoticeQueue.stepAside(queue)).toBe(false)
	end)
end)

describe("a refusal said again and again", function()
	-- Presses something refused `times` times, `gap` seconds apart, and returns how many pills that made and how often
	-- the last one says it was said.
	local function press(times: number, gap: number, others: number?): (number, number)
		local queue = NoticeQueue.new()
		local pills, last = 0, 0
		local due = math.huge
		local pressed = 0
		for tick = 0, 2000 do
			local now = tick / 20
			if queue.showing and now >= due then
				NoticeQueue.finish(queue, now)
			end
			if pressed < times and now >= pressed * gap then
				pressed += 1
				NoticeQueue.add(queue, { text = "Unlock this first", tone = "warning" }, now)
				if queue.showing then
					due = now + NoticeQueue.seconds(queue, others)
				end
			end
			if queue.showing == nil and NoticeQueue.next(queue) then
				pills += 1
				due = now + NoticeQueue.seconds(queue, others)
			end
			if queue.showing then
				last = queue.showing.count
			end
		end
		return pills, last
	end

	it("is one red pill that counts, for ten presses", function()
		for _, gap in { 0.1, 0.5, 1, 2, 2.5 } do
			local pills, count = press(10, gap)
			expect(pills).toBe(1)
			expect(count).toBe(10)
		end
	end)

	it("is one pill too while a card waits for its place", function()
		local pills, count = press(10, 1.5, 1)
		expect(pills).toBe(1)
		expect(count).toBe(10)
	end)

	it("stays up from the second one on for a player who presses every 3 s", function()
		local pills, count = press(10, 3, 1)
		expect(pills).toBe(2)
		expect(count).toBe(10)
	end)

	it("starts again from one after a while, or once it wasn't true", function()
		local queue = NoticeQueue.new()
		local function said(now: number): number
			NoticeQueue.add(queue, { text = "Bag full", tone = "warning" }, now)
			return (NoticeQueue.next(queue) :: NoticeQueue.Notice).count
		end
		expect(said(0)).toBe(1)
		NoticeQueue.finish(queue, 3)
		expect(said(3 + NoticeQueue.AGAIN_SECONDS + 1)).toBe(1)
		NoticeQueue.finish(queue, 11)
		expect(said(12)).toBe(2)
		NoticeQueue.finish(queue)
		expect(said(13)).toBe(1)
	end)
end)
