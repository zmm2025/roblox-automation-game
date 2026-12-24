--!strict
-- Everything in the game that a simulated player could use, for the pacing check to say what none of them ever does. All
-- of it is read from the content tables, except for the few things that aren't in one, so that whatever is added to the
-- game turns up here by itself: with no reason beside it until someone teaches a plan to use it, or gives one below.

local Content = require("../../src/shared/content/Content")
local Events = require("../../src/shared/content/Events")
local HandTools = require("../../src/shared/content/HandTools")
local Quests = require("../../src/shared/content/Quests")
local Tracks = require("../../src/shared/content/Upgrades")

export type Use = {
	-- What it is called in a report, such as "recipe boost_starsteel".
	key: string,
	group: string,
	-- How many times the player did it.
	count: number,
	-- Why no simulated player does it, and whether that matters to the pacing.
	why: string?,
}

-- Things a player can do that no content table lists.
local OTHERS: { [string]: { string } } = {
	["building tools"] = {
		"rebuild a floor after a Recore",
		"move a building",
		"pause a machine",
		"clear a belt",
		"undo",
		"change a building's settings",
	},
	["Shop"] = { "several levels in one visit" },
	["with others"] = { "friends in the server", "help with a neighbour's Hyper Vein", "meteors on a public ledge" },
	["away"] = { "Offline Vault pay" },
}

-- Why nothing in a plan uses something. Each says what it would change, so that a wrong one is easy to see.
local WHY: { [string]: string } = {
	["move a building"] = "The plans put everything where it stays. A new player who moves things takes longer",
	["pause a machine"] = "Only drains a line that backed up, and the check fails if a plan's line jams",
	["clear a belt"] = "The same as pausing: no plan's line needs draining",
	["undo"] = "The plans make no mistakes to undo",
	["change a building's settings"] = "The plans set a filter or a channel as they place it",
	["friends in the server"] = "+10% cash and luck each: with friends every layer is a little faster than the check says",
	["help with a neighbour's Hyper Vein"] = "One player at a time is simulated. Helps the neighbour, and pays a little ore",
	["meteors on a public ledge"] = "As much ore as the two on the player's own floor, but the walk costs most of the time",
	["Offline Vault pay"] = "The check plays one visit from start to end. Time away only makes a layer faster",
	["fuel bolt_crystal"] = "The Generators' own Crafter makes all the Magma Cells they burn, for the same boost",
	["sorter filter any_variant"] = "Only for show: rare finds sell for the same wherever they reach a seller",
	["upgrade core_boost to the top"] = "It has more levels than one game's cash buys, so that there is always one on sale",
	["upgrade pickaxe_power to the top"] = "$30M for 36 ore a hit in place of 32, when a hit is worth less than a second's sales",
	["upgrade offline_vault to the top"] = "Its last level costs more Sparks than one game gives, and only counts while away",
	["variant voidheart"] = "One comes every 17 hours or so, so it's luck whether a game has one",
	["item gem_secret"] = "One Geode in 10,000 holds one, so it's luck whether a game has one",
}

local Uses = { WHY = WHY }

-- Every one there is, none of them used yet.
function Uses.new(): { [string]: Use }
	local uses: { [string]: Use } = {}
	local function add(group: string, key: string)
		if uses[key] == nil then
			local why = WHY[key]
			uses[key] = { key = key, group = group, count = 0, why = why }
		end
	end
	for _, def in Content.buildings do
		for level = 1, #def.tiers do
			-- Belt Speed sets the Level of everything that goes with belts, and has a line of its own.
			if level == 1 or (def.id ~= "belt" and def.tiersWith == nil) then
				add("buildings", Uses.building(def.id, level))
			end
		end
		if def.kind == "sorter" then
			add("buildings", "sorter filter an item")
			add("buildings", "sorter filter any_variant")
		elseif def.kind == "lift" then
			add("buildings", "lift down")
			add("buildings", "lift up")
		end
	end
	for _, recipe in Content.recipes do
		add("recipes", `recipe {recipe.id}`)
	end
	for item in Content.tuning.fuels do
		add("recipes", `fuel {item}`)
	end
	for _, item in Content.items do
		add("items sold", `item {item.id}`)
	end
	for _, variant in Content.variants do
		if variant.meanSeconds then
			add("rare finds", `variant {variant.id}`)
		end
	end
	for id in Tracks do
		add("upgrades", `upgrade {id}`)
		add("upgrades", `upgrade {id} to the top`)
	end
	for _, kind in Events.server.kinds do
		add("events", `event {kind.id}`)
	end
	add("events", "miniMeteor")
	add("events", "rush quest")
	for tool: string in HandTools :: { [string]: any } do
		add("by hand", tool)
	end
	for _, list in Quests do
		for _, quest in list do
			add("quests", `goal {quest.goal.kind}`)
			for _, unlock in quest.unlocks do
				add("quests", `unlock {unlock.kind}`)
			end
		end
	end
	for group, keys in OTHERS do
		for _, key in keys do
			add(group, key)
		end
	end
	return uses
end

-- What a building at a Level is called here.
function Uses.building(id: string, level: number): string
	return if level > 1 then `{id} Level {level}` else id
end

-- As a list, in an order that is always the same.
function Uses.list(uses: { [string]: Use }): { Use }
	local list: { Use } = {}
	for _, use in uses do
		table.insert(list, use)
	end
	table.sort(list, function(a, b)
		return if a.group == b.group then a.key < b.key else a.group < b.group
	end)
	return list
end

return Uses
