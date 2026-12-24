--!strict
-- What a save can hold that a server without it would drop or lower: see "An older server" in
-- docs/design/runtime-architecture.md. tests/unit/save/SavedContent.spec.luau fails when the game has more than is
-- listed here, as SaveShape.VERSION has to go up with it.
--   Left out on purpose: finds in the Codex, which are kept even when their item isn't known, and notes and tips, which
--   are only said once more.

local Content = require("../src/shared/content/Content")
local Grid = require("../src/shared/sim/Grid")
local Settings = require("../src/shared/rules/Settings")
local StarBeacon = require("../src/shared/content/StarBeacon")
local Volumes = require("../src/shared/rules/Volumes")

-- By kind, then by name: how high it goes, or 1 for something that is only there or not.
export type Holds = { [string]: { [string]: number } }

export type Recorded = { version: number, holds: Holds }

local SavedContent = {}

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
		["number of"] = {
			["cells along a floor"] = 24,
			floors = 6,
			["Cargo Tube channels"] = 8,
			["Star Beacon tiers"] = 7,
			["volume steps"] = 10,
			["Visual FX levels"] = 3,
		},
	},
} :: Recorded

-- What a save can hold today.
function SavedContent.now(): Holds
	local building, upgrade, item, quests = {}, {}, {}, {}
	for _, def in Content.buildings do
		building[def.id] = #def.tiers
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
	return {
		building = building,
		upgrade = upgrade,
		item = item,
		["quests of layer"] = quests,
		["number of"] = {
			["cells along a floor"] = Grid.SIZE,
			floors = #Content.floors,
			["Cargo Tube channels"] = Settings.CHANNELS,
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
