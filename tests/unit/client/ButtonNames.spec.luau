--!strict
--# selene: allow(mixed_table)
-- Every key and button that a line of the guide, a tip or a keycap names is looked up here in the way the game is being
-- played at that moment, and has to do what the line says: with a keyboard, a gamepad and by touch, in build mode and
-- out of it, with a screen open and with a gamepad's selection on the HUD. The guide's steps are all of those that
-- Steps and Leads can ask for on any layer, not a list kept by hand, and those that Stalled makes of a fix of each kind.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Leads = require("../../../src/client/guide/Leads")
local Quests = require("../../../src/shared/content/Quests")
local Steps = require("../../../src/client/guide/Steps")
local Strings = require("../../../src/shared/content/Strings")
local harness = require("../../harness")
local place = require("../../place")
local stringscan = require("../../stringscan")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local Actions = place.load("src/client/input/Actions")
local Stalled = place.load("src/client/guide/Stalled")
local Key = (roblox :: any).Enum.KeyCode

local MODES = { "mouse", "gamepad", "touch" }

-- The ways the game can stand that change what a key does. `selected` is a gamepad's selection on the HUD.
type Stand =
	{ name: string, building: boolean, screen: string?, selected: boolean, opening: boolean?, finale: boolean? }
local STANDS: { Stand } = {
	{ name = "playing", building = false, screen = nil, selected = false },
	{ name = "building", building = true, screen = nil, selected = false },
	{ name = "playing, on the HUD", building = false, screen = nil, selected = true },
	{ name = "building, on the HUD", building = true, screen = nil, selected = true },
	{ name = "the Shop", building = false, screen = "shop", selected = false },
	{ name = "the build menu", building = true, screen = "build", selected = false },
	{ name = "the title", building = false, screen = nil, selected = false, opening = true },
	{ name = "the finale", building = false, screen = nil, selected = false, finale = true },
}

local function stateOf(stand: Stand): any
	return {
		opening = stand.opening == true,
		screen = stand.screen ~= nil,
		focus = stand.selected and stand.screen == nil,
		building = stand.building,
		finale = stand.finale == true,
		parts = stand.screen == "build",
	}
end

-- What the code that listens to an action does when it hears it, in the words of what the player gets, or nil when it
-- does nothing. Written out here from BuildMode, Inspect, Pickaxe and Input, and not taken from Actions, so that the two
-- are checked against each other.
local function deedOf(action: string, stand: Stand): string?
	local isPlaying = not stand.building and stand.screen == nil
	if action == "ToggleBuild" then
		return if stand.building then "close Build" elseif stand.screen == nil then "open Build" else nil
	elseif string.find(action, "^Slot") then
		return if stand.screen == nil or stand.screen == "build" then `pick {action}` else nil
	elseif action == "OpenMenu" then
		return if stand.screen == nil and not stand.selected then "select the HUD" else "go back"
	elseif action == "OpenSettings" then
		return if stand.screen == nil then "Settings" else nil
	elseif action == "OpenCodex" then
		return "Collection"
	elseif action == "Mine" then
		return if isPlaying then "mine" else nil
	elseif action == "PauseHere" then
		return if isPlaying then "pause" else nil
	elseif string.find(action, "Here$") then
		return if isPlaying then string.lower((string.gsub(action, "Here$", ""))) else nil
	end
	return string.lower(action)
end

-- What pressing a key does as things stand.
local function pressing(binding: any, stand: Stand): string?
	local fired = Actions.resolve(stateOf(stand), binding.key, binding.modifier)
	return if fired[1] then deedOf(fired[1], stand) else nil
end

-- The game's own Store, Hints and Guide, with nothing built.
local function game(): any
	local ui = uikit.new({
		["src/client/build/Orders.luau"] = {},
		["src/client/build/Aim.luau"] = {},
		["src/client/build/Feeds.luau"] = {},
		["src/client/build/BuildMode.luau"] = {},
		["src/client/factory/Machines.luau"] = {},
		["src/client/factory/FactoryView.luau"] = { sold = { Connect = function() end } },
		["src/client/factory/FloorProps.luau"] = {},
		["src/client/guide/Pointer.luau"] = {},
		["src/client/play/Cues.luau"] = {},
		["src/client/play/Reveals.luau"] = {},
		["src/client/play/Veins.luau"] = {},
		["src/client/ui/hud/EventChip.luau"] = {
			goesHome = function()
				return true
			end,
		},
	})
	ui.services.UserInputService.GetStringForKeyCode = function(_, key: any): string
		return key.Name
	end
	ui.services.UserInputService.GetImageForKeyCode = function(_, key: any): string
		return key.Name
	end
	local Store = ui.load("src/client/state/Store")
	local bar = {}
	for index, id in { "drill", "belt", "forge", "splitter", "bridge", "cracker", "sorter" } do
		bar[index] = { buildingId = id, cost = 0, unlocked = true }
	end
	Store.hotbar(bar)
	return {
		ui = ui,
		Store = Store,
		Viewport = ui.load("src/client/ui/Viewport"),
		Hints = ui.load("src/client/input/Hints"),
		say = ui.load("src/client/guide/Guide").say,
	}
end

-- The whole HUD, for whether a button that the guide points at is there to press.
local function newHud(compact: boolean, mode: string): any
	local none = function() end
	local ui = uikit.new({
		["src/shared/Assets.luau"] = {
			has = function()
				return false
			end,
		},
		["src/client/factory/Pieces.luau"] = {},
		["src/client/factory/FactoryView.luau"] = {},
		["src/client/build/BuildMode.luau"] = { configure = none, rebuild = none },
		["src/client/guide/Guide.luau"] = { track = none },
		["src/client/juice/LookAt.luau"] = { skip = none },
		["src/client/play/StuckLine.luau"] = { show = none },
		["src/client/ui/WorldLabels.luau"] = { setKeepOut = none },
	})
	local Vector2 = (roblox :: any).Vector2
	local Store, Viewport = ui.load("src/client/state/Store"), ui.load("src/client/ui/Viewport")
	local GuidePoint = ui.load("src/client/ui/GuidePoint")
	local Travel = ui.load("src/client/play/Travel")
	local isAway = false
	Travel.isAway = function()
		return isAway
	end
	Viewport.compact(compact)
	Viewport.size(if compact then Vector2.new(741, 416) else Vector2.new(1528, 720))
	Store.setInputMode(mode)
	if mode == "touch" then
		Viewport.jumpButton({ left = Viewport.size().X - 101, top = Viewport.size().Y - 106, width = 78, height = 78 })
	end
	local gui = ui.newInstance("ScreenGui", true)
	ui.load("Packages/Vide").mount(function()
		return { ui.load("src/client/ui/hud/Hud")() }
	end, gui)
	Store.setLoaded()
	Store.setEvent({ kind = "overdrive", secondsLeft = 599 })
	local bar = {}
	for index, id in { "drill", "belt", "forge", "splitter", "bridge", "cracker", "sorter" } do
		bar[index] = { buildingId = id, cost = 0, unlocked = true }
	end
	Store.hotbar(bar)
	Store.rebuild({ floor = 1, price = 5, changes = 1, left = 0 })
	local hud = {}
	local known: { [string]: boolean } = {}
	-- Whether the one the guide says to press, or on a phone the one that opens the panel it is in, can be seen.
	function hud.has(anchor: string, building: boolean, part: string?): boolean
		local key = `{anchor} {building} {part ~= nil}`
		if known[key] == nil then
			-- Home is only there for someone who is away.
			isAway = anchor == "eventGo"
			Store.setEvent({ kind = "overdrive", secondsLeft = if isAway then 598 else 599 })
			Store.buildActive(building)
			Store.buildPart(part)
			Store.guideAnchor(anchor)
			ui.run(1)
			local at = GuidePoint.button()
			local seen = at ~= nil
			while at and at ~= gui do
				seen = seen and at.Visible ~= false
				at = at.Parent
			end
			known[key] = seen
		end
		return known[key]
	end
	return hud
end

local function put(made: any, mode: string, stand: Stand, part: string?)
	local Store = made.Store
	Store.inputMode(mode)
	Store.cinematic(if stand.opening then { layer = 1, stage = "title" } else nil)
	Store.finale(if stand.finale then { tier = 1, lit = false } else nil)
	Store.screen(stand.screen)
	Store.hudSelected(stand.selected)
	Store.buildActive(stand.building)
	Store.buildPart(part)
end

-- Every step that can be asked for ------------------------------------------------------------------------------------

local VALUES: { [string]: { any } } = {
	left = { 5, 0 },
	bag = { 0, 10 },
	bagSize = { 10 },
	cash = { 0, 1_000_000 },
	drillPrice = { 10, "none" },
	forgePrice = { 100 },
	upgradePrice = { 100, "none" },
	forgeSpot = { "belt", "drill", "none" },
	isHome = { true, true, true, false },
	standing = { 1, 2, "none" },
	isBuilding = { false, true },
	part = { "none", "none", "drill", "belt", "forge", "assembler", "lift", "generator", "cracker" },
	drills = { 0, 1 },
	forges = { 0, 1 },
	ore = { "none", "broken", "clash", "paused", "whole" },
	bars = { "none", "broken", "clash", "paused", "whole" },
	raw = { true, false },
	fed = { true, false },
	joined = { true, false },
	feedable = { true, false },
	loose = { 0, 1 },
	idle = { 0, 30 },
	joinable = { true, false },
	paused = { "forge" },
	clash = { "forge" },
	drillTurn = { "none", "none", "drill" },
	forgeTurn = { "none", "none", "forge" },
	lower = { 0, 1 },
	partFloor = { 1, 3 },
	crafters = { 0, 1 },
	lifts = { 0, 1 },
	generators = { 0, 1 },
	itemFloor = { 1, 2 },
	progress = { 0 },
	-- For Leads.
	hasGeodes = { true, true, false },
	geodeLayer = { 2 },
	crackerOpen = { true, false },
	crackers = { 0, 1 },
	geodeDrills = { 0, 1 },
	line = { "none", "broken", "cracked", "whole" },
	crackerPrice = { 100, "none" },
	crackerSpot = { true, false },
	crackerPath = { true, false },
	gems = { 0, 8 },
	bagFull = { false },
	cracked = { false, true },
}

-- Lines that aren't a step of a quest's: where each one is from.
local ELSEWHERE: { [string]: string } = {
	track_broken = "a press on the quest card",
	first_shiny = "a notice, said once",
	first_vein = "a notice, said once",
	geodes_whole = "a notice, said once",
}
-- Lines that go round a step's own words, or stand in for them. Pick chooses these.
local ROUND = {
	"pick_step",
	"pick_step_building",
	"pick_step_more",
	"place_step",
	"place_step_belt",
	"press_step",
	"go_floor_building",
	"resume_part_building",
	"turn_part_tool",
	"turn_part_aim",
	"turn_part_carry",
	"clear_belt_build",
	"clear_belt_aim",
	"rebuild_layer_building",
}

local GOALS: { any } = {
	{ kind = "sell", item = "sunstone_ore", count = 5 },
	{ kind = "sell", item = "sunstone_ore", count = 5, by = "belt" },
	{ kind = "have", id = "drill", count = 4 },
	{ kind = "have", id = "forge", count = 2, tier = 2 },
	{ kind = "have", id = "generator", count = 2, tier = 2 },
}

-- A fix of each kind that Mend has for a line that has stopped: `spot`, `path` or `building` is where.
local SPOT = { x = 5, z = 5, width = 2, depth = 2 }
local WAY = { { x = 5, z = 5 }, { x = 5, z = 6 } }
local function standing(part: string): any
	return { id = 1, typeId = part, floor = 1, x = 5, z = 5, rot = 0, config = 0 }
end
local FIXES: { any } = {
	{ id = "place_drill", pick = "drill", part = "drill", item = "sunstone_ore", rocks = WAY },
	{ id = "place_drill", pick = "drill", part = "drill", item = "geode", rocks = WAY },
	{ id = "place_drill", pick = "drill", part = "drill", item = "glowspore", rocks = WAY },
	{ id = "place_machine", pick = "forge", part = "forge", item = "sun_bar", spot = SPOT, onBelt = true },
	{ id = "place_machine", pick = "forge", part = "forge", item = "sun_bar", spot = SPOT },
	{ id = "place_machine", pick = "forge", part = "forge", item = "glowglass" },
	{ id = "place_machine", pick = "cracker", part = "cracker", item = "gem_common", spot = SPOT, onBelt = true },
	{ id = "place_machine", pick = "cracker", part = "cracker", item = "gem_common", spot = SPOT },
	{ id = "place_machine", pick = "cracker", part = "cracker", item = "gem_common" },
	{ id = "place_machine", pick = "assembler", part = "assembler", item = "glow_lantern" },
	{ id = "place_lift", pick = "lift", part = "lift", item = "sun_bar", spot = SPOT, config = 0 },
	{ id = "place_lift", pick = "lift", part = "lift", item = "sun_bar", spot = SPOT, config = 1 },
	{ id = "place_here", pick = "splitter", part = "splitter", item = "sun_bar", spot = SPOT },
	{ id = "place_here", pick = "tube_out", part = "tube_out", item = "sun_bar", spot = SPOT },
	{ id = "draw_belt", pick = "belt", part = "drill", item = "sunstone_ore", path = WAY },
	{ id = "join_forge", pick = "belt", part = "forge", item = "sun_bar", path = WAY },
	{ id = "join_part", pick = "belt", part = "assembler", item = "glow_lantern", path = WAY },
	{ id = "gem_join", pick = "belt", part = "cracker", item = "gem_common", path = WAY },
	{ id = "feed_forge", pick = "belt", part = "forge", item = "sunstone_ore", path = WAY },
	{ id = "geode_line", pick = "belt", part = "cracker", item = "geode", path = WAY },
	{ id = "feed_part", pick = "belt", part = "assembler", item = "sun_bar", path = WAY },
	{ id = "feed_part", part = "assembler", item = "sun_bar", building = standing("assembler") },
	{ id = "set_sorter", part = "sorter", item = "sun_bar", building = standing("sorter"), config = 3 },
	{ id = "set_tube", part = "tube_out", building = standing("tube_out"), config = 2 },
	{ id = "turn_part", part = "drill", building = standing("drill") },
	{ id = "clash_part", part = "belt", building = standing("belt") },
	{ id = "stuck_part", part = "cracker", item = "glowspore", building = standing("cracker") },
	{ id = "resume_part", part = "forge", building = standing("forge") },
	{ id = "clear_belt", part = "belt", building = standing("belt") },
}

type Case = { step: any, building: boolean, part: string? }

-- The different steps there are, each with the part that was in hand for it.
local function everyStep(): { Case }
	local names: { [string]: boolean } = {}
	for _, layer in Quests :: any do
		for _, quest in layer do
			for _, name in quest.steps or {} do
				names[name] = true
			end
		end
	end
	local order = {}
	for name in names do
		table.insert(order, name)
	end
	table.sort(order)
	expect(#order > 5).toBe(true)

	-- The same draws every time.
	local seed = 7
	local function draw(count: number): number
		seed = (seed * 1_103_515_245 + 12_345) % 2_147_483_648
		return seed // 65_536 % count + 1
	end
	local fields = {}
	for field in VALUES do
		table.insert(fields, field)
	end
	table.sort(fields)

	local cases: { Case } = {}
	local seen: { [string]: boolean } = {}
	local function add(step: any, state: any)
		if step == nil then
			return
		end
		local key = `{step.id} {step.pick} {step.place} {step.part} {step.anchor} {state.isBuilding} {state.part}`
		if not seen[key] then
			seen[key] = true
			table.insert(cases, { step = step, building = state.isBuilding, part = state.part })
		end
	end
	for _ = 1, 6_000 do
		local state: any = {}
		for _, field in fields do
			local from = VALUES[field]
			local value = from[draw(#from)]
			state[field] = if value == "none"
					and field ~= "ore"
					and field ~= "bars"
					and field ~= "line"
				then nil
				else value
		end
		-- There is a part in hand only in build mode.
		if not state.isBuilding then
			state.part = nil
		end
		state.goal = GOALS[draw(#GOALS)]
		local _, step = Steps.current({ order[draw(#order)] }, state)
		add(step, state)
		add(Leads.gem(state, state.part), state)
	end
	for _, one in FIXES do
		local fix = table.clone(one)
		fix.floor = 1
		for _, isBuilding in { false, true } do
			local hands: { string } = if isBuilding then { "none", "forge", "belt", fix.pick or "none" } else { "none" }
			for _, part in hands do
				for _, floor in { 0, 1, 2 } do
					for _, earns in { false, true } do
						for _, cash in { 0, 1_000_000 } do
							local state = {
								goal = GOALS[2],
								left = 5,
								bag = 0,
								bagSize = 10,
								isBuilding = isBuilding,
								price = if fix.pick then 100 else nil,
								cash = cash,
								part = if part == "none" then nil else part,
								standing = if floor == 0 then nil else floor,
								earns = earns,
							}
							add(Stalled.step(fix, state), state)
						end
					end
				end
			end
		end
	end
	for _, isBuilding in { false, true } do
		add(Steps.rebuild(), { isBuilding = isBuilding })
	end
	return cases
end

local CASES = everyStep()
local FILL = { item = "Sun Bar", inputs = "Sun Bars", layer = 2, hits = 5, times = 3, sold = 1, goal = 8, channel = 2 }

-- What a line of the guide says its button does, by the action it is filled in with. Those of the steps are in `meant`.
local function meant(case: Case, mode: string, compact: boolean): { string }
	local step = case.step
	if step.pick then
		-- One steps along the bar on a gamepad, or goes to More, or opens Build first.
		return if mode == "gamepad"
			then { "open Build", "nextslot", "select the HUD" }
			else { "pick Slot1", "pick Slot2", "pick Slot3", "pick Slot4", "pick Slot6", "pick Slot8" }
	elseif step.place then
		return { "place" }
	elseif step.id == "upgrade_part" then
		return { "upgrade" }
	elseif step.id == "resume_part" then
		return if case.building then { "close Build" } else { "pause" }
	elseif step.id == "turn_part" then
		return { "open Build", "move", "rotate" }
	elseif step.id == "leave_build" or step.id == "leave_build_geode" then
		return { "close Build" }
	elseif step.id == "rebuild_layer" then
		return if case.building then { "select the HUD" } else { "open Build" }
	elseif step.id == "clear_belt" then
		return { "open Build", "clear" }
	elseif step.id == "mine_ore" then
		return { "mine" }
	elseif step.anchor then
		-- On a phone the layer buttons aren't there in build mode.
		local isShut = compact and case.building and string.match(step.anchor, "^floor") ~= nil
		return { if isShut then "close Build" else "select the HUD" }
	end
	return {}
end

describe("the guide's steps", function()
	it("has every line in it that the guide can say", function()
		local said: { [string]: boolean } = {}
		for _, case in CASES do
			said[case.step.id] = true
		end
		local missing = {}
		for id in Strings.tutorial do
			if not said[id] and ELSEWHERE[id] == nil and not table.find(ROUND, id) then
				table.insert(missing, id)
			end
		end
		table.sort(missing)
		expect(table.concat(missing, ", ")).toBe("")
	end)

	it("names only a button that does what the line says, whatever the player uses and is doing", function()
		local made = game()
		local wrong: { [string]: boolean } = {}
		local named = 0
		local function check(case: Case, mode: string, compact: boolean)
			for _, stand in STANDS do
				-- What it asks for goes by whether they are building.
				if stand.building ~= case.building then
					continue
				end
				made.Viewport.compact(compact)
				put(made, mode, stand, case.part)
				local line = made.say(case.step, FILL)
				if not string.find(line.text, "{key}", 1, true) then
					continue
				end
				named += 1
				local where = `{case.step.id} "{line.text}" ({mode}, {stand.name}{if compact then ", small" else ""})`
				local binding = made.Hints.binding(line.action)
				if mode == "touch" then
					-- One of the round buttons, which are only there with a part in hand.
					if not (line.action == "Place" or line.action == "Rotate") or not made.Hints.isHolding() then
						wrong[where] = true
					end
				elseif binding == nil then
					wrong[`{where}: no button does it`] = true
				else
					local does = pressing(binding, stand)
					if not table.find(meant(case, mode, compact), does or "") then
						wrong[`{where}: {binding.key.Name} does {does}`] = true
					end
				end
			end
		end
		for _, case in CASES do
			for _, mode in MODES do
				check(case, mode, false)
				check(case, mode, true)
			end
		end
		local list = {}
		for one in wrong do
			table.insert(list, one)
		end
		table.sort(list)
		expect(table.concat(list, "\n")).toBe("")
		expect(named > 200).toBe(true)
	end)

	-- "Go to Layer 1 to make more" had nothing to point at in build mode on a phone, where the layer buttons aren't there.
	it(
		"points only at a button that is there, in build mode and out of it, on a computer, a tablet and a phone",
		function()
			local made = game()
			local missing: { [string]: boolean } = {}
			local pointed: { [string]: boolean } = {}
			for _, mode in MODES do
				for _, compact in { false, true } do
					made.Viewport.compact(compact)
					local hud = newHud(compact, mode)
					for _, case in CASES do
						put(made, mode, STANDS[if case.building then 2 else 1], case.part)
						local line, anchor = made.say(case.step, FILL)
						if anchor then
							pointed[anchor] = true
							if not hud.has(anchor, case.building, case.part) then
								missing[`"{line.text}" at {anchor} ({mode}, compact {compact}, building {case.building})`] =
									true
							end
						end
					end
				end
			end
			local list = {}
			for one in missing do
				table.insert(list, one)
			end
			table.sort(list)
			expect(table.concat(list, "\n")).toBe("")
			for _, name in
				{
					"build",
					"done",
					"slot1",
					"slot8",
					"rebuild",
					"eventGo",
					"floor1",
					"floor2",
					"tool_Move",
					"tool_Clear",
				}
			do
				expect(pointed[name]).toBe(true)
			end
		end
	)

	it("says Done and where to go in one line, where the layer buttons are away in build mode", function()
		local made = game()
		local step = { id = "go_floor", anchor = "floor1" }
		local function said(mode: string, compact: boolean, building: boolean): (string, string?)
			made.Viewport.compact(compact)
			put(made, mode, STANDS[if building then 2 else 1], nil)
			local line, anchor = made.say(step, { layer = 1 })
			return line.text, anchor
		end
		local text, anchor = said("touch", true, true)
		expect(text).toBe("Go to Layer 1: tap Done")
		expect(anchor).toBe("build")
		-- A tablet's layer buttons are away then too.
		expect(select(2, said("touch", false, true))).toBe("build")
		expect(select(2, said("mouse", true, true))).toBe("done")
		for _, compact in { false, true } do
			text, anchor = said("touch", compact, false)
			expect(text).toBe("Go to Layer 1 to make more")
			expect(anchor).toBe("floor1")
		end
		-- On a computer they are there all along.
		text, anchor = said("mouse", false, true)
		expect(text).toBe("Go to Layer 1 to make more")
		expect(anchor).toBe("floor1")
	end)

	it("says how to put a part down on every step that asks for one, on every layer, once it is in hand", function()
		local made = game()
		local building = STANDS[2]
		local placed: { [string]: boolean } = {}
		for _, case in CASES do
			if case.step.place == nil then
				continue
			end
			-- The same with the part in hand: then there is nothing to pick.
			local step = table.clone(case.step)
			step.pick = nil
			placed[step.id] = true
			put(made, "gamepad", building, step.place)
			local line = made.say(step, FILL)
			expect(string.find(line.text, "{key}", 1, true) ~= nil).toBe(true)
			expect(made.Hints.binding(line.action).key.Name).toBe("ButtonR2")
			put(made, "touch", building, step.place)
			line = made.say(step, FILL)
			if step.place == "belt" then
				expect(string.find(string.lower(line.text), "drag", 1, true) ~= nil).toBe(true)
			else
				expect(string.find(line.text, "{key}", 1, true) ~= nil).toBe(true)
				expect(line.action).toBe("Place")
			end
		end
		-- By their words: a step that says to put something down is one of them.
		local left = {}
		for id, line in Strings.tutorial :: any do
			local first = string.match(line.prompt, "^%a+")
			local isOne = (first == "Place" or first == "Put" or first == "Drag" or first == "Belt")
				and string.sub(line.prompt, 1, 10) ~= "Belt full?"
			if isOne and not placed[id] then
				table.insert(left, id)
			end
		end
		table.sort(left)
		expect(table.concat(left, ", ")).toBe("")
	end)

	-- The card of the part in hand says "Do this now" by this. It did on layer 1 only.
	it("says which part it asks for on every layer, to pick and in hand, and none on any other step", function()
		local made = game()
		local wrong = {}
		local asks: { [string]: boolean } = {}
		for _, case in CASES do
			for _, inHand in { false, true } do
				local step = table.clone(case.step)
				if inHand then
					step.pick = nil
				end
				put(made, "mouse", STANDS[2], if inHand then step.place else nil)
				local line = made.say(step, FILL)
				if line.part ~= (case.step.pick or step.place) then
					table.insert(wrong, `{step.id}: {line.part}, not {step.place}`)
				end
				asks[step.id] = asks[step.id] or line.part ~= nil
			end
		end
		expect(table.concat(wrong, ", ")).toBe("")
		for _, id in { "place_drill", "gem_drill", "gem_cracker", "gem_join", "place_crafter", "place_generator" } do
			expect(asks[id]).toBe(true)
		end
		-- With a Forge in hand, a step to upgrade one isn't for the one in hand.
		expect(asks.upgrade_part).toBe(false)
	end)

	-- It said "Belt the Belt to the Core Drill" until the Belt was in hand.
	it("names the machine that a Belt is for, with the Belt still to pick and in hand", function()
		local made = game()
		for _, mode in MODES do
			for _, pick in { "belt", "none" } do
				put(made, mode, STANDS[2], if pick == "none" then "belt" else nil)
				local function said(id: string): string
					local step =
						{ id = id, part = "assembler", place = "belt", pick = if pick == "belt" then pick else nil }
					return made.say(step, FILL).text
				end
				expect((string.find(said("join_part"), "Belt the Crafter to the Core Drill", 1, true))).toBe(1)
				expect((string.find(said("feed_part"), "Belt Sun Bar into the Crafter", 1, true))).toBe(1)
			end
		end
	end)

	it("says how to get to a button on the HUD with a gamepad, until the selection is there", function()
		local made = game()
		local count = 0
		for _, case in CASES do
			local anchor = case.step.anchor
			if anchor == nil or not (anchor == Steps.HOME or string.find(anchor, "^floor")) then
				continue
			end
			count += 1
			put(made, "gamepad", STANDS[1])
			local line, at = made.say(case.step, FILL)
			expect(string.sub(line.text, -6)).toBe(" {key}")
			expect(made.Hints.binding(line.action).key.Name).toBe("ButtonSelect")
			expect(at).toBe(if anchor == Steps.HOME then "eventGo" else anchor)
			put(made, "gamepad", STANDS[3])
			expect((string.find((made.say(case.step, FILL)).text, "{key}", 1, true))).toBe(nil)
		end
		expect(count > 3).toBe(true)
	end)

	it("says to tap what to upgrade by touch", function()
		local made = game()
		put(made, "touch", STANDS[1])
		local line = made.say({ id = "upgrade_part", part = "forge" }, {})
		expect(line.text).toBe("Upgrade a Forge: tap it")
		-- For a press on something else, and it isn't a part to put down.
		expect(line.upgrade).toBe("forge")
		expect(line.part).toBe(nil)
	end)

	it("is no longer with its button than with the part still to pick", function()
		local made = game()
		for _, case in CASES do
			if case.step.place == nil then
				continue
			end
			local step = table.clone(case.step)
			step.pick = nil
			for _, mode in { "touch", "gamepad" } do
				put(made, mode, STANDS[2], step.place)
				local now = #made.say(step, FILL).text
				local before: any = table.clone(step)
				before.pick = before.place
				put(made, "touch", STANDS[2])
				expect(now <= math.max(#made.say(before, FILL).text, 45)).toBe(true)
			end
		end
	end)

	it("names the d-pad's right for an upgrade outside Build, and Y in it", function()
		local made = game()
		local step = { id = "upgrade_part", part = "forge" }
		put(made, "gamepad", STANDS[1])
		local line = made.say(step, {})
		expect(line.text).toBe("Upgrade a Forge {key}")
		expect(made.Hints.binding(line.action).key.Name).toBe("DPadRight")
		put(made, "gamepad", STANDS[2])
		expect(made.Hints.binding(line.action).key.Name).toBe("ButtonY")
		put(made, "mouse", STANDS[2])
		expect(made.Hints.binding(line.action).key.Name).toBe("F")
	end)
end)

describe("a gamepad's Select", function()
	-- The buttons on the HUD that the guide can point at, by the names they go by in ui/Anchors, and where Select goes
	-- when it points at none.
	local BUTTONS =
		{ "build", "done", "eventGo", "layers", "tool_Move", "tool_Upgrade", "tool_Remove", "tool_Clear", "rebuild" }
	for index = 1, 8 do
		table.insert(BUTTONS, `slot{index}`)
	end
	for floor = 1, 6 do
		table.insert(BUTTONS, `floor{floor}`)
	end

	-- The HUD's buttons, all of them there to be selected. A phone has one for its layers.
	local function hud(isPhone: boolean?): any
		local made = game()
		local ui = made.ui
		local Anchors = ui.load("src/client/ui/Anchors")
		local New = ui.load("src/client/ui/New")
		local gui = ui.newInstance("ScreenGui", true)
		local function button(name: string, anchor: string?, parent: any?): any
			local new = New("TextButton")({
				Name = name,
				Size = (roblox :: any).UDim2.fromOffset(50, 50),
				Selectable = true,
				Visible = true,
				if anchor then Anchors.set(anchor) else nil,
			})
			new.Parent = parent or gui
			return new
		end
		local buttons = {}
		ui.load("Packages/Vide").root(function()
			for _, name in BUTTONS do
				if name ~= "layers" or isPhone then
					buttons[name] = button(name, name)
				end
			end
			local rail =
				New("Frame")({ Name = "Rail", Size = (roblox :: any).UDim2.fromOffset(50, 50), Visible = true })
			rail.Parent = gui
			buttons.menu = button("shop", "menu", rail)
			buttons.codex = button("codex", nil, rail)
		end)
		made.buttons = buttons
		made.Focus = ui.load("src/client/input/Focus")
		-- The name of the button that Select puts the selection on.
		function made.select(): string?
			local GuiService = ui.services.GuiService
			GuiService.SelectedObject = nil
			made.Focus.enter()
			for name, one in buttons do
				if one == GuiService.SelectedObject then
					return name
				end
			end
			return nil
		end
		return made
	end

	-- Every step as it is said on a gamepad, with the button it points at, if any.
	local function eachSaid(made: any, run: (case: Case, at: string?) -> ())
		for _, case in CASES do
			put(made, "gamepad", STANDS[if case.building then 2 else 1], case.part)
			local line, at = made.say(case.step, FILL)
			made.Store.setGuide(line, at)
			run(case, at)
		end
	end

	it(
		"goes to the button the guide points at, on every step that points at one, and else where it always has",
		function()
			local made = hud()
			local wrong: { string } = {}
			local pointed: { [string]: boolean } = {}
			eachSaid(made, function(case, at)
				local usual = if case.building then "slot8" else "menu"
				local goes = made.select()
				if goes ~= (at or usual) then
					table.insert(wrong, `{case.step.id}: {goes}, not {at or usual}`)
				end
				-- And the keycap on More or the Shop is up only while Select does go there.
				if made.Focus.startsAt(usual) ~= (goes == usual) then
					table.insert(wrong, `{case.step.id}: the Select keycap on {usual}`)
				end
				pointed[at or "nothing"] = true
			end)
			expect(table.concat(wrong, "\n")).toBe("")
			for _, name in
				{ "build", "done", "eventGo", "tool_Move", "rebuild", "slot1", "slot8", "floor1", "floor2", "nothing" }
			do
				expect(`{name} {pointed[name]}`).toBe(`{name} true`)
			end
		end
	)

	it("brings up no tooltip on the button the guide points at, and one on any other", function()
		local made = hud()
		local ui, Store = made.ui, made.Store
		local Vide = ui.load("Packages/Vide")
		local Tooltip = ui.load("src/client/ui/components/Tooltip")
		local view: any
		Vide.root(function()
			view = Tooltip.View()
			view.Parent = made.buttons.floor2.Parent
			for _, name in { "floor1", "floor2" } do
				Vide.apply(made.buttons[name])({ Tooltip.attach(name) })
			end
		end)
		put(made, "gamepad", STANDS[1])
		Store.setGuide(nil, "floor1")
		made.buttons.floor1.SelectionGained:Fire()
		expect(view.Visible).toBe(false)
		made.buttons.floor2.SelectionGained:Fire()
		expect(view.Visible).toBe(true)
		made.buttons.floor2.SelectionLost:Fire()
		expect(view.Visible).toBe(false)
		Store.setGuide(nil, nil)
		made.buttons.floor1.SelectionGained:Fire()
		expect(view.Visible).toBe(true)
	end)

	it("goes to the Layers button on a phone, and to the layer once they are open", function()
		local made = hud(true)
		local count = 0
		eachSaid(made, function(case, at)
			if at == nil or not string.find(at, "^floor") then
				return
			end
			count += 1
			expect(made.select()).toBe("layers")
			made.Store.layersOpen(true)
			expect(made.select()).toBe(at)
			made.Store.layersOpen(false)
			-- Off their own mine nothing points at it.
			local Travel = made.ui.load("src/client/play/Travel")
			local isAway = Travel.isAway
			Travel.isAway = function()
				return true
			end
			expect(made.select()).toBe(if case.building then "slot8" else "menu")
			Travel.isAway = isAway
		end)
		expect(count > 1).toBe(true)
	end)

	it("goes where it always has when the button pointed at can't be selected, or isn't pointed at now", function()
		local made = hud()
		local Store = made.Store
		put(made, "gamepad", STANDS[1])
		Store.setGuide(nil, "floor2")
		expect(made.select()).toBe("floor2")
		made.buttons.floor2.Selectable = false
		expect(made.select()).toBe("menu")
		made.buttons.floor2.Selectable = true
		made.buttons.floor2.Visible = false
		expect(made.select()).toBe("menu")
		made.buttons.floor2.Visible = true
		-- The menu last used, while the guide points at nothing.
		Store.lastScreen("codex")
		expect(made.select()).toBe("floor2")
		Store.setGuide(nil, nil)
		expect(made.select()).toBe("codex")
		Store.setGuide(nil, "floor2")
		-- During a rare find's reveal the arrow and the glow are gone.
		Store.reveal({} :: any)
		expect(made.select()).toBe("codex")
	end)
end)

describe("a button's name", function()
	it("is that of a button that does the thing now, for every action", function()
		local wrong = {}
		for _, context in Actions.contexts do
			for _, action in context.actions do
				for _, mode in MODES do
					for _, stand in STANDS do
						local binding = Actions.shown(action.name, stateOf(stand), mode)
						if mode == "touch" then
							expect(binding).toBe(nil)
						elseif binding then
							local does = pressing(binding, stand)
							-- What the action is for, wherever it works.
							local wants = deedOf(action.name, stand)
								or string.lower((string.gsub(action.name, "Here$", "")))
							if does == nil or does ~= wants or does == "go back" then
								table.insert(
									wrong,
									`{action.name} ({mode}, {stand.name}): {binding.key.Name} does {does}`
								)
							end
						end
					end
				end
			end
		end
		expect(table.concat(wrong, "\n")).toBe("")
	end)

	it("shows wherever the thing can be done with what the player has", function()
		local function shown(name: string, stand: number, mode: string): string?
			local binding = Actions.shown(name, stateOf(STANDS[stand]), mode)
			return if binding then binding.key.Name else nil
		end
		expect(shown("Upgrade", 1, "gamepad")).toBe("DPadRight")
		expect(shown("Upgrade", 2, "gamepad")).toBe("ButtonY")
		expect(shown("UpgradeHere", 2, "gamepad")).toBe("ButtonY")
		expect(shown("Clear", 1, "mouse")).toBe("Z")
		expect(shown("Clear", 1, "gamepad")).toBe(nil)
		expect(shown("Clear", 2, "gamepad")).toBe("ButtonX")
		expect(shown("PauseHere", 1, "gamepad")).toBe("DPadLeft")
		-- In build mode that is Undo.
		expect(shown("PauseHere", 2, "gamepad")).toBe(nil)
		-- And these are Upgrade and Copy.
		expect(shown("OpenCodex", 2, "gamepad")).toBe(nil)
		expect(shown("OpenCodex", 2, "mouse")).toBe(nil)
		expect(shown("OpenCodex", 1, "gamepad")).toBe("ButtonY")
		expect(shown("Slot3", 6, "mouse")).toBe("Three")
		expect(shown("Slot3", 5, "mouse")).toBe(nil)
		expect(shown("OpenMenu", 3, "gamepad")).toBe(nil)
		expect(shown("Skip", 8, "gamepad")).toBe("ButtonA")
		expect(shown("Start", 7, "gamepad")).toBe("ButtonA")
	end)
end)

describe("a keycap", function()
	-- What is drawn, or nil when nothing is.
	local function drawn(hint: any): string?
		if not hint.Visible then
			return nil
		end
		local pad, key, round =
			hint:FindFirstChild("GamepadButtons"), hint:FindFirstChild("Key"), hint:FindFirstChild("Round")
		if pad.Visible then
			local names = {}
			for _, child in pad:GetChildren() do
				if child.ClassName == "ImageLabel" and child.Visible then
					table.insert(names, child.Image)
				end
			end
			return table.concat(names, "+")
		elseif key.Visible then
			for _, child in key:GetChildren() do
				if child.ClassName == "TextLabel" then
					return child.Text
				end
			end
		end
		return if round and round.Visible then "round" else nil
	end

	it("changes with the mode and with what the player uses", function()
		local made = game()
		local Vide = made.ui.load("Packages/Vide")
		local KeyHint = made.ui.load("src/client/ui/components/KeyHint")
		local upgrade: any, clear: any, green: any
		Vide.root(function()
			upgrade = KeyHint({ action = "UpgradeHere", size = 20 })
			clear = KeyHint({ action = "Clear", size = 20 })
			green = KeyHint({ action = "Place", size = 20, round = true })
		end)
		put(made, "gamepad", STANDS[1])
		expect(drawn(upgrade)).toBe("DPadRight")
		expect(drawn(clear)).toBe(nil)
		put(made, "gamepad", STANDS[2])
		expect(drawn(upgrade)).toBe("ButtonY")
		expect(drawn(clear)).toBe("ButtonL2+ButtonX")
		put(made, "gamepad", STANDS[4])
		expect(drawn(upgrade)).toBe(nil)
		put(made, "mouse", STANDS[2])
		expect(drawn(upgrade)).toBe("F")
		expect(drawn(clear)).toBe("Z")
		put(made, "touch", STANDS[2])
		expect(drawn(upgrade)).toBe(nil)
		expect(drawn(green)).toBe(nil)
		put(made, "touch", STANDS[2], "drill")
		expect(drawn(green)).toBe("round")
	end)

	it("is never fixed but on what is only there while its key works", function()
		local fixed = {}
		for _, path in { "src/client/ui/TitleView.luau", "src/client/ui/hud/FinaleView.luau" } do
			for props in string.gmatch(fs.readFile(path), "KeyHint%((%b{})%)") do
				if string.find(props, "still = true", 1, true) then
					table.insert(fixed, string.match(props, 'action = "(%w+)"'))
				end
			end
		end
		expect(fixed).toEqual({ "Start", "Skip" })
		local function look(dir: string)
			for _, name in fs.readDir(dir) do
				local path = `{dir}/{name}`
				if fs.isDir(path) then
					look(path)
				elseif
					string.sub(path, -5) == ".luau"
					and not string.find(path, "TitleView")
					and not string.find(path, "FinaleView")
				then
					expect(string.find(fs.readFile(path), "still = true,\n%s*action") ~= nil).toBe(false)
					for props in string.gmatch(fs.readFile(path), "KeyHint%((%b{})%)") do
						expect((string.find(props, "still = true", 1, true))).toBe(nil)
					end
				end
			end
		end
		look("src/client")
	end)
end)

describe("a tip", function()
	it("names the button that does it, or none", function()
		local made = game()
		for id, words in Strings.tips :: any do
			if type(words) ~= "table" then
				expect((string.find(words, "{key}", 1, true))).toBe(nil)
				continue
			end
			local action = made.Hints.tips[id]
			for _, mode in MODES do
				for _, stand in STANDS do
					put(made, mode, stand)
					local text = made.Hints.words(words, action)
					if string.find(text, "{key}", 1, true) then
						expect(pressing(made.Hints.binding(action), stand)).toBe(string.lower(action))
					end
				end
			end
		end
	end)

	it("changes its button while it is up", function()
		local made = game()
		local words, action = (Strings.tips :: any).belt_backed_up, "Clear"
		put(made, "mouse", STANDS[1])
		expect(made.Hints.words(words, action)).toBe("Belt full? Clear with {key}")
		put(made, "gamepad", STANDS[1])
		expect(made.Hints.words(words, action)).toBe("Belt full? Use Clear")
		put(made, "gamepad", STANDS[2])
		expect(made.Hints.words(words, action)).toBe("Belt full? Clear with {key}")
		put(made, "touch", STANDS[2])
		expect(made.Hints.words(words, action)).toBe("Belt full? Use Clear")
	end)
end)

describe("the card of the part in hand", function()
	it("shows the keys that turn it, put it down and put it away", function()
		local Facts = place.load("src/client/build/Facts")
		local DOES = { rotate = "rotate", check = "place", cross = "cancel", belt = "place" }
		for _, part in { "belt", "drill" } do
			for _, mode in MODES do
				for _, key in Facts.keys(part, mode) do
					if key.action then
						local binding = Actions.shown(key.action, stateOf(STANDS[2]), mode)
						expect(pressing(binding, STANDS[2])).toBe((DOES :: any)[key.icon])
					elseif key.key and mode == "gamepad" then
						error(`{key.key} is written out for a gamepad`)
					end
				end
			end
		end
		-- "Click" and "Drag" are what the left mouse button does.
		expect(Actions.shown("Place", stateOf(STANDS[2]), "mouse").key).toBe(Key.MouseLeftButton)
	end)
end)

describe("the words of the game", function()
	it("never have a key or a button written into them", function()
		-- What a key is called on its keycap, and roads and words that only look like one.
		local ALLOWED = { "^keys%.", "^numbers%.", "^dev%." }
		local wrong = {}
		for _, line in stringscan.leaves(stringscan.root()) do
			local isAllowed = false
			for _, pattern in ALLOWED do
				isAllowed = isAllowed or string.find(line.path, pattern) ~= nil
			end
			if isAllowed then
				continue
			end
			for word in string.gmatch(line.value, "%f[%w{][%w{}]+") do
				-- "R2" and "Z", but not "A Drill".
				if string.find(word, "^[LR][123]$") or (string.find(word, "^%u$") and word ~= "A" and word ~= "I") then
					table.insert(wrong, `{line.path}: "{line.value}"`)
				end
			end
			for _, name in { "Esc", "Ctrl", "D-pad", "Select ", "Enter key", "Space key" } do
				if string.find(line.value, name, 1, true) then
					table.insert(wrong, `{line.path}: "{line.value}"`)
				end
			end
		end
		expect(table.concat(wrong, ", ")).toBe("")
	end)

	it("say tap, click or press only to a player who does", function()
		local wrong = {}
		for _, line in stringscan.leaves(stringscan.root()) do
			local lower = ` {string.lower(line.value)} `
			local own = string.match(line.path, "%.(%a+)$")
			local isTap = string.find(lower, "%Atap%A") ~= nil
			local isClick = string.find(lower, "%Aclick%A") ~= nil
			local isCap = string.find(line.path, "^inspect%.caps%.") ~= nil
			-- turn_part_tool is only said by touch: see the test of Pick.
			local isTouch = own == "touch" or line.path == "tutorial.turn_part_tool.prompt"
			if (isTap and not isTouch and not isCap) or (isClick and own ~= "keyboard" and not isCap) then
				table.insert(wrong, `{line.path}: "{line.value}"`)
			end
		end
		table.sort(wrong)
		expect(table.concat(wrong, ", ")).toBe("")
	end)
end)
