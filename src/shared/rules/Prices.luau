--!strict
-- What buildings cost, and what removing one pays back. A building on floor N costs what it does on layer N. Every price of
-- 1,000 or more is rounded to two significant figures (see util/Round), so the Shop, the Build bar and the server agree.

local Content = require("../content/Content")
local Lookup = require("./Lookup")
local Round = require("../util/Round")
local Types = require("../sim/Types")
local Upgrades = require("./Upgrades")

-- How many of each building are on each floor: owned.drill[2] is the drills on floor 2. Missing means none.
export type Owned = { [string]: { [number]: number } }

-- A building to price: something to place, to remove, or on a plot. Its tier is 1 if left out.
export type Building = { typeId: string, floor: number, tier: number? }

local Prices = {}

local function defOf(typeId: string)
	local def = Lookup.buildings[typeId]
	assert(def, `there is no building called {typeId}`)
	return def
end

-- The price of a first one, which upgrades go by.
local function basePrice(typeId: string, floor: number): number
	local def = defOf(typeId)
	if def.costByLayer then
		local price = def.costByLayer[floor]
		assert(price, `{typeId} has no price on layer {floor}`)
		return price
	end
	assert(def.cost, `{typeId} isn't for sale`)
	return def.cost
end

-- Placing one, with this many already on that floor. Only drills get dearer.
function Prices.place(typeId: string, floor: number, owned: number): number
	local base = basePrice(typeId, floor)
	if defOf(typeId).kind == "drill" then
		-- The sliver stops a price that comes to a whole number, such as 2,645, from being cut to the one below.
		return Round.price(math.floor(base * Content.tuning.drillCostGrowth ^ owned + 1e-6))
	end
	return Round.price(base)
end

-- Taking one up to `tier` from the tier below.
function Prices.upgrade(typeId: string, floor: number, tier: number): number
	local tiers = #defOf(typeId).tiers
	assert(tier >= 2 and tier <= tiers, `{typeId} can't be upgraded to tier {tier}`)
	return Round.price(basePrice(typeId, floor) * Content.tuning.tierCostMultipliers[tier])
end

-- Every upgrade on a building of this tier. Nothing for lanes, as Belt Speed pays for all of theirs at once.
function Prices.upgrades(typeId: string, floor: number, tier: number): number
	local total = 0
	if Upgrades.isLane(typeId) then
		return total
	end
	for reached = 2, tier do
		total += Prices.upgrade(typeId, floor, reached)
	end
	return total
end

-- What removing one pays back, with this many on that floor, counting it.
function Prices.refund(typeId: string, floor: number, owned: number, tier: number?): number
	return Prices.place(typeId, floor, math.max(owned - 1, 0)) + Prices.upgrades(typeId, floor, tier or 1)
end

-- Counts a plot's buildings. Takes what world:layout returns.
function Prices.count(buildings: { Building } | { Types.LayoutBuilding }): Owned
	local owned: Owned = {}
	for _, building in buildings :: { any } do
		Prices.adjust(owned, building, 1)
	end
	return owned
end

function Prices.owned(owned: Owned, typeId: string, floor: number): number
	local floors = owned[typeId]
	return floors and floors[floor] or 0
end

-- Adds to a count.
function Prices.adjust(owned: Owned, building: Building, change: number)
	local floors = owned[building.typeId] or {}
	owned[building.typeId] = floors
	floors[building.floor] = (floors[building.floor] or 0) + change
end

local function copy(owned: Owned): Owned
	local result: Owned = {}
	for typeId, floors in owned do
		result[typeId] = table.clone(floors)
	end
	return result
end

-- Placing all of these, with their upgrades. `owned` is what is there before.
function Prices.placeAll(buildings: { Building }, owned: Owned): number
	local counts = copy(owned)
	local total = 0
	for _, building in buildings do
		local typeId, floor = building.typeId, building.floor
		total += Prices.place(typeId, floor, Prices.owned(counts, typeId, floor))
		total += Prices.upgrades(typeId, floor, building.tier or 1)
		Prices.adjust(counts, building, 1)
	end
	return total
end

-- What removing all of these pays back. `owned` is what is there before, counting them.
function Prices.refundAll(buildings: { Building }, owned: Owned): number
	local counts = copy(owned)
	local total = 0
	for _, building in buildings do
		local count = Prices.owned(counts, building.typeId, building.floor)
		total += Prices.refund(building.typeId, building.floor, count, building.tier)
		Prices.adjust(counts, building, -1)
	end
	return total
end

-- Moving a building to another floor, which must be charged: the same as removing it and placing it there. Less than 0
-- pays back. 0 within a floor.
function Prices.move(building: Building, toFloor: number, owned: Owned): number
	if building.floor == toFloor then
		return 0
	end
	local typeId, tier = building.typeId, building.tier or 1
	local paid = Prices.place(typeId, toFloor, Prices.owned(owned, typeId, toFloor))
		+ Prices.upgrades(typeId, toFloor, tier)
	return paid - Prices.refund(typeId, building.floor, Prices.owned(owned, typeId, building.floor), tier)
end

function Prices.canAfford(cash: number, price: number): boolean
	return cash >= price
end

return Prices
