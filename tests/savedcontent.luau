--!strict
-- What a save can hold that a server without it would drop or lower: see "An older server" in
-- docs/design/runtime-architecture.md. tests/unit/save/SavedContent.spec.luau fails when the game has more than is
-- listed here, as SaveShape.VERSION has to go up with it.
--   Left out on purpose: finds in the Codex, which are kept even when their item isn't known, and notes and tips, which
--   are only said once more.

local Content = require("../src/shared/content/Content")
local Grid = require("../src/shared/sim/Grid")
local Remembered = require("../src/shared/rules/Remembered")
local Settings = require("../src/shared/rules/Settings")
local StarBeacon = require("../src/shared/content/StarBeacon")
local Volumes = require("../src/shared/rules/Volumes")

-- By kind, then by name: how high it goes, or 1 for something that is only there or not.
export type Holds = { [string]: { [string]: number } }

export type Recorded = { version: number, holds: Holds }

-- How far to look for what a building can be set to.
local MOST_SETTING = 100

local SavedContent = {}

-- For things that are only there or not.
local function each(names: { string }): { [string]: number }
	local entries: { [string]: number } = {}
	for _, name in names do
		entries[name] = 1
	end
	return entries
end

-- What the current version of a save can hold. What has left the game may stay.
SavedContent.RECORDED = {
	version = 2,
	holds = {
		-- The top Level of each.
		building = {
			assembler = 3,
			belt = 3,
			bridge = 3,
			cash_portal = 1,
			cracker = 3,
			drill = 3,
			forge = 3,
			generator = 3,
			lift = 3,
			sorter = 3,
			splitter = 3,
			tube_in = 3,
			tube_out = 3,
		},
		-- The top level of each.
		upgrade = { belt_speed = 3, bigger_bag = 8, core_boost = 251, offline_vault = 5, pickaxe_power = 8 },
		-- What a Sorter can be set to.
		item = {
			bolt_crystal = 1,
			ember_ingot = 1,
			ember_ore = 1,
			gem_common = 1,
			gem_epic = 1,
			gem_legendary = 1,
			gem_mythic = 1,
			gem_rare = 1,
			gem_secret = 1,
			gem_uncommon = 1,
			geode = 1,
			glow_lantern = 1,
			glowglass = 1,
			heat_engine = 1,
			magma_cell = 1,
			pocket_star = 1,
			prism_lens = 1,
			prism_ore = 1,
			sporeglass_ore = 1,
			stardust = 1,
			starsteel = 1,
			storm_battery = 1,
			sun_prism = 1,
			sunstone_bar = 1,
			sunstone_ore = 1,
			volt_coil = 1,
			voltite_ore = 1,
		},
		-- How many quests each layer has. A layer's place in them is saved.
		["quests of layer"] = { ["1"] = 9, ["2"] = 7, ["3"] = 8, ["4"] = 8, ["5"] = 9, ["6"] = 10 },
		-- The highest thing each can be set to. A Sorter's are the items above.
		["setting of"] = {
			assembler = 0,
			belt = 0,
			bridge = 0,
			cash_portal = 0,
			cracker = 0,
			drill = 0,
			forge = 0,
			generator = 0,
			lift = 1,
			splitter = 0,
			tube_in = 8,
			tube_out = 8,
		},
		-- With smaller machines, or ore somewhere new, a factory can have buildings where they didn't fit before.
		["size of"] = each({
			"assembler 3 by 3",
			"belt 1 by 1",
			"bridge 1 by 1",
			"cash_portal 2 by 2",
			"cracker 2 by 2",
			"drill 2 by 2",
			"forge 2 by 2",
			"generator 2 by 2",
			"lift 1 by 1",
			"sorter 1 by 1",
			"splitter 1 by 1",
			"tube_in 1 by 1",
			"tube_out 1 by 1",
		}),
		["ore on floor"] = each({
			"1 at 1,3",
			"1 at 3,10",
			"1 at 6,16",
			"1 at 11,17",
			"1 at 12,4",
			"1 at 16,16",
			"1 at 19,7",
			"1 at 21,3",
			"2 at 0,13",
			"2 at 2,7",
			"2 at 5,11",
			"2 at 6,3",
			"2 at 8,12",
			"2 at 10,1",
			"2 at 13,5",
			"2 at 16,1",
			"2 at 16,8",
			"2 at 19,4",
			"2 at 21,10",
			"3 at 0,2",
			"3 at 1,10",
			"3 at 1,17",
			"3 at 4,5",
			"3 at 4,13",
			"3 at 9,1",
			"3 at 11,14",
			"3 at 17,4",
			"3 at 18,12",
			"3 at 20,1",
			"3 at 21,10",
			"3 at 21,17",
			"4 at 0,8",
			"4 at 0,14",
			"4 at 2,5",
			"4 at 3,12",
			"4 at 7,6",
			"4 at 11,11",
			"4 at 12,7",
			"4 at 16,6",
			"4 at 19,14",
			"4 at 21,5",
			"4 at 21,12",
			"4 at 21,16",
			"5 at 0,6",
			"5 at 2,15",
			"5 at 3,10",
			"5 at 6,4",
			"5 at 9,1",
			"5 at 11,7",
			"5 at 11,13",
			"5 at 13,1",
			"5 at 16,4",
			"5 at 19,10",
			"5 at 20,15",
			"5 at 22,6",
			"6 at 0,2",
			"6 at 1,17",
			"6 at 2,6",
			"6 at 3,11",
			"6 at 6,1",
			"6 at 8,5",
			"6 at 13,9",
			"6 at 16,1",
			"6 at 19,1",
			"6 at 19,12",
			"6 at 21,7",
			"6 at 22,18",
		}),
		-- Cells that nothing of the floor's own is in the way of.
		["open cells on floor"] = { ["1"] = 572, ["2"] = 572, ["3"] = 572, ["4"] = 572, ["5"] = 572, ["6"] = 572 },
		["number of"] = {
			["buildings on a floor"] = 500,
			["cells along a floor"] = 24,
			floors = 6,
			["slots on the Build bar"] = 16,
			["Star Beacon tiers"] = 7,
			["volume steps"] = 10,
			["Visual FX levels"] = 3,
		},
	},
} :: Recorded

-- What a save can hold today.
function SavedContent.now(): Holds
	local building, upgrade, item, quests = {}, {}, {}, {}
	local settings, sizes, ore, open = {}, {}, {}, {}
	for _, def in Content.buildings do
		building[def.id] = #def.tiers
		sizes[`{def.id} {def.width} by {def.depth}`] = 1
		if def.kind ~= "sorter" then
			settings[def.id] = 0
			for config = 1, MOST_SETTING do
				if Settings.isValid(def.id, config) then
					settings[def.id] = config
				end
			end
		end
	end
	for id, track in Content.upgrades :: any do
		upgrade[id] = #track
	end
	for _, def in Content.items do
		item[def.id] = 1
	end
	for layer, list in Content.quests do
		quests[tostring(layer)] = #list
	end
	for floor, def in Content.floors do
		for _, node in def.nodes do
			ore[`{floor} at {node.x},{node.z}`] = 1
		end
		local blocked: { [number]: boolean } = {}
		local count = Grid.CELLS
		for _, rect in def.blocked do
			for x = rect.x, rect.x + rect.width - 1 do
				for z = rect.z, rect.z + rect.depth - 1 do
					if not blocked[Grid.cell(x, z)] then
						blocked[Grid.cell(x, z)] = true
						count -= 1
					end
				end
			end
		end
		open[tostring(floor)] = count
	end
	return {
		building = building,
		upgrade = upgrade,
		item = item,
		["quests of layer"] = quests,
		["setting of"] = settings,
		["size of"] = sizes,
		["ore on floor"] = ore,
		["open cells on floor"] = open,
		["number of"] = {
			["buildings on a floor"] = Content.tuning.buildingsPerFloor,
			["cells along a floor"] = Grid.SIZE,
			floors = #Content.floors,
			["slots on the Build bar"] = Remembered.MOST_SLOTS,
			["Star Beacon tiers"] = #StarBeacon,
			["volume steps"] = Volumes.STEPS,
			["Visual FX levels"] = Volumes.FX_LEVELS,
		},
	} :: Holds
end

-- What `now` has and `recorded` hasn't, in words.
local function added(recorded: Holds, now: Holds): { string }
	local list: { string } = {}
	for kind, entries in now do
		for name, most in entries do
			local before = recorded[kind] and recorded[kind][name]
			if before == nil then
				table.insert(list, `{kind} {name} (new, {most})`)
			elseif most > before then
				table.insert(list, `{kind} {name} ({before} to {most})`)
			end
		end
	end
	table.sort(list)
	return list
end

-- What has to be done before `now` can be released with saves of this version, or nil when nothing has.
function SavedContent.complaint(recorded: Recorded, version: number, now: Holds): string?
	local new = added(recorded.holds, now)
	if recorded.version ~= version then
		local missing = if #new > 0 then ` It also needs these added: {table.concat(new, ", ")}.` else ""
		return `SaveShape.VERSION is {version}, but RECORDED in tests/savedcontent.luau is for version {recorded.version}. `
			.. `Set its version to {version}.{missing}`
	elseif #new == 0 then
		return nil
	end
	return table.concat({
		"A save can now hold something that servers from before this change would drop or lower:",
		`    {table.concat(new, "\n    ")}`,
		"Make those servers turn the save away instead:",
		`  1. In src/server/save/SaveShape.luau, raise VERSION from {version} to {version + 1}.`,
		`  2. There too, add a step at the end of MIGRATIONS, from version {version} to {version + 1}. It can be an empty function.`,
		`  3. In tests/savedcontent.luau, set RECORDED's version to {version + 1} and add what is listed above to it.`,
		"If VERSION has already gone up since the last release, only add it to RECORDED: one step covers a whole release.",
	}, "\n")
end

return SavedContent
