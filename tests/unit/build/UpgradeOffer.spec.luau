--!strict
-- The Upgrade button on a building's card: its price, what the next Level changes, and why it can't be bought now; and
-- the Upgrade tool's tip.

local harness = require("../../harness")
local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Facts = place.load("src/client/build/Facts")
local Strings = place.load("src/shared/content/Strings")
local UpgradeOffer = place.load("src/client/build/UpgradeOffer")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- A building at a Level, on a plot at its usual speed unless `more` says otherwise.
local function now(typeId: string, tier: number, more: { [string]: any }?): any
	local made: any = { typeId = typeId, tier = tier, speed = 1000 }
	for key, value in more or {} :: { [string]: any } do
		made[key] = value
	end
	return made
end

local function facts(changes: { [string]: any }): any
	local made: any = { levels = 3, price = 100, nextUnlocked = true, cash = 500 }
	for key, value in changes do
		made[key] = value
	end
	made.now = made.now or now("drill", 1)
	return made
end

describe("UpgradeOffer.of", function()
	it("offers the next Level with its price and what it gives when there's cash for it", function()
		local offer = UpgradeOffer.of(facts({}))
		expect(offer.state).toBe("buy")
		expect(offer.price).toBe(100)
		expect(offer.level).toBe(2)
		expect(offer.gives).toBe("30 → 60/min")
		expect(offer.why).toBe(nil)
	end)

	it("can be bought with exactly the cash there is", function()
		expect(UpgradeOffer.of(facts({ cash = 100 })).state).toBe("buy")
	end)

	it("says when there isn't cash for it, and still says what it gives", function()
		local offer = UpgradeOffer.of(facts({ cash = 99 }))
		expect(offer.state).toBe("short")
		expect(offer.price).toBe(100)
		expect(offer.gives).toBe("30 → 60/min")
		expect(offer.why).toBe(Strings.build.reasons.cantAfford)
	end)

	it("says when the next Level isn't unlocked yet, even with cash for it", function()
		local offer = UpgradeOffer.of(facts({ nextUnlocked = false }))
		expect(offer.state).toBe("locked")
		expect(offer.why).toBe(Strings.build.reasons.locked)
	end)

	it("says the top Level at the top, with no price", function()
		local top = facts({ now = now("drill", 3) })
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
		expect(UpgradeOffer.of(facts({ now = now("cash_portal", 1), levels = 1 }))).toBe(nil)
		expect(UpgradeOffer.of(facts({ now = now("belt", 1) }))).toBe(nil)
		expect(UpgradeOffer.of(facts({ now = now("lift", 1) }))).toBe(nil)
	end)
end)

describe("UpgradeOffer.gives", function()
	it("names the next Level and what it changes", function()
		expect(UpgradeOffer.gives(now("drill", 2))).toBe("Level 3: 60 → 120/min")
		expect(UpgradeOffer.gives(now("generator", 1))).toBe("Level 2: Boost +5% → +10%")
	end)
end)

describe("What the button says and what the card says", function()
	it("go by the same rate, with whatever speeds the plot up in both", function()
		-- An overcharge, as in the report: the card said 51 a minute, and its button 30 to 60.
		expect(UpgradeOffer.of(facts({ now = now("drill", 1, { speed = 1700 }) })).gives).toBe("51 → 102/min")

		local seen = 0
		for _, def in Content.buildings do
			for tier = 1, #def.tiers - 1 do
				for _, speed in { 1000, 1200, 1700, 3400, 8000 } do
					for _, more in { {}, { rich = true }, { making = "boost_sun_prism" } } :: { { [string]: any } } do
						if more.making and def.id ~= "assembler" then
							continue
						end
						local here = now(def.id, tier, more)
						here.speed = speed
						local offer = UpgradeOffer.of(facts({ now = here, levels = #def.tiers }))
						if offer == nil then
							continue
						end
						local from, to = string.match(offer.gives, "^%+?([%d,]+)%%? → %+?([%d,]+)")
						local after: any = table.clone(here)
						after.tier += 1
						local says: { string? } = {}
						for _, info in { here, after } do
							for _, line in Facts.building(info).lines do
								local out = if line.flow then line.flow.outputs[1] else nil
								if out and out.count then
									table.insert(says, (string.match(out.text, "[%d,]+")))
									break
								end
							end
						end
						expect({ from, to }).toEqual(says)
						seen += 1
					end
				end
			end
		end
		expect(seen > 50).toBe(true)
	end)
end)
