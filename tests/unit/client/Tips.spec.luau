--!strict
-- Tips come once ever and never close together, and the Shop button's mark keeps away from them too.

local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local STEP_SECONDS = 0.1

-- A client with nothing else on screen, so that a tip that is up is drawn, unless something is put `inFront`.
local function client(): any
	local told: { [string]: boolean } = {}
	local ui = uikit.new({
		["src/client/state/Remembered.luau"] = {
			isTold = function(id: string): boolean
				return told[id] == true
			end,
			tell = function(id: string)
				told[id] = true
			end,
			isLoaded = function(): boolean
				return true
			end,
		},
	})
	local Store = ui.load("src/client/state/Store")
	local made = {
		ui = ui,
		told = told,
		Store = Store,
		Tips = ui.load("src/client/state/Tips"),
		Nudges = ui.load("src/client/state/Nudges"),
		inFront = nil :: string?,
	}
	function made.run(seconds: number)
		for _ = 1, math.ceil(seconds / STEP_SECONDS) do
			Store.noticeSlot(made.inFront or if Store.tip() then "tip" else nil)
			-- A touch less, so that it's a whole number of frames.
			ui.run(STEP_SECONDS - 0.001)
		end
	end
	function made.up(): string?
		local tip = Store.tip()
		return tip and tip.id
	end
	return made
end

describe("Tips", function()
	it("come once ever, when they had their whole time", function()
		local one = client()
		one.Tips.show("travel")
		one.run(one.Tips.SECONDS - 1)
		expect(one.up()).toBe("travel")
		one.run(2)
		expect(one.up()).toBe(nil)
		expect(one.told.travel).toBe(true)
		one.run(500)
		one.Tips.show("travel")
		expect(one.up()).toBe(nil)
	end)

	it("count as read after a moment, though they no longer fit", function()
		local one = client()
		one.Tips.show("travel")
		one.run(one.Tips.READ_SECONDS + 1)
		one.Tips.hide("travel")
		expect(one.told.travel).toBe(true)
	end)

	it("may come back when nobody had time to read them", function()
		local one = client()
		one.Tips.show("travel")
		one.run(1)
		one.Tips.hide("travel")
		expect(one.told.travel).toBe(nil)
		one.run(one.Tips.AGAIN_SECONDS - 5)
		one.Tips.show("travel")
		expect(one.up()).toBe(nil)
		one.run(10)
		one.Tips.show("travel")
		expect(one.up()).toBe("travel")
	end)

	it("aren't read while something is in front of them", function()
		local one = client()
		one.inFront = "toast"
		one.Tips.show("travel")
		one.run(60)
		expect(one.up()).toBe("travel")
		one.Tips.hide("travel")
		expect(one.told.travel).toBe(nil)
		expect(one.Tips.isOver("travel")).toBe(false)
	end)

	it("leave a gap after one another and after the mark, and none is lost", function()
		local one = client()
		one.Tips.show("travel")
		one.Tips.show("spend_sparks")
		one.run(one.Tips.SECONDS + 2)
		expect(one.up()).toBe(nil)
		one.run(one.Nudges.APART_SECONDS - one.Tips.SECONDS - 1)
		expect(one.up()).toBe("spend_sparks")

		local two = client()
		two.Nudges.said()
		two.Tips.show("travel")
		two.run(two.Nudges.APART_SECONDS - 1)
		expect(two.up()).toBe(nil)
		two.run(2)
		expect(two.up()).toBe("travel")
	end)
end)

describe("The Shop button's mark", function()
	-- A player who can pay for the first Core Boost.
	local function shopper(): any
		local one = client()
		one.Store.upgrades({ core_boost = 1 })
		one.Store.tracks({ core_boost = 21 })
		one.Store.cash(120)
		one.ui.load("src/client/play/ShopWatch").start()
		return one
	end

	it("comes up on the button, and goes when the Shop is opened", function()
		local one = shopper()
		one.run(1)
		expect(one.Store.dots().shop).toBe(true)
		one.Store.openScreen("shop")
		one.run(1)
		one.Store.closeScreen()
		one.run(60)
		expect(one.Store.dots().shop == true).toBe(false)
	end)

	it("waits for the player to leave Build mode", function()
		local one = shopper()
		one.Store.dots({})
		one.Store.openScreen("shop")
		one.run(1)
		one.Store.closeScreen()
		one.Store.upgrades({ core_boost = 2 })
		one.Store.cash(170)
		one.Store.buildActive(true)
		one.run(120)
		expect(one.Store.dots().shop == true).toBe(false)
		one.Store.buildActive(false)
		one.run(1)
		expect(one.Store.dots().shop).toBe(true)
	end)

	it("keeps away from a tip", function()
		local one = client()
		one.Store.upgrades({ core_boost = 1 })
		one.Store.tracks({ core_boost = 21 })
		one.Store.cash(120)
		one.Tips.show("travel")
		one.ui.load("src/client/play/ShopWatch").start()
		one.run(one.Nudges.APART_SECONDS - 1)
		expect(one.Store.dots().shop == true).toBe(false)
		one.run(2)
		expect(one.Store.dots().shop).toBe(true)
	end)
end)
