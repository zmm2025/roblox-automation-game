--!strict
-- What building things costs. Only for showing: the server decides what is really paid.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Prices = require(ReplicatedStorage.Shared.rules.Prices)
local Preview = require(script.Parent.Preview)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)

local Quote = {}

-- Whether a building is for sale on a floor.
function Quote.isSold(typeId: string, floor: number): boolean
	local def = Kinds.def[typeId]
	if def == nil or def.outline then
		return false
	end
	return def.cost ~= nil or (def.costByLayer ~= nil and def.costByLayer[floor] ~= nil)
end

-- What the next one costs, or nil when it isn't for sale.
function Quote.place(typeId: string, floor: number, owned: Prices.Owned): number?
	if not Quote.isSold(typeId, floor) then
		return nil
	end
	return Prices.place(typeId, floor, Prices.owned(owned, typeId, floor))
end

-- What upgrading a building by one Mk costs, or nil when it's at its last. Belts are upgraded in the shop.
function Quote.upgrade(building: { typeId: string, floor: number, tier: number }): number?
	local def = Kinds.def[building.typeId]
	if
		def == nil
		or building.tier >= #def.tiers
		or Upgrades.isLane(building.typeId)
		or not Quote.isSold(building.typeId, building.floor)
	then
		return nil
	end
	return Prices.upgrade(building.typeId, building.floor, building.tier + 1)
end

-- What removing a building pays back.
function Quote.refund(building: { typeId: string, floor: number, tier: number }, owned: Prices.Owned): number
	if not Quote.isSold(building.typeId, building.floor) then
		return 0
	end
	local count = Prices.owned(owned, building.typeId, building.floor)
	return Prices.refund(building.typeId, building.floor, count, building.tier)
end

-- What some commands cost altogether: less than 0 pays back. The second result is whether one of them needs room for
-- another building on a floor that holds as many as it can. Runs them on the preview.
function Quote.run(preview: Preview.Preview, commands: { Types.Command }): (number, boolean)
	local owned = preview:owned()
	local total = 0
	local isFull = false
	-- How many are on each floor. The server counts them the same way.
	local standing: { [number]: number } = {}
	for _, floors in owned do
		for floor, count in floors do
			standing[floor] = (standing[floor] or 0) + count
		end
	end
	local function add(floor: number)
		local count = standing[floor] or 0
		isFull = isFull or count >= Content.tuning.buildingsPerFloor
		standing[floor] = count + 1
	end
	for _, command in commands do
		if command.kind == "Place" then
			local floor, tier = command.floor, command.tier or 1
			add(floor)
			if Quote.isSold(command.typeId, floor) then
				total += Prices.place(command.typeId, floor, Prices.owned(owned, command.typeId, floor))
				total += Prices.upgrades(command.typeId, floor, tier)
			end
			Prices.adjust(owned, command, 1)
		elseif command.kind == "Remove" or command.kind == "SetTier" or command.kind == "Move" then
			local building = preview:building(command.id)
			if building then
				if command.kind == "Remove" then
					standing[building.floor] -= 1
					total -= Quote.refund(building, owned)
					Prices.adjust(owned, building, -1)
				elseif command.kind == "SetTier" then
					if Quote.isSold(building.typeId, building.floor) then
						total += Prices.upgrades(building.typeId, building.floor, command.tier)
						total -= Prices.upgrades(building.typeId, building.floor, building.tier)
					end
				else
					if command.floor ~= building.floor then
						standing[building.floor] -= 1
						add(command.floor)
					end
					if Quote.isSold(building.typeId, command.floor) then
						total += Prices.move(building, command.floor, owned)
						Prices.adjust(owned, building, -1)
						Prices.adjust(owned, { typeId = building.typeId, floor = command.floor }, 1)
					end
				end
			end
		end
		preview:run(command)
	end
	return total, isFull
end

-- Unlocking ------------------------------------------------------------------------------------------------------------

-- The buildings that are unlocked, the highest Mk of each that has had one unlocked, and the level of each upgrade in
-- the shop.
export type Unlocks = {
	buildings: { [string]: boolean },
	tiers: { [string]: number },
	levels: Upgrades.Levels,
}

-- Whether a Mk of a building is unlocked. Some buildings share another's Mks.
function Quote.isUnlocked(unlocks: Unlocks, typeId: string, tier: number): boolean
	if unlocks.buildings[typeId] ~= true then
		return false
	end
	local def = Kinds.def[typeId]
	return tier <= (unlocks.tiers[def and def.tiersWith or typeId] or 1)
end

-- The Mk to place. Belt Speed sets it for belts and what goes with them.
function Quote.tierFor(unlocks: Unlocks, typeId: string): number
	return Upgrades.placeTier(unlocks.levels, typeId)
end

-- Parts ----------------------------------------------------------------------------------------------------------------

Quote.PINS = 7

-- Every building a player can place, in the order they're unlocked.
Quote.parts = (function(): { string }
	local list: { string } = {}
	local function add(id: string)
		if Kinds.def[id] and not Kinds.def[id].outline and not table.find(list, id) then
			table.insert(list, id)
		end
	end
	for _, quests in Content.quests do
		for _, quest in quests do
			for _, unlock in quest.unlocks do
				if unlock.kind == "building" then
					add(unlock.id)
				end
			end
		end
	end
	-- Whatever no quest unlocks yet.
	for _, def in Content.buildings do
		add(def.id)
	end
	return list
end)()

-- The buildings on the hotbar, slot by slot: the ones that are unlocked, then the next ones to be. A building keeps the
-- slot it had in `previous` for good, a newly unlocked one takes the first slot that isn't one of those, and once every
-- slot holds an unlocked building the rest go to More. So an unlock never moves a building the player already had.
-- `saved` is the row from their last visit: a building that has no slot in `previous` goes back to its slot there, if
-- that slot is free, so the row comes back the same after rejoining.
function Quote.pins(unlocks: Unlocks, previous: { string }?, saved: { string }?): { string }
	local pins: { [number]: string } = {}
	local taken: { [string]: boolean } = {}
	for _, from in { previous or {}, saved or {} } :: { { string } } do
		for index, id in from do
			if index <= Quote.PINS and pins[index] == nil and unlocks.buildings[id] and not taken[id] then
				pins[index] = id
				taken[id] = true
			end
		end
	end
	local function fill(id: string)
		for index = 1, Quote.PINS do
			if pins[index] == nil then
				pins[index] = id
				taken[id] = true
				return
			end
		end
	end
	-- Unlocked ones first, in the order they're unlocked, then the next ones to be.
	for _, wanted in { true, false } do
		for _, id in Quote.parts do
			if not taken[id] and (unlocks.buildings[id] == true) == wanted then
				fill(id)
			end
		end
	end
	local list: { string } = {}
	for index = 1, Quote.PINS do
		if pins[index] then
			table.insert(list, pins[index])
		end
	end
	return list
end

-- The build menu's groups, by Strings.build.menu.
function Quote.group(typeId: string): "logistics" | "production" | "special"
	local kind = Kinds.of[typeId]
	if kind == "drill" or kind == "machine" then
		return "production"
	elseif kind == "seller" or kind == "generator" then
		return "special"
	end
	return "logistics"
end

return Quote
