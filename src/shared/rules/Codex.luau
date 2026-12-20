--!strict
-- Which items and variants a player has come across, and which of those they have collected the reward for.

local Content = require("../content/Content")
local Lookup = require("./Lookup")
local Progress = require("./Progress")
local Types = require("../sim/Types")

-- By item id, then variant id: false when found, and true once claimed. Plain data, to be saved as it is.
export type State = { [string]: { [string]: boolean } }

export type Entry = { item: string, variant: string }

-- What is sent to the owner about one item: a bit for each variant, by its place in Content.variants (1 for the first).
export type Packed = { item: string, found: number, claimed: number }

-- One variant of an item, as the Codex screen shows it.
export type Mark = { variant: string, found: boolean, claimed: boolean }

-- An item, as the Codex screen shows it. `marks` are in the order of Content.variants.
export type Card = {
	item: string,
	layer: number,
	-- Whether anything of it has been found.
	known: boolean,
	marks: { Mark },
	found: number,
	-- Found, and not claimed yet.
	unclaimed: number,
}

-- The items of one layer. A layer that isn't open is shown locked, without its items' names.
export type Page = {
	layer: number,
	open: boolean,
	cards: { Card },
	found: number,
	total: number,
	-- Every item has been found.
	discovered: boolean,
	-- Every variant of every item has been found too.
	complete: boolean,
}

-- How far the player is to the next step of Codex luck: `into` of `step` finds, `left` to go, and the bonus so far.
export type Luck = { percent: number, into: number, step: number, left: number }

local Codex = {}

-- How many entries there are to find.
Codex.TOTAL = #Content.items * #Content.variants

function Codex.new(): State
	return {}
end

-- Adds everything in some counts that isn't there yet. Returns what it added.
function Codex.find(state: State, counts: Types.Counts): { Entry }
	local found: { Entry } = {}
	for item, variants in counts do
		for variant, count in variants do
			local entries = state[item]
			if count > 0 and (entries == nil or entries[variant] == nil) then
				entries = entries or {}
				state[item] = entries
				entries[variant] = false
				table.insert(found, { item = item, variant = variant })
			end
		end
	end
	return found
end

-- Claims an entry. Returns the Sparks it pays, or nil when it hasn't been found or has been claimed already.
function Codex.claim(state: State, entry: Entry): number?
	local entries = state[entry.item]
	if entries == nil or entries[entry.variant] ~= false or Lookup.variants[entry.variant] == nil then
		return nil
	end
	entries[entry.variant] = true
	return Progress.claimSparks(entry.variant)
end

-- How many entries have been found, and how many of those claimed.
function Codex.count(state: State): (number, number)
	local found, claimed = 0, 0
	for _, entries in state do
		for _, isClaimed in entries do
			found += 1
			if isClaimed then
				claimed += 1
			end
		end
	end
	return found, claimed
end

-- Everything found and not claimed yet, item by item in the order of the content.
function Codex.unclaimed(state: State): { Entry }
	local list: { Entry } = {}
	for _, item in Content.items do
		local entries = state[item.id]
		if entries then
			for _, variant in Content.variants do
				if entries[variant.id] == false then
					table.insert(list, { item = item.id, variant = variant.id })
				end
			end
		end
	end
	return list
end

-- Claims everything there is to claim. Returns the Sparks it pays, and what it claimed.
function Codex.claimAll(state: State): (number, { Entry })
	local sparks = 0
	local claimed = Codex.unclaimed(state)
	for _, entry in claimed do
		sparks += Codex.claim(state, entry) or 0
	end
	return sparks, claimed
end

-- The Codex as it is sent: only items with something found, in the order of the content.
function Codex.pack(state: State): { Packed }
	local list: { Packed } = {}
	for _, item in Content.items do
		local entries = state[item.id]
		if entries then
			local found, claimed = 0, 0
			for index, variant in Content.variants do
				local entry = entries[variant.id]
				if entry ~= nil then
					found = bit32.bor(found, bit32.lshift(1, index - 1))
				end
				if entry == true then
					claimed = bit32.bor(claimed, bit32.lshift(1, index - 1))
				end
			end
			if found ~= 0 then
				table.insert(list, { item = item.id, found = found, claimed = claimed })
			end
		end
	end
	return list
end

-- Turns what pack sent back into a Codex. Leaves out anything that isn't in the content.
function Codex.unpack(list: { Packed }): State
	local state: State = {}
	for _, packed in list do
		if Lookup.items[packed.item] then
			local entries: { [string]: boolean } = {}
			for index, variant in Content.variants do
				local bit = bit32.lshift(1, index - 1)
				if bit32.band(packed.found, bit) ~= 0 then
					entries[variant.id] = bit32.band(packed.claimed, bit) ~= 0
				end
			end
			if next(entries) then
				state[packed.item] = entries
			end
		end
	end
	return state
end

-- How many entries count towards Codex luck: every one found, claimed or not, the same number as the Collection's
-- count. Claiming one pays Sparks only.
function Codex.luckEntries(state: State): number
	local found = Codex.count(state)
	return found
end

-- What Codex luck that many entries give, and how far it is to the next step of it.
function Codex.luck(entries: number): Luck
	local tuning = Content.tuning.codexLuck
	local into = entries % tuning.entries
	return {
		percent = entries // tuning.entries * tuning.permille / 10,
		into = into,
		step = tuning.entries,
		left = tuning.entries - into,
	}
end

-- How an item is made: by what (building ids, or "pickaxe" for by hand), and from what.
export type Maker = { by: { string }, inputs: { { item: string, count: number } } }

-- Whether an item comes out of a node, and whether the node is one a drill can dig: every node but a geode's gives its
-- item to the pickaxe too.
local function dug(itemId: string): (boolean, boolean)
	local isDug, byHand = false, false
	for _, floor in Content.floors do
		for _, node in floor.nodes do
			if node.item == itemId or (node.cycle ~= nil and table.find(node.cycle, itemId) ~= nil) then
				isDug = true
				byHand = byHand or Lookup.items[itemId].kind ~= "geode"
			end
		end
	end
	return isDug, byHand
end

-- How an item is made, by its plain recipe, or a boosted one if only that makes it (the rarer gems): what a drill digs
-- or a machine makes, and the pickaxe when it can too.
function Codex.maker(itemId: string): Maker
	local isDug, byHand = dug(itemId)
	if isDug then
		return { by = if byHand then { "drill", "pickaxe" } else { "drill" }, inputs = {} }
	end
	for _, boosted in { false, true } do
		local found = Codex.makerFrom(itemId, boosted)
		if found then
			return found
		end
	end
	return { by = {}, inputs = {} }
end

-- The maker of an item among the plain recipes, or among the boosted ones.
function Codex.makerFrom(itemId: string, boosted: boolean): Maker?
	for _, recipe in Content.recipes do
		if (recipe.boosted == true) == boosted then
			local makes = false
			for _, output in recipe.outputs or {} :: { { item: string, count: number } } do
				makes = makes or output.item == itemId
			end
			for _, output in recipe.weighted or {} :: { { item: string, weight: number } } do
				makes = makes or output.item == itemId
			end
			if makes then
				-- A gem also comes out of a geode node, by hand.
				local by = if recipe.weighted then { recipe.machine, "pickaxe" } else { recipe.machine }
				return { by = by, inputs = recipe.inputs }
			end
		end
	end
	return nil
end

local function cardOf(state: State, item: Types.ItemDef): Card
	local entries = state[item.id] or {}
	local marks: { Mark } = {}
	local found, unclaimed = 0, 0
	for _, variant in Content.variants do
		local entry = entries[variant.id]
		table.insert(marks, { variant = variant.id, found = entry ~= nil, claimed = entry == true })
		if entry ~= nil then
			found += 1
		end
		if entry == false then
			unclaimed += 1
		end
	end
	return { item = item.id, layer = item.layer, known = found > 0, marks = marks, found = found, unclaimed = unclaimed }
end

-- Every item, a page for each layer from the top, in the order of the content. A page is open when its layer has been
-- reached, or anything on it has been found.
function Codex.pages(state: State, reached: number): { Page }
	local pages: { Page } = {}
	for _, item in Content.items do
		local page = pages[item.layer]
		if page == nil then
			page = {
				layer = item.layer,
				open = item.layer <= reached,
				cards = {},
				found = 0,
				total = 0,
				discovered = true,
				complete = true,
			}
			pages[item.layer] = page
		end
		local card = cardOf(state, item)
		table.insert(page.cards, card)
		page.found += card.found
		page.total += #card.marks
		page.open = page.open or card.known
		page.discovered = page.discovered and card.marks[1].found
		page.complete = page.complete and card.found == #card.marks
	end
	-- Layers without items stay out.
	local list: { Page } = {}
	for layer = 1, #Content.floors do
		if pages[layer] then
			table.insert(list, pages[layer])
		end
	end
	return list
end

-- Families ------------------------------------------------------------------------------------------------------------

-- What each item is made from, by the first recipe that makes it: boosted recipes don't count, except for gems that only a
-- boosted recipe holds. Items that nothing makes are dug.
local madeFrom: { [string]: { string } } = {}
local recipes = {}
for _, recipe in Content.recipes do
	if not recipe.boosted then
		table.insert(recipes, recipe)
	end
end
for _, recipe in Content.recipes do
	if recipe.boosted and recipe.weighted then
		table.insert(recipes, recipe)
	end
end
for _, recipe in recipes do
	local outputs = {}
	if recipe.outputs then
		for _, output in recipe.outputs do
			table.insert(outputs, output.item)
		end
	end
	if recipe.weighted then
		for _, output in recipe.weighted do
			table.insert(outputs, output.item)
		end
	end
	for _, item in outputs do
		if madeFrom[item] == nil then
			local inputs = {}
			for _, input in recipe.inputs do
				table.insert(inputs, input.item)
			end
			madeFrom[item] = inputs
		end
	end
end

-- What a node gives besides its own ore, such as the Bolt Crystals in a Storm Vault vein: the node's ore.
local veinOf: { [string]: string } = {}
for _, floor in Content.floors do
	for _, node in floor.nodes do
		for _, item in (node :: any).cycle or {} do
			if item ~= node.item and veinOf[item] == nil then
				veinOf[item] = node.item
			end
		end
	end
end

-- The dug items an item comes from, in the end.
local function rootsOf(item: string, into: { [string]: boolean }, seen: { [string]: boolean })
	if seen[item] then
		return
	end
	seen[item] = true
	local inputs = madeFrom[item]
	if inputs == nil then
		into[veinOf[item] or item] = true
		return
	end
	for _, input in inputs do
		rootsOf(input, into, seen)
	end
end

-- An item's family on its layer: the dug item it all comes from, when that is one thing found on the same layer, such as
-- Sunstone for a Sun Bar or the Geode for its gems. Items made from several, or from other layers, are a family of
-- their own, "made".
function Codex.familyOf(item: string): string
	local roots: { [string]: boolean } = {}
	rootsOf(item, roots, {})
	local only: string? = nil
	for root in roots do
		if only ~= nil then
			return "made"
		end
		only = root
	end
	local def = Lookup.items[item]
	local layer = def and def.layer
	-- Gems stay with the Geode, also on a deeper layer.
	if only ~= nil and def and def.kind == "gem" then
		return only
	end
	if only == nil or Lookup.items[only] == nil or Lookup.items[only].layer ~= layer then
		return "made"
	end
	return only
end

-- A layer's items in their families, for the Collection to show together. Each family keeps the items' own order, and
-- families come in the order of their first item, so the items never change places, only where the gaps between them
-- fall.
function Codex.families(items: { string }): { { string } }
	local list: { { string } } = {}
	local byKey: { [string]: { string } } = {}
	for _, item in items do
		local key = Codex.familyOf(item)
		local family = byKey[key]
		if family == nil then
			family = {}
			byKey[key] = family
			table.insert(list, family)
		end
		table.insert(family, item)
	end
	return list
end

return Codex
