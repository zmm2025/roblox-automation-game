--!strict

local Reachable = require("../../../src/client/ui/Reachable")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local SCREEN = { x0 = 0, y0 = 0, x1 = 1000, y1 = 600 }

local function facts(changes: { [string]: any }): Reachable.Facts
	local made: any = {
		x = 500,
		y = 300,
		screen = SCREEN,
		clips = {},
		inScreen = false,
		screenOpen = false,
		answering = false,
	}
	for key, value in changes do
		made[key] = value
	end
	return made
end

describe("Reachable.check", function()
	it("points at a button on the screen", function()
		expect(Reachable.check(facts({}))).toBe(true)
		expect(Reachable.check(facts({ x = 1200 }))).toBe(false)
	end)

	it("points at a button beside Roblox's top bar, above where places are counted from", function()
		local screen = { x0 = 0, y0 = -58, x1 = 1000, y1 = 542 }
		expect(Reachable.check(facts({ y = -28, screen = screen }))).toBe(true)
		expect(Reachable.check(facts({ y = 560, screen = screen }))).toBe(false)
	end)

	it("never points at a row scrolled out of a list", function()
		local list = { x0 = 100, y0 = 100, x1 = 900, y1 = 400 }
		expect(Reachable.check(facts({ inScreen = true, screenOpen = true, clips = { list } }))).toBe(true)
		expect(Reachable.check(facts({ y = 450, inScreen = true, screenOpen = true, clips = { list } }))).toBe(false)
	end)

	it("never points behind an open screen, or past something waiting for an answer", function()
		expect(Reachable.check(facts({ screenOpen = true }))).toBe(false)
		expect(Reachable.check(facts({ answering = true }))).toBe(false)
		expect(Reachable.check(facts({ inScreen = true, screenOpen = true, answering = true }))).toBe(false)
	end)
end)
