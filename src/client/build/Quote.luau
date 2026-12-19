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

-- What some commands cost altogether: less than 0 pays back. Runs them on the preview.
function Quote.run(preview: Preview.Preview, commands: { Types.Command }): number
	local owned = preview:owned()
	local total = 0
	for _, command in commands do
		if command.kind == "Place" then
			local floor, tier = command.floor, command.tier or 1
			if Quote.isSold(command.typeId, floor) then
				total += Prices.place(command.typeId, floor, Prices.owned(owned, command.typeId, floor))
				total += Prices.upgrades(command.typeId, floor, tier)
			end
			Prices.adjust(owned, command, 1)
		elseif command.kind == "Remove" or command.kind == "SetTier" or command.kind == "Move" then
			local building = preview:building(command.id)
			if building then
				if command.kind == "Remove" then
					total -= Quote.refund(building, owned)
					Prices.adjust(owned, building, -1)
				elseif command.kind == "SetTier" then
					if Quote.isSold(building.typeId, building.floor) then
						total += Prices.upgrades(building.typeId, building.floor, command.tier)
						total -= Prices.upgrades(building.typeId, building.floor, building.tier)
					end
				elseif Quote.isSold(building.typeId, command.floor) then
					total += Prices.move(building, command.floor, owned)
					Prices.adjust(owned, building, -1)
					Prices.adjust(owned, { typeId = building.typeId, floor = command.floor }, 1)
				end
			end
		end
		preview:run(command)
	end
	return total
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

-- The ones to leave off first when there isn't room for everything. Dragging a belt places bridges by itself, and a
-- Sorter comes early but is wanted less often than the Crafters that come after it.
local UNPINNED = { "bridge", "cash_portal", "sorter" }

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

-- The buildings on the hotbar: the ones that are unlocked, then the next ones to be.
function Quote.pins(unlocks: Unlocks): { string }
	local pins: { string } = {}
	for _, id in Quote.parts do
		if unlocks.buildings[id] then
			table.insert(pins, id)
		end
	end
	for _, id in UNPINNED do
		local at = table.find(pins, id)
		if at and #pins > Quote.PINS then
			table.remove(pins, at)
		end
	end
	for _, id in Quote.parts do
		if #pins < Quote.PINS and not unlocks.buildings[id] then
			table.insert(pins, id)
		end
	end
	for i = #pins, Quote.PINS + 1, -1 do
		pins[i] = nil
	end
	return pins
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
