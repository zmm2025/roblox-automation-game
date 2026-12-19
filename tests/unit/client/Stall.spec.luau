--!strict

local Stall = require("../../../src/client/factory/Stall")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function facts(changes: { [string]: any }): Stall.Facts
	local made: any = { kind = "machine", status = "IdleNoInput", working = false, taken = true }
	for key, value in changes do
		made[key] = value
	end
	return made
end

-- Steps a watch `ticks` times with the same facts.
local function run(watch: Stall.Watch, ticks: number, changes: { [string]: any }): Stall.Watch
	local made = facts(changes)
	for _ = 1, ticks do
		Stall.step(watch, made)
	end
	return watch
end

describe("Stall", function()
	it("tells a drill with nothing after it from one whose line is full", function()
		local drill = { kind = "drill", status = "BlockedOutput" }
		expect(run(Stall.watch(), 1, { kind = "drill", status = "BlockedOutput", taken = false }).reason).toBe(
			"notConnected"
		)
		expect(run(Stall.watch(), 1, drill).reason).toBe("outputBlocked")
		expect(run(Stall.watch(), 1, { kind = "drill", status = "BlockedOutput", taken = nil }).reason).toBe(
			"outputBlocked"
		)
	end)

	it("says nothing about a drill or machine that is working", function()
		expect(run(Stall.watch(), 200, { kind = "drill", status = "Working", working = true }).reason).toBe(nil)
		expect(run(Stall.watch(), 200, { status = "Working", working = true }).reason).toBe(nil)
	end)

	it("gives a machine a moment between crafts", function()
		local watch = run(Stall.watch(), Stall.IDLE_TICKS - 1, {})
		expect(watch.reason).toBe(nil)
		expect(run(watch, 1, {}).reason).toBe("noInput")
	end)

	it("says what a machine is short of", function()
		local watch = run(Stall.watch(), Stall.IDLE_TICKS, { needs = "sunstone_bar" })
		expect(watch.reason).toBe("needsItem")
		expect(watch.item).toBe("sunstone_bar")
	end)

	it("keeps saying so while items only trickle in", function()
		local watch = run(Stall.watch(), Stall.IDLE_TICKS, { needs = "sunstone_bar" })
		-- One craft of 20 ticks every 60.
		for _ = 1, 5 do
			run(watch, 20, { status = "Working", working = true })
			expect(watch.reason).toBe("needsItem")
			expect(watch.item).toBe("sunstone_bar")
			run(watch, 40, { needs = "sunstone_bar" })
			expect(watch.reason).toBe("needsItem")
		end
		-- Then it gets all it wants.
		run(watch, 60, { status = "Working", working = true })
		expect(watch.reason).toBe(nil)
	end)

	it("stops saying so once one Drill keeps it going, however little of the time it works", function()
		local watch = run(Stall.watch(), Stall.IDLE_TICKS, { needs = "sunstone_bar" })
		-- A Mk 3 Forge fed by one Mk 1 Drill: 3 ticks of work every 20.
		for _ = 1, 6 do
			run(watch, 3, { status = "Working", working = true })
			run(watch, 17, { needs = "sunstone_bar" })
		end
		expect(watch.reason).toBe(nil)
		expect(watch.item).toBe(nil)
	end)

	it("waits before it names a different item", function()
		local watch = run(Stall.watch(), Stall.IDLE_TICKS, { needs = "sunstone_bar" })
		run(watch, Stall.ITEM_TICKS - 1, { needs = "prism_lens" })
		expect(watch.item).toBe("sunstone_bar")
		run(watch, 1, { needs = "prism_lens" })
		expect(watch.item).toBe("prism_lens")
	end)

	it("says what it can't use once that has waited a moment, even while it works", function()
		local watch =
			run(Stall.watch(), Stall.REFUSED_TICKS - 1, { status = "Working", working = true, refused = "geode" })
		expect(watch.reason).toBe(nil)
		run(watch, 1, { status = "Working", working = true, refused = "geode" })
		expect(watch.reason).toBe("wrongItem")
		expect(watch.item).toBe("geode")
		run(watch, 100, { status = "WrongItem", refused = "geode" })
		expect(watch.reason).toBe("wrongItem")
	end)

	it("doesn't blink when belts take turns at a machine that refuses one of them", function()
		local watch = run(Stall.watch(), Stall.REFUSED_TICKS, { status = "WrongItem", refused = "geode" })
		for _ = 1, 50 do
			run(watch, 1, { status = "WrongItem" })
			run(watch, 1, { status = "WrongItem", refused = "geode" })
			expect(watch.reason).toBe("wrongItem")
		end
		run(watch, Stall.REFUSED_GONE_TICKS, { status = "Working", working = true })
		expect(watch.reason).toBe(nil)
	end)

	it("tells a Generator fed something it can't burn, and leaves an empty one to its own icon", function()
		local watch = run(Stall.watch(), Stall.REFUSED_TICKS, { kind = "generator", refused = "sunstone_ore" })
		expect(watch.reason).toBe("wrongItem")
		expect(watch.item).toBe("sunstone_ore")
		expect(run(Stall.watch(), 200, { kind = "generator" }).reason).toBe(nil)
	end)

	it("leaves out everything else", function()
		expect(run(Stall.watch(), 200, { kind = "seller", status = "BlockedOutput" }).reason).toBe(nil)
		expect(run(Stall.watch(), 200, { kind = "splitter", refused = "geode" }).reason).toBe(nil)
	end)

	it("says nothing about needing anything while a machine is new, however long it waits", function()
		local watch = run(Stall.watch(), Stall.IDLE_TICKS * 2, { needs = "sunstone_bar", new = true })
		expect(watch.reason).toBe(nil)
		expect(watch.item).toBe(nil)
		-- Once it isn't new, and still has nothing, it says so.
		run(watch, 1, { needs = "sunstone_bar" })
		expect(watch.reason).toBe("needsItem")
		expect(watch.item).toBe("sunstone_bar")
	end)

	it("says at once that a new machine's output is jammed, or that it can't use something", function()
		expect(run(Stall.watch(), 1, { kind = "drill", status = "BlockedOutput", new = true }).reason).toBe(
			"outputBlocked"
		)
		local watch = run(Stall.watch(), Stall.REFUSED_TICKS, { refused = "geode", new = true })
		expect(watch.reason).toBe("wrongItem")
		expect(watch.item).toBe("geode")
	end)
end)
