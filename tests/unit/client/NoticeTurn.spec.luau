--!strict
-- The notices' place at the bottom shows one thing at a time, and nothing takes it while a prompt with buttons, such as
-- the finale's reward card, is up there.

local NoticeTurn = require("../../../src/client/state/NoticeTurn")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("whose turn it is in the notices' place", function()
	it("gives it to one thing at a time: a card, then Look, a toast, a tip and the stuck chip", function()
		local all = { summary = true, look = true, toast = true, stuck = true, tip = true }
		expect(NoticeTurn.wanted(all)).toBe("summary")
		expect(NoticeTurn.wanted({ look = true, toast = true, stuck = true, tip = true })).toBe("look")
		expect(NoticeTurn.wanted({ toast = true, stuck = true, tip = true })).toBe("toast")
		-- A tip goes before the stuck chip, which has no time limit, so a line left stuck never holds the tips back.
		expect(NoticeTurn.wanted({ stuck = true, tip = true })).toBe("tip")
		expect(NoticeTurn.wanted({ stuck = true })).toBe("stuck")
		expect(NoticeTurn.wanted({ tip = true })).toBe("tip")
		expect(NoticeTurn.wanted({})).toBe(nil)
		-- A card for something new goes before a find's or a reward's card, which waits under it.
		expect(NoticeTurn.wanted({ moment = true, summary = true, toast = true })).toBe("moment")
		expect(NoticeTurn.wanted({ discovery = true, summary = true })).toBe("discovery")
	end)

	it("never shows the Line stuck chip over the finale's reward card, or over anything else", function()
		expect(NoticeTurn.wanted({ stuck = true, prompt = true })).toBe(nil)
		expect(NoticeTurn.wanted({ stuck = true, moment = true })).toBe("moment")
		expect(NoticeTurn.wanted({ stuck = true, toast = true })).toBe("toast")
		-- Nothing at all takes the place while the prompt is up: not even a card.
		for _, key in { "moment", "discovery", "summary", "look", "toast", "tip" } do
			expect(NoticeTurn.wanted({ [key] = true, prompt = true } :: any)).toBe(nil)
		end
	end)

	it("holds a New item card back while the finale's reward card is up, and while another card is", function()
		expect(NoticeTurn.discoveryWaits({})).toBe(false)
		expect(NoticeTurn.discoveryWaits({ prompt = true })).toBe(true)
		expect(NoticeTurn.discoveryWaits({ summary = true })).toBe(true)
		expect(NoticeTurn.discoveryWaits({ moment = true })).toBe(true)
		expect(NoticeTurn.discoveryWaits({ screen = true })).toBe(true)
	end)

	it("stops a reward card's time while the finale's reward card is up, so it can't run out unseen", function()
		expect(NoticeTurn.summaryCovered({})).toBe(false)
		expect(NoticeTurn.summaryCovered({ prompt = true })).toBe(true)
		expect(NoticeTurn.summaryCovered({ moment = true })).toBe(true)
		-- A rare find's card shows while the camera is on the find, and its time runs, but not under big words.
		expect(NoticeTurn.summaryCovered({ reveal = true, find = true })).toBe(false)
		expect(NoticeTurn.summaryCovered({ reveal = true, words = true, find = true })).toBe(true)
		expect(NoticeTurn.summaryCovered({ reveal = true })).toBe(true)
		expect(NoticeTurn.wanted({ summary = true, prompt = true })).toBe(nil)
	end)

	it("shows only a toast over an open screen", function()
		expect(NoticeTurn.wanted({ screen = true, toast = true, summary = true, stuck = true })).toBe("toast")
		expect(NoticeTurn.wanted({ screen = true, summary = true })).toBe(nil)
	end)
	it("gives a tip that waits behind two cards its full time once it is drawn", function()
		-- Asked for while two "New:" cards are queued: each has the place in turn, and only then the tip.
		local left, drawn = 8, 0
		local state: NoticeTurn.State = { moment = true, discovery = true, tip = true }
		for tick = 1, 400 do
			if tick == 80 then
				state.moment = nil
			elseif tick == 160 then
				state.discovery = nil
			end
			local slot = NoticeTurn.wanted(state)
			if slot == "tip" then
				drawn += 1
			end
			left = NoticeTurn.countdown(left, 0.25, slot, "tip")
			if left <= 0 then
				break
			end
		end
		-- Drawn for its whole 8 s, in steps of 0.25 s.
		expect(drawn).toBe(32)
	end)

	it("keeps a tip's time while a screen or a cinematic hides it", function()
		expect(NoticeTurn.countdown(8, 0.25, NoticeTurn.wanted({ screen = true, tip = true }), "tip")).toBe(8)
		expect(NoticeTurn.countdown(8, 0.25, NoticeTurn.wanted({ cinematic = true, tip = true }), "tip")).toBe(8)
		expect(NoticeTurn.countdown(8, 0.25, NoticeTurn.wanted({ tip = true }), "tip")).toBe(7.75)
	end)

	it("puts a warning in front of a card, but never over a prompt's buttons", function()
		expect(NoticeTurn.wanted({ summary = true, toast = true })).toBe("summary")
		expect(NoticeTurn.wanted({ summary = true, toast = true, warning = true })).toBe("toast")
		expect(NoticeTurn.wanted({ moment = true, toast = true, warning = true })).toBe("toast")
		expect(NoticeTurn.wanted({ prompt = true, toast = true, warning = true })).toBe(nil)
	end)
end)

describe("a card for something new", function()
	it("waits behind a warning that has the place, so it never plays unseen or runs out behind it", function()
		expect(NoticeTurn.discoveryWaits({ holder = "toast" })).toBe(true)
		expect(NoticeTurn.discoveryWaits({ holder = "discovery" })).toBe(false)
		expect(NoticeTurn.discoveryWaits({})).toBe(false)
	end)

	it("keeps its time while it waits for the place, and spends it only once drawn", function()
		-- Up with 4 s, then a warning has the place for 3 s, then it has the place back.
		local left = 4
		for _ = 1, 12 do
			left = NoticeTurn.countdown(left, 0.25, "toast", "discovery")
		end
		expect(left).toBe(4)
		for _ = 1, 16 do
			left = NoticeTurn.countdown(left, 0.25, "discovery", "discovery")
		end
		expect(left).toBe(0)
	end)

	it("lets an unlock card wait out a rare find's reveal while the find's own card shows", function()
		expect(NoticeTurn.card({ moment = true, reveal = true })).toBe(nil)
		expect(NoticeTurn.card({ moment = true, reveal = true, summary = true, find = true })).toBe("summary")
		expect(NoticeTurn.wanted({ moment = true, reveal = true, words = true, summary = true, find = true })).toBe(nil)
		expect(NoticeTurn.wanted({ moment = true, reveal = true })).toBe(nil)
		-- Its time stands still meanwhile, and it goes once the reveal is over.
		expect(NoticeTurn.countdown(2.6, 0.2, NoticeTurn.wanted({ moment = true, reveal = true }), "moment")).toBe(2.6)
		expect(NoticeTurn.wanted({ moment = true })).toBe("moment")
	end)
end)

describe("a card that is interrupted", function()
	it("comes back once, for the time it had left, if it had been up for less than half its time", function()
		local time = NoticeTurn.time(4)
		for _ = 1, 4 do
			expect(NoticeTurn.pass(time, 0.25, true)).toBe(false)
		end
		-- A warning takes the place for a while.
		for _ = 1, 20 do
			expect(NoticeTurn.pass(time, 0.25, false)).toBe(false)
		end
		expect(time.left).toBe(3)
		-- Back, and interrupted again at once: that was its one time.
		expect(NoticeTurn.pass(time, 0.25, true)).toBe(false)
		expect(NoticeTurn.pass(time, 0.25, false)).toBe(true)
	end)

	it("doesn't come back once it has been up for half its time", function()
		local time = NoticeTurn.time(4)
		for _ = 1, 8 do
			NoticeTurn.pass(time, 0.25, true)
		end
		expect(NoticeTurn.pass(time, 0.25, false)).toBe(true)
	end)

	it("loses nothing while it waits for its first turn", function()
		local time = NoticeTurn.time(4)
		for _ = 1, 50 do
			expect(NoticeTurn.pass(time, 0.25, false)).toBe(false)
		end
		expect(NoticeTurn.interrupt(time)).toBe(false)
		expect(time.left).toBe(4)
		expect(time.breaks).toBe(0)
	end)

	it("has its time again when it says more, but no more goes at coming back", function()
		local time = NoticeTurn.time(4)
		NoticeTurn.pass(time, 0.25, true)
		NoticeTurn.pass(time, 0.25, false)
		NoticeTurn.renew(time, 7)
		expect(time.left).toBe(7)
		NoticeTurn.pass(time, 0.25, true)
		expect(NoticeTurn.pass(time, 0.25, false)).toBe(true)
	end)

	it("loses nothing while the player is away", function()
		local time = NoticeTurn.time(4)
		NoticeTurn.pass(time, 0.25, true, false)
		expect(NoticeTurn.pass(time, 0.25, false, false)).toBe(false)
		expect(time.left).toBe(4)
		expect(time.breaks).toBe(0)
		-- Nor by going away in the middle of its time.
		NoticeTurn.pass(time, 0.25, true, true)
		NoticeTurn.pass(time, 0.25, true, false)
		expect(NoticeTurn.pass(time, 0.25, false, false)).toBe(false)
		expect(time.breaks).toBe(0)
	end)

	it("isn't interrupted by a rare find, however many come, and keeps what it had left", function()
		local time = NoticeTurn.time(4)
		for _ = 1, 5 do
			NoticeTurn.pass(time, 0.5, true)
			expect(NoticeTurn.pass(time, 0.5, false, true, true)).toBe(false)
		end
		expect(time.breaks).toBe(0)
		expect(time.left).toBe(1.5)
		-- But it doesn't come back for a blink.
		NoticeTurn.pass(time, 1, true)
		expect(NoticeTurn.stepAside(time)).toBe(true)
	end)
end)
