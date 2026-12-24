--!strict
-- When the "!" on the Shop button comes up, and when it doesn't.

local ShopMark = require("../../../src/client/play/ShopMark")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local REST, AGAIN = ShopMark.REST_SECONDS, ShopMark.AGAIN_SECONDS

-- A player to try it on: `at` looks once, with some cash, and says whether the mark came up. The mark stays up until the
-- Shop is opened, as on the button.
local function player(): any
	local mark = ShopMark.new()
	local made = { isUp = false, isCalm = true, level = 2, price = 100 }
	local function look(now: number, cash: number, isOpen: boolean): boolean
		local came = ShopMark.step(mark, {
			now = now,
			cash = cash,
			offers = {
				{
					id = "core_boost",
					level = made.level,
					currency = "cash" :: "cash",
					price = made.price,
					canPay = cash >= made.price,
				},
			},
			isOpen = isOpen,
			isUp = made.isUp,
			isCalm = made.isCalm,
		})
		made.isUp = not isOpen and (made.isUp or came)
		return came
	end
	function made.at(now: number, cash: number): boolean
		return look(now, cash, false)
	end
	function made.open(now: number, cash: number)
		look(now, cash, true)
	end
	function made.unlock()
		ShopMark.unlock(mark)
	end
	return made
end

describe("The Shop button's mark", function()
	it("comes up when a level can be paid for, once", function()
		local one = player()
		expect(one.at(0, 99)).toBe(false)
		expect(one.at(1, 100)).toBe(true)
		expect(one.at(2, 100)).toBe(false)
		-- Spent on something else and earned again, with the Shop never opened: it is still up, and doesn't come again.
		expect(one.at(3, 10)).toBe(false)
		expect(one.at(200, 100)).toBe(false)
		expect(one.isUp).toBe(true)
	end)

	it("comes up again for the next level, not for the one that was seen in the Shop", function()
		local one = player()
		one.at(0, 100)
		one.open(5, 150)
		expect(one.isUp).toBe(false)
		expect(one.at(5 + REST, 150)).toBe(false)
		one.open(40, 150)
		one.level, one.price = 3, 170
		expect(one.at(40 + REST, 169)).toBe(false)
		expect(one.at(41 + REST, 170)).toBe(true)
	end)

	it("comes up when a quest puts something on sale, whether or not it can be paid for", function()
		local one = player()
		expect(one.at(0, 0)).toBe(false)
		one.unlock()
		expect(one.at(1, 0)).toBe(true)
		one.open(2, 0)
		expect(one.at(500, 0)).toBe(false)
	end)

	it("waits while the button is out of sight or something else has the eye", function()
		local one = player()
		one.isCalm = false
		expect(one.at(0, 100)).toBe(false)
		expect(one.at(60, 100)).toBe(false)
		one.isCalm = true
		expect(one.at(61, 100)).toBe(true)
	end)

	it("leaves the player alone for a while after the Shop closes", function()
		local one = player()
		one.open(0, 100)
		one.level, one.price = 3, 170
		expect(one.at(REST - 1, 500)).toBe(false)
		expect(one.at(REST, 500)).toBe(true)
	end)

	it("comes back for what was left in the Shop, if there is cash to spare for it", function()
		local one = player()
		one.open(0, 150)
		expect(one.at(AGAIN + 100, 199)).toBe(false)
		expect(one.at(AGAIN + 101, 200)).toBe(true)

		local two = player()
		two.open(0, 1_000)
		expect(two.at(AGAIN - 1, 1_000)).toBe(false)
		expect(two.at(AGAIN, 1_000)).toBe(true)
		two.open(AGAIN + 5, 1_000)
		expect(two.at(AGAIN * 2 + 4, 1_000)).toBe(false)
		expect(two.at(AGAIN * 2 + 5, 1_000)).toBe(true)
	end)

	it("counts a level that a Recore took back as new", function()
		local one = player()
		one.level = 9
		one.open(0, 100)
		one.level = 2
		expect(one.at(30, 100)).toBe(true)
	end)
end)
