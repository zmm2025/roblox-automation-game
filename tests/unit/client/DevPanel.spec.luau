--!strict
-- Studio's developer panel: every button asks for something the server allows, the server's checks turn away anything
-- else, the panel only exists in Studio, and its tab keeps clear of the HUD.

local fs = require("@lune/fs")

local Content = require("../../../src/shared/content/Content")
local DevCommands = require("../../../src/shared/dev/DevCommands")
local TopRow = require("../../../src/client/ui/TopRow")
local harness = require("../../harness")
local place = require("../../place")

local describe, it, expect = harness.describe, harness.it, harness.expect

local DevButtons = place.load("src/client/ui/dev/DevButtons")
local DevLayout = place.load("src/client/ui/dev/DevLayout")

-- The factories the server would list, as SimDebug.layouts does.
local function factoryNames(): { string }
	local names = {}
	for name in place.load("src/server/sim/DebugLayouts") do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

local FACTORIES = factoryNames()
local CONTEXT: DevCommands.Context = { factories = FACTORIES }
local FLOORS = #Content.floors

local function allButtons(): { any }
	return DevButtons.list({ floors = FLOORS, factories = FACTORIES })
end

local function rejects(command: any, args: any)
	local ok, reason = DevCommands.check(command, args, CONTEXT)
	expect(ok).toBe(false)
	expect(type(reason)).toBe("string")
end

describe("DevButtons", function()
	it("only asks for commands the server accepts, with arguments that pass its checks", function()
		local buttons = allButtons()
		expect(#buttons > 0).toBe(true)
		for _, button in buttons do
			local ok, reason = DevCommands.check(button.command, button.args, CONTEXT)
			if not ok then
				error(`{button.label}: {reason}`)
			end
		end
	end)

	it("puts every button in a known group, and has something in every group", function()
		local counts = {}
		for _, button in allButtons() do
			expect(table.find(DevButtons.GROUPS, button.group) ~= nil).toBe(true)
			counts[button.group] = (counts[button.group] or 0) + 1
		end
		for _, group in DevButtons.GROUPS do
			expect((counts[group] or 0) > 0).toBe(true)
		end
	end)

	it("gives every button its own label", function()
		local seen = {}
		for _, button in allButtons() do
			expect(seen[button.label]).toBe(nil)
			seen[button.label] = true
		end
	end)

	it("builds its lists from the content", function()
		local byCommand: { [string]: { any } } = {}
		for _, button in allButtons() do
			local list = byCommand[button.command] or {}
			byCommand[button.command] = list
			table.insert(list, button.args[1])
		end
		expect(byCommand.layer).toEqual(DevCommands.layers())
		expect(#byCommand.layer).toBe(FLOORS - 1)
		local events = DevCommands.serverEvents()
		table.insert(events, DevCommands.END_EVENT)
		expect(byCommand.event).toEqual(events)
		expect(byCommand.variant).toEqual(DevCommands.variants())
		expect(table.find(byCommand.variant, "none")).toBe(nil)
		expect(byCommand.place).toEqual(FACTORIES)
		expect(#byCommand.rebuild).toBe(FLOORS)
		expect(byCommand.away).toEqual({ 10, 60, 480 })
	end)

	it("has one rebuild button for each open floor", function()
		local count = 0
		for _, button in DevButtons.list({ floors = 2, factories = {} }) do
			if button.command == "rebuild" then
				count += 1
			end
		end
		expect(count).toBe(2)
	end)

	it("asks twice before it clears the plot, and only then", function()
		for _, button in allButtons() do
			expect(button.confirm == true).toBe(button.command == "clear")
		end
	end)

	it("labels plainly", function()
		local labels = {}
		for _, button in allButtons() do
			labels[button.label] = true
		end
		expect(labels["Open layer 3"]).toBe(true)
		expect(labels["Start Gold Rush"]).toBe(true)
		expect(labels["Away 1 hour"]).toBe(true)
		expect(labels["Next item Golden"]).toBe(true)
	end)

	it("says what was done, or why not", function()
		local layer = { group = "Progress", label = "Open layer 3", command = "layer", args = { 3 } }
		expect(DevButtons.describe(layer, true, nil)).toBe("Open layer 3: done")
		expect(DevButtons.describe(layer, false, "layer must be a whole number from 2 to 6")).toBe(
			"Open layer 3: not done, layer must be a whole number from 2 to 6"
		)
		expect(DevButtons.describe(layer, false, nil)).toBe(
			"Open layer 3: not done, a quest on the way could not be finished"
		)
		local rebuild = { group = "Factory", label = "Rebuild floor 1", command = "rebuild", args = { 1 } }
		expect(DevButtons.describe(rebuild, false, "NoBlueprint")).toBe(
			"Rebuild floor 1: not done, that floor has no blueprint; do a Recore first"
		)
		local ending = { group = "Events", label = "End event", command = "event", args = { "end" } }
		expect(DevButtons.describe(ending, false, nil)).toBe("End event: not done, no event is running")
	end)

	it("reads the factories from the remote's attribute", function()
		expect(DevButtons.factories("line,starter")).toEqual({ "line", "starter" })
		expect(DevButtons.factories("")).toEqual({})
		expect(DevButtons.factories(nil)).toEqual({})
	end)
end)

describe("DevCommands", function()
	it("names only commands that PlayDebug has", function()
		local source = fs.readFile("src/server/play/PlayDebug.luau")
		for command in DevCommands.commands do
			expect(string.find(source, `\n\t{command} = function%(`) ~= nil).toBe(true)
		end
	end)

	it("turns away commands it doesn't know", function()
		rejects("beacons", { 7, 0 })
		rejects("state", {})
		rejects("ore", { "sunstone_ore", 10 } :: { any })
		rejects("", {})
		rejects(nil, {})
		rejects(5, {})
		rejects({}, {})
	end)

	it("turns away arguments that aren't a list of the right length", function()
		rejects("cash", nil)
		rejects("cash", "100")
		rejects("cash", {})
		rejects("cash", { 100, 200 })
		rejects("cash", { amount = 100 })
		rejects("cash", { [2] = 100 })
		rejects("quest", { 1 })
	end)

	it("turns away numbers of the wrong type or out of range", function()
		rejects("cash", { "100" })
		rejects("cash", { 0 })
		rejects("cash", { -5 })
		rejects("cash", { 2.5 })
		rejects("cash", { 0 / 0 })
		rejects("cash", { math.huge })
		rejects("cash", { 10 ^ 13 })
		rejects("sparks", { 10 ^ 7 })
		rejects("layer", { 1 })
		rejects("layer", { FLOORS + 1 })
		rejects("rebuild", { 0 })
		rejects("rebuild", { FLOORS + 1 })
		rejects("away", { 0 })
		rejects("away", { 7 * 24 * 60 + 1 })
		rejects("away", { true })
	end)

	it("turns away names that aren't on its lists", function()
		rejects("event", { "bogus" })
		rejects("event", { 1 })
		rejects("event", { "miniMeteor" })
		rejects("variant", { "none" })
		rejects("variant", { "Golden" })
		rejects("place", { "nowhere" })
		rejects("place", { { { typeId = "drill" } } })
	end)

	it("lets through what it should", function()
		for _, case in
			{
				{ "cash", { 1 } },
				{ "layer", { FLOORS } },
				{ "event", { "goldRush" } },
				{ "event", { "end" } },
				{ "variant", { "voidheart" } },
				{ "place", { FACTORIES[1] } },
				{ "away", { 7 * 24 * 60 } },
				{ "clear", {} },
			} :: { { any } }
		do
			local ok = DevCommands.check(case[1], case[2], CONTEXT)
			expect(ok).toBe(true)
		end
	end)

	it("reads what the commands return", function()
		expect((DevCommands.outcome("quest", true))).toBe(true)
		expect((DevCommands.outcome("quest", false))).toBe(false)
		expect((DevCommands.outcome("recore", nil))).toBe(false)
		expect((DevCommands.outcome("recore", 12))).toBe(true)
		expect((DevCommands.outcome("rebuild", "Ok"))).toBe(true)
		local ok, reason = DevCommands.outcome("rebuild", "CannotAfford")
		expect(ok).toBe(false)
		expect(reason).toBe("CannotAfford")
		expect((DevCommands.outcome("place", 0))).toBe(true)
		expect((DevCommands.outcome("place", 4))).toBe(false)
	end)

	it("only exists in Studio", function()
		local live = {
			IsStudio = function()
				return false
			end,
		}
		local studio = {
			IsStudio = function()
				return true
			end,
		}
		expect(DevCommands.enabled(live)).toBe(false)
		expect(DevCommands.enabled(studio)).toBe(true)
	end)

	it("has a key of its own, made only in Studio", function()
		local source = fs.readFile("src/client/input/Actions.luau")
		local _, uses = string.gsub(source, "Key%.K%)", "")
		expect(uses).toBe(1)
		expect(string.find(source, 'name = "Dev",%s+priority = %d+,%s+sink = false,%s+studio = true') ~= nil).toBe(true)
	end)
end)

describe("DevLayout", function()
	local function overlaps(a: TopRow.Rect, b: TopRow.Rect): boolean
		return a.left < b.right and b.left < a.right and a.top < b.bottom and b.top < a.bottom
	end

	-- The menu buttons on the left, from Hud and Rail.
	local function rail(compact: boolean): TopRow.Rect
		if compact then
			return { left = 8, top = 72, right = 8 + 108, bottom = 72 + 108 }
		end
		return { left = 18, top = 168, right = 18 + 78, bottom = 168 + 78 * 4 + 14 * 3 }
	end

	-- The hammer in the bottom right corner, from BuildButtons.
	local function hammer(compact: boolean, width: number, height: number): TopRow.Rect
		local margin, size = if compact then 8 else 18, if compact then 62 else 88
		return {
			left = width - margin - size,
			top = height - margin - size,
			right = width - margin,
			bottom = height - margin,
		}
	end

	local SCREENS = {
		{ compact = false, width = 1280, height = 664 },
		{ compact = false, width = 1280, height = 820 },
		{ compact = false, width = 1600, height = 664 },
		{ compact = false, width = 1060, height = 800 },
		{ compact = true, width = 752, height = 304 },
		{ compact = true, width = 752, height = 371 },
		{ compact = true, width = 840, height = 340 },
	}

	it("keeps the tab clear of the HUD", function()
		for _, screen in SCREENS do
			local placed = DevLayout.place(screen.compact, screen.width, screen.height)
			local shown = { order = true, rush = true, gauge = true }
			local things = TopRow.obstacles(screen.compact, screen.width, screen.height, shown)
			table.insert(things, rail(screen.compact))
			table.insert(things, hammer(screen.compact, screen.width, screen.height))
			for _, thing in things do
				if overlaps(placed.tab, thing) then
					error(`tab overlaps the HUD at {screen.width}x{screen.height}`)
				end
			end
		end
	end)

	it("keeps the tab on a screen edge, and the panel on the screen beside it", function()
		for _, screen in SCREENS do
			local placed = DevLayout.place(screen.compact, screen.width, screen.height)
			local tab, panel = placed.tab, placed.panel
			local edge = if screen.compact then tab.left else screen.width - tab.right
			expect(edge <= 18).toBe(true)
			expect(overlaps(tab, panel)).toBe(false)
			expect(panel.left >= 0 and panel.right <= screen.width).toBe(true)
			expect(panel.top >= 0 and panel.bottom <= screen.height).toBe(true)
			expect(panel.right - panel.left >= 300).toBe(true)
			expect(panel.bottom - panel.top >= 280).toBe(true)
		end
	end)
end)
