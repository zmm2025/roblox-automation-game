--!strict

local NoticeTurn = require("../../../src/client/state/NoticeTurn")
local Presence = require("../../../src/client/state/Presence")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

describe("whether the player is there", function()
	it("is, while they keep doing things", function()
		local presence = Presence.new(0)
		expect(Presence.here(presence, Presence.AWAY_SECONDS - 1)).toBe(true)
		Presence.input(presence, 30)
		expect(Presence.here(presence, 30 + Presence.AWAY_SECONDS - 1)).toBe(true)
	end)

	it("isn't, once they have done nothing for a while", function()
		local presence = Presence.new(0)
		expect(Presence.here(presence, Presence.AWAY_SECONDS)).toBe(false)
		Presence.input(presence, 100)
		expect(Presence.here(presence, 101)).toBe(true)
	end)

	it("isn't while the game's window is in the background, and is as soon as it comes back", function()
		local presence = Presence.new(0)
		Presence.focus(presence, false, 1)
		expect(Presence.here(presence, 2)).toBe(false)
		Presence.input(presence, 3)
		expect(Presence.here(presence, 3)).toBe(false)
		Presence.focus(presence, true, 500)
		expect(Presence.here(presence, 501)).toBe(true)
	end)

	it("is, while they stand and watch their factory for a minute without touching anything", function()
		local presence = Presence.new(0)
		Presence.input(presence, 10)
		expect(Presence.here(presence, 70)).toBe(true)
		-- So a reward card that lands as they watch runs its time out and makes way for what waits behind it.
		local time = NoticeTurn.time(7)
		local isOver = false
		for now = 70, 78, 0.25 do
			isOver = isOver or NoticeTurn.pass(time, 0.25, true, Presence.here(presence, now))
		end
		expect(isOver).toBe(true)
	end)

	it("can be held either way, for testing", function()
		local presence = Presence.new(0)
		presence.forced = false
		expect(Presence.here(presence, 1)).toBe(false)
		presence.forced = true
		expect(Presence.here(presence, 9999)).toBe(true)
	end)
end)

describe("a card waiting to be seen", function()
	it("counts down only while the player is there and it has the place", function()
		local time = NoticeTurn.time(7)
		NoticeTurn.pass(time, 0.25, true, true)
		expect(time.left).toBe(6.75)
		NoticeTurn.pass(time, 0.25, true, false)
		expect(time.left).toBe(6.75)
		NoticeTurn.pass(time, 0.25, false, true)
		expect(time.left).toBe(6.75)
	end)

	it("waits however long the player is away, then still gets its full time", function()
		local presence = Presence.new(0)
		local time = NoticeTurn.time(7)
		-- A reward lands three minutes after the player last did anything, and they are gone for ten more.
		for now = 180, 780, 0.25 do
			expect(NoticeTurn.pass(time, 0.25, true, Presence.here(presence, now))).toBe(false)
		end
		expect(time.left).toBe(7)
		Presence.input(presence, 781)
		local now = 781
		repeat
			now += 0.25
		until NoticeTurn.pass(time, 0.25, true, Presence.here(presence, now))
		expect(now - 781).toBe(7)
	end)
end)
