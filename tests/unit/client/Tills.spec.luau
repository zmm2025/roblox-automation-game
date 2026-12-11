--!strict

local Tills = require("../../../src/client/play/Tills")
local harness = require("../../harness")

local it, expect = harness.it, harness.expect

local function total(pops: { Tills.Pop }): number
	local cash = 0
	for _, pop in pops do
		cash += pop.cash
	end
	return cash
end

it("shows a till's first sale at once", function()
	local tills = Tills.new(1, 5)
	Tills.add(tills, "core", 2)
	local pops = Tills.take(tills, 10)
	expect(#pops).toBe(1)
	expect(pops[1].cash).toBe(2)
	expect(pops[1].sales).toBe(1)
end)

it("adds up the sales in between", function()
	local tills = Tills.new(1, 5)
	Tills.add(tills, "core", 2)
	Tills.take(tills, 10)
	for _ = 1, 6 do
		Tills.add(tills, "core", 8)
	end
	expect(#Tills.take(tills, 10.9)).toBe(0)
	local pops = Tills.take(tills, 11)
	expect(#pops).toBe(1)
	expect(pops[1].cash).toBe(48)
	expect(pops[1].sales).toBe(6)
end)

it("shows nothing when nothing has been sold", function()
	local tills = Tills.new(1, 5)
	expect(#Tills.take(tills, 10)).toBe(0)
	Tills.add(tills, "core", 2)
	Tills.take(tills, 10)
	expect(#Tills.take(tills, 20)).toBe(0)
end)

it("keeps tills apart", function()
	local tills = Tills.new(1, 5)
	Tills.add(tills, "core", 2)
	Tills.add(tills, "portal", 9)
	local pops = Tills.take(tills, 10)
	expect(#pops).toBe(2)
	expect(pops[1].key).toBe("portal")
	expect(pops[2].key).toBe("core")
end)

it("shows so many a second, the biggest first", function()
	local tills = Tills.new(1, 3)
	for seller = 1, 8 do
		Tills.add(tills, seller, seller)
	end
	local pops = Tills.take(tills, 10)
	expect(#pops).toBe(3)
	expect(pops[1].cash).toBe(8)
	expect(pops[3].cash).toBe(6)
	expect(#Tills.take(tills, 10.5)).toBe(0)
	expect(Tills.take(tills, 11)[1].cash).toBe(5)
end)

it("never loses any cash", function()
	local tills = Tills.new(1, 4)
	local sold, shown = 0, 0
	for tick = 1, 400 do
		local now = tick * 0.1
		for seller = 1, 12 do
			if (tick + seller) % 3 == 0 then
				Tills.add(tills, seller, seller * 5)
				sold += seller * 5
			end
		end
		shown += total(Tills.take(tills, now))
	end
	for later = 1, 10 do
		shown += total(Tills.take(tills, 100 + later))
	end
	expect(shown).toBe(sold)
end)
