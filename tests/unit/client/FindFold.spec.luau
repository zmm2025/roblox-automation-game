--!strict
-- Rare finds don't pile up: what came while the player was away is one card, and no more than three wait for a player
-- who is there. Nothing is lost on the way: the cards add up to what was found.

local FindFold = require("../../../src/client/state/FindFold")
local harness = require("../../harness")
local uikit = require("../../uikit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local RANKS: { [string]: number } = { shiny = 10, golden = 50, prismatic = 500, voidheart = 5000 }

-- The words are Store's, further down.
local function say(_card: any) end

local tickets = 0
local function find(variant: string, item: string, worth: number, away: boolean?): any
	tickets += 1
	return table.freeze({
		variant = variant,
		item = item,
		icon = item,
		rank = RANKS[variant],
		worth = worth,
		away = away == true,
		ticket = tickets,
	})
end

local function reward(name: string): any
	tickets += 1
	return table.freeze({ item = name, ticket = tickets })
end

-- What each card stands for, from the front of the line: its find, "+3" for how many more or "x3" for a run of Shiny
-- ones, and "away".
local function read(cards: { any }): { string }
	local lines = {}
	for _, card in cards do
		local line = if card.variant then `{card.variant} {card.item}` else card.item
		if (card.count or 1) > 1 then
			line ..= if card.mixed then ` +{card.count - 1}` else ` x{card.count}`
			line ..= if card.away then " away" else ""
		end
		table.insert(lines, line)
	end
	return lines
end

local function total(cards: { any }): number
	local count = 0
	for _, card in cards do
		if card.variant then
			count += card.count or 1
		end
	end
	return count
end

describe("finds while the player is away", function()
	it("are one card, of the highest variant and then of the item worth most", function()
		local cards: { any } = {}
		FindFold.add(cards, false, find("golden", "ore", 2, true), say)
		expect(read(cards)).toEqual({ "golden ore" })
		expect(FindFold.add(cards, true, find("golden", "crown", 90, true), say)).toBe("changed")
		expect(read(cards)).toEqual({ "golden crown +1 away" })
		expect(FindFold.add(cards, true, find("prismatic", "bar", 8, true), say)).toBe("changed")
		expect(FindFold.add(cards, true, find("golden", "crown", 90, true), say)).toBe("changed")
		expect(FindFold.add(cards, true, find("shiny", "engine", 500, true), say)).toBe("changed")
		expect(read(cards)).toEqual({ "prismatic bar +4 away" })
		expect(cards[1].icon).toBe("bar")
	end)

	it("take in the Shiny ones that came before the first Golden", function()
		local cards: { any } = {}
		FindFold.add(cards, false, find("shiny", "ore", 2, true), say)
		FindFold.add(cards, true, find("shiny", "bar", 8, true), say)
		FindFold.add(cards, true, find("shiny", "bar", 8, true), say)
		-- Nothing rarer yet: as ever, the one that is up and a run behind it.
		expect(read(cards)).toEqual({ "shiny ore", "shiny bar x2 away" })
		expect(FindFold.add(cards, true, find("golden", "ore", 2, true), say)).toBe("changed")
		expect(read(cards)).toEqual({ "golden ore +3 away" })
	end)

	it("leave alone what came while the player was there", function()
		local cards: { any } = {}
		FindFold.add(cards, false, find("golden", "bar", 8), say)
		FindFold.add(cards, true, find("shiny", "ore", 2), say)
		FindFold.add(cards, true, find("shiny", "ore", 2, true), say)
		FindFold.add(cards, true, find("golden", "ore", 2, true), say)
		FindFold.add(cards, true, find("golden", "ore", 2, true), say)
		expect(read(cards)).toEqual({ "golden bar", "golden ore +1 away", "shiny ore x2" })
		-- Back again: one that comes now has its own.
		FindFold.add(cards, true, find("golden", "crown", 90), say)
		expect(read(cards)).toEqual({ "golden bar", "golden crown", "golden ore +1 away", "shiny ore x2" })
	end)

	it("keep every other card, in its order", function()
		local cards: { any } = { reward("meteor") }
		expect(FindFold.add(cards, true, find("golden", "ore", 2, true), say)).toBe("aside")
		table.insert(cards, reward("rush"))
		FindFold.add(cards, true, find("voidheart", "ore", 2, true), say)
		table.insert(cards, reward("geode"))
		FindFold.add(cards, true, find("golden", "bar", 8, true), say)
		expect(read(cards)).toEqual({ "voidheart ore +2 away", "meteor", "rush", "geode" })
	end)
end)

describe("finds that come quickly while the player is there", function()
	it("wait on no more than three cards behind the one that is up", function()
		local cards: { any } = {}
		for number, item in { "a", "b", "c", "d" } do
			FindFold.add(cards, number > 1, find("golden", item, number), say)
		end
		expect(read(cards)).toEqual({ "golden a", "golden d", "golden c", "golden b" })
		FindFold.add(cards, true, find("golden", "e", 5), say)
		expect(read(cards)).toEqual({ "golden a", "golden e", "golden d", "golden c +1" })
		FindFold.add(cards, true, find("golden", "f", 1), say)
		expect(read(cards)).toEqual({ "golden a", "golden f", "golden e", "golden d +2" })
	end)

	it("fold past the rewards between them, which stay", function()
		local cards: { any } = { reward("up"), reward("rush") }
		FindFold.add(cards, true, find("shiny", "ore", 2), say)
		for _, item in { "a", "b", "c", "d" } do
			FindFold.add(cards, true, find("golden", item, 5), say)
		end
		expect(read(cards)).toEqual({ "golden a", "golden d", "golden c", "golden b +1", "up", "rush" })
	end)

	it("say nothing of being away when only some of them came then", function()
		local cards: { any } = {}
		FindFold.add(cards, false, find("golden", "a", 1), say)
		FindFold.add(cards, true, find("golden", "b", 2, true), say)
		FindFold.add(cards, true, find("golden", "c", 3, true), say)
		for _ = 1, 3 do
			FindFold.add(cards, true, find("golden", "d", 1), say)
		end
		expect(read(cards)).toEqual({ "golden a", "golden d", "golden d", "golden c +2" })
	end)
end)

it("counts every find on some card, whatever comes and goes", function()
	local rng = 7
	local function random(most: number): number
		rng = rng * 16807 % 2147483647
		return rng % most + 1
	end
	local variants = { "shiny", "shiny", "shiny", "golden", "golden", "prismatic", "voidheart" }
	local cards: { any } = {}
	local isUp, here = false, true
	local found, shown, rewards, rewardsShown = 0, 0, 0, 0
	for _ = 1, 5000 do
		local what = random(10)
		if what <= 6 then
			local change =
				FindFold.add(cards, isUp, find(variants[random(7)], `i{random(9)}`, random(9), not here), say)
			found += 1
			if change == "aside" then
				isUp = false
			end
		elseif what == 7 then
			rewards += 1
			table.insert(cards, reward("r"))
		elseif what == 8 then
			here = not here
		elseif isUp then
			local card = table.remove(cards, 1) :: any
			if card.variant then
				shown += card.count or 1
			else
				rewardsShown += 1
			end
			isUp = false
		end
		if what ~= 9 and #cards > 0 then
			isUp = true
		end
		local waiting, left = 0, 0
		for index, card in cards do
			if card.variant == nil then
				left += 1
			elseif index > 1 then
				waiting += 1
			end
		end
		expect(waiting <= FindFold.MOST_WAITING).toBe(true)
		expect(shown + total(cards)).toBe(found)
		expect(rewardsShown + left).toBe(rewards)
	end
end)

local none = function() end
-- What the notices are drawn with, but for what needs the world.
local STUBS = {
	["src/shared/Assets.luau"] = {
		has = function()
			return false
		end,
	},
	["src/client/factory/FactoryView.luau"] = {},
	["src/client/build/BuildMode.luau"] = { configure = none, rebuild = none },
	["src/client/guide/Guide.luau"] = { track = none },
	["src/client/juice/LookAt.luau"] = { skip = none },
	["src/client/play/StuckLine.luau"] = { show = none },
}

describe("the card as it is drawn", function()
	-- The words on the card, its title first, and how big its line is.
	local function start(): (any, any, () -> ({ string }, number))
		local ui = uikit.new(STUBS)
		local Store = ui.load("src/client/state/Store")
		local gui = ui.newInstance("ScreenGui", true)
		ui.load("Packages/Vide").mount(function()
			return ui.load("src/client/ui/hud/Notices")()
		end, gui)
		Store.setLoaded()
		return ui,
			Store,
			function()
				local words, size = {}, 0
				for _, object in ui.inside(gui) do
					if object.Name == "Card" then
						for _, part in ui.inside(object) do
							if part.ClassName == "TextLabel" then
								table.insert(words, part.Text)
								size = part.TextSize
							end
						end
					end
				end
				return words, size
			end
	end

	it("names a find, then the best of several and how many more, on a phone too", function()
		for _, isCompact in { false, true } do
			local ui, Store, drawn = start()
			ui.load("src/client/ui/Viewport").compact(isCompact)
			Store.here(false)
			ui.run(1)
			Store.showFind("golden", "sunstone_ore", "Golden Sunstone!", "50x cash")
			ui.run(1)
			expect((drawn())).toEqual({ "Golden Sunstone!", "50x cash" })
			Store.showFind("golden", "sunstone_bar", "Golden Sun Bar!", "50x cash")
			ui.run(1)
			expect((drawn())).toEqual({ "Golden Sun Bar!", "+1 more while you were away" })
			Store.showFind("golden", "sunstone_ore", "Golden Sunstone!", "50x cash")
			ui.run(1)
			expect((drawn())).toEqual({ "Golden Sun Bar!", "+2 more while you were away" })
		end
	end)

	it("draws a line that is too long for the card smaller", function()
		local ui, Store, drawn = start()
		Store.showSummary("Done", "trophy", { { text = "Short" } })
		ui.run(1)
		local _, usual = drawn()
		Store.dismissSummary()
		ui.run(1)
		Store.showSummary("Done", "trophy", { { text = string.rep("Long ", 20) } })
		ui.run(1)
		local words, size = drawn()
		expect(#words).toBe(2)
		expect(size < usual).toBe(true)
	end)
end)

describe("the card at the bottom of the screen", function()
	local function start(): (any, any)
		local ui = uikit.new({})
		local Store = ui.load("src/client/state/Store")
		Store.setLoaded()
		Store.noticeSlot("summary")
		return ui, Store
	end
	local function show(Store: any, variant: string, item: string)
		Store.showFind(variant, item, `{variant} {item}`, `{RANKS[variant]}x cash`)
	end
	-- What the card says, and its line.
	local function says(Store: any): string
		local card = Store.summary()
		return if card then `{card.title} / {card.parts[1].text}` else "nothing"
	end

	it("names the best find and counts the rest, for a player who comes back to a dozen", function()
		local ui, Store = start()
		Store.here(false)
		show(Store, "golden", "sunstone_ore")
		ui.run(60)
		expect(says(Store)).toBe("golden sunstone_ore / 50x cash")
		for _ = 1, 9 do
			show(Store, "golden", "sunstone_ore")
			ui.run(600)
		end
		show(Store, "golden", "sunstone_bar")
		show(Store, "shiny", "geode")
		ui.run(600)
		expect(says(Store)).toBe("golden sunstone_bar / +11 more while you were away")
		expect(Store.summary().icon).toBe("sunstone_bar")
		Store.here(true)
		ui.run(6)
		expect(says(Store)).toBe("golden sunstone_bar / +11 more while you were away")
		ui.run(2)
		expect(says(Store)).toBe("nothing")
		ui.run(30)
		expect(says(Store)).toBe("nothing")
	end)

	it("shows one find alone, and a run of Shiny ones, as ever", function()
		local ui, Store = start()
		Store.here(false)
		show(Store, "shiny", "geode")
		show(Store, "shiny", "geode")
		show(Store, "shiny", "sunstone_bar")
		expect(says(Store)).toBe("shiny geode / 10x cash")
		Store.dismissSummary()
		ui.run(1)
		expect(says(Store)).toBe("2 Shiny finds! / 10x cash")
		expect(Store.summary().icon).toBe("sparkle")
		Store.dismissSummary()
		ui.run(1)
		show(Store, "prismatic", "geode")
		expect(says(Store)).toBe("prismatic geode / 500x cash")
	end)

	it("has its time again when more comes to it as the player goes away once more", function()
		local ui, Store = start()
		Store.here(false)
		show(Store, "golden", "sunstone_ore")
		show(Store, "golden", "sunstone_ore")
		Store.here(true)
		ui.run(6)
		Store.here(false)
		show(Store, "golden", "sunstone_ore")
		Store.here(true)
		ui.run(6)
		expect(says(Store)).toBe("golden sunstone_ore / +2 more while you were away")
		ui.run(2)
		expect(says(Store)).toBe("nothing")
	end)

	it("shows a player who is there four cards for a rush of eight", function()
		local ui, Store = start()
		local items = { "sunstone_ore", "sunstone_bar", "sporeglass_ore", "glowglass" }
		for index = 1, 8 do
			show(Store, "golden", items[(index - 1) % 4 + 1])
		end
		local seen = {}
		for _ = 1, 4 do
			table.insert(seen, says(Store))
			Store.dismissSummary()
			ui.run(1)
		end
		expect(seen).toEqual({
			"golden sunstone_ore / 50x cash",
			"golden glowglass / 50x cash",
			"golden sporeglass_ore / 50x cash",
			"golden glowglass / +4 more",
		})
		expect(says(Store)).toBe("nothing")
	end)

	it("puts a reward back in line behind the finds, once", function()
		local ui, Store = start()
		Store.showSummary("Rush Quest done!", "trophy", { { icon = "coin", text = "+$50" } })
		ui.run(1)
		Store.here(false)
		show(Store, "golden", "sunstone_ore")
		show(Store, "golden", "sunstone_ore")
		expect(says(Store)).toBe("golden sunstone_ore / +1 more while you were away")
		Store.dismissSummary()
		ui.run(1)
		expect(says(Store)).toBe("Rush Quest done! / +$50")
		Store.dismissSummary()
		ui.run(1)
		expect(says(Store)).toBe("nothing")
	end)
end)
