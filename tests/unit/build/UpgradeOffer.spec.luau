--!strict
-- The Upgrade button on a building's card: its price, what the next Level gives, and why it can't be bought now, in
-- the same words as the Upgrade tool's tip.

local harness = require("../../harness")
local place = require("../../place")

local Strings = place.load("src/shared/content/Strings")
local UpgradeOffer = place.load("src/client/build/UpgradeOffer")

local describe, it, expect = harness.describe, harness.it, harness.expect

local function facts(changes: { [string]: any }): any
	local made: any = { typeId = "drill", tier = 1, levels = 3, price = 100, nextUnlocked = true, cash = 500 }
	for key, value in changes do
		made[key] = value
	end
	return made
end

describe("UpgradeOffer.of", function()
	it("offers the next Level with its price and what it gives when there's cash for it", function()
		local offer = UpgradeOffer.of(facts({}))
		expect(offer.state).toBe("buy")
		expect(offer.price).toBe(100)
		expect(offer.level).toBe(2)
		expect(offer.gives).toBe("Level 2: 30 to 60/min")
		expect(offer.why).toBe(nil)
	end)

	it("can be bought with exactly the cash there is", function()
		expect(UpgradeOffer.of(facts({ cash = 100 })).state).toBe("buy")
	end)

	it("says when there isn't cash for it, and still says what it gives", function()
		local offer = UpgradeOffer.of(facts({ cash = 99 }))
		expect(offer.state).toBe("short")
		expect(offer.price).toBe(100)
		expect(offer.gives).toBe("Level 2: 30 to 60/min")
		expect(offer.why).toBe(Strings.build.reasons.cantAfford)
	end)

	it("says when the next Level isn't unlocked yet, even with cash for it", function()
		local offer = UpgradeOffer.of(facts({ nextUnlocked = false }))
		expect(offer.state).toBe("locked")
		expect(offer.why).toBe(Strings.build.reasons.locked)
	end)

	it("says the top Level at the top, with no price", function()
		local top = facts({ tier = 3 })
		top.price = nil
		local offer = UpgradeOffer.of(top)
		expect(offer.state).toBe("top")
		expect(offer.price).toBe(0)
		expect(offer.level).toBe(3)
		expect(offer.why).toBe(Strings.build.offer.top)
		-- Max Level is said once, with nothing under it.
		expect(offer.gives).toBe("")
	end)

	it("has no button for a building with one Level, or for belts, which get faster in the Shop", function()
		expect(UpgradeOffer.of(facts({ typeId = "cash_portal", levels = 1 }))).toBe(nil)
		expect(UpgradeOffer.of(facts({ typeId = "belt" }))).toBe(nil)
		expect(UpgradeOffer.of(facts({ typeId = "lift" }))).toBe(nil)
	end)
end)

describe("UpgradeOffer.gives", function()
	it("names the next Level and what it changes", function()
		expect(UpgradeOffer.gives("drill", 2)).toBe("Level 3: 60 to 120/min")
		expect(UpgradeOffer.gives("generator", 1)).toBe("Level 2: Boost +5% to +10%")
	end)
end)
