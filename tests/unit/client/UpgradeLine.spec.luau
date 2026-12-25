--!strict
-- The Upgrade button on a building's card: at any Level, on any layer, the line under "Upgrade" is never cut and the
-- price keeps clear of the word, even beside Pause on a 667 x 375 phone, where the line is drawn biggest for its room.

local harness = require("../../harness")
local place = require("../../place")
local uikit = require("../../uikit")

local Content = place.load("src/shared/content/Content")
local NumberFormat = place.load("src/shared/util/NumberFormat")
local Quote = place.load("src/client/build/Quote")
local Scaling = place.load("src/client/ui/Scaling")
local Strings = place.load("src/shared/content/Strings")
local UpgradeLine = place.load("src/client/ui/hud/UpgradeLine")
local UpgradeOffer = place.load("src/client/build/UpgradeOffer")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- How wide each letter of the button's two fonts is, in thousandths of its size, and how tall a line is by the same
-- measure: Roblox's TextSize is that height. From the fonts that come with Roblox: Builder Sans ExtraBold for the line,
-- Fredoka One for "Upgrade" and the price.
type FontWidths = { line: number, [string]: number }
-- stylua: ignore
local BODY: FontWidths = {
	line = 1260,
	[" "] = 250, ["0"] = 660, ["1"] = 436, ["2"] = 601, ["3"] = 593, ["4"] = 645, ["5"] = 610, ["6"] = 627, ["7"] = 546,
	["8"] = 651, ["9"] = 627, ["%"] = 929, ["+"] = 526, ["/"] = 447, ["→"] = 730, U = 705, c = 542, e = 581, f = 433,
	[","] = 284, h = 620, i = 284, k = 571, l = 284, m = 898, n = 620, o = 601, r = 436, s = 510, t = 422,
}
-- stylua: ignore
local DISPLAY: FontWidths = {
	line = 1210,
	["$"] = 475, ["0"] = 608, ["1"] = 407, ["2"] = 609, ["3"] = 608, ["4"] = 592, ["5"] = 530, ["6"] = 560, ["7"] = 561,
	["8"] = 582, ["9"] = 560, ["."] = 237, K = 639, M = 870, B = 646, T = 731, U = 726, p = 582, g = 585, r = 457,
	a = 596, d = 598, e = 573,
}

local function wide(text: string, size: number, font: FontWidths): number
	local total = 0
	for _, code in utf8.codes(text) do
		local width = font[utf8.char(code)]
		assert(width, `no width for "{utf8.char(code)}" in "{text}"`)
		total += width
	end
	return total * size / font.line
end

local function linesOf(text: string, size: number, room: number): number
	local words = {}
	for _, word in string.split(text, " ") do
		table.insert(words, wide(word, size, BODY))
	end
	return UpgradeLine.lines(words, wide(" ", size, BODY), room)
end

-- The line's size on a phone and on a computer: see hud/InspectCard.
local PHONE, COMPUTER = math.ceil(UpgradeLine.TEXT * 1.2), UpgradeLine.TEXT
local UPGRADE = wide(Strings.build.offer.button, UpgradeLine.TITLE_TEXT, DISPLAY)

type Button = { price: string, line: string }

-- Every price the game can ask for an upgrade, on every layer, with each line that can be under it.
local function everyButton(): { Button }
	local list: { Button } = {}
	for _, def in Content.buildings do
		for floor = 1, #Content.floors do
			if not Quote.isSold(def.id, floor) then
				continue
			end
			for tier = 1, #def.tiers - 1 do
				local price = Quote.upgrade({ typeId = def.id, floor = floor, tier = tier })
				-- At the usual speed, and at the most there is.
				for _, speed in { 1000, 8000 } do
					for _, isUnlocked in { true, false } do
						local offer = UpgradeOffer.of({
							now = { typeId = def.id, tier = tier, speed = speed },
							levels = #def.tiers,
							price = price,
							nextUnlocked = isUnlocked,
							cash = price or 0,
						})
						if offer then
							local line = if isUnlocked then offer.gives else offer.why
							table.insert(list, { price = NumberFormat.cash(offer.price), line = line })
						end
					end
				end
			end
		end
	end
	return list
end

local function placeFor(price: string, hasPause: boolean, hasKey: boolean): any
	return UpgradeLine.place({
		title = UPGRADE,
		price = wide(price, UpgradeLine.TITLE_TEXT, DISPLAY),
		hasPause = hasPause,
		hasKey = hasKey,
	})
end

describe("UpgradeLine", function()
	it("fits every building's every Level on every layer, with 8 or more between Upgrade and the price", function()
		expect(Scaling.compute(667, 375, true).compact).toBe(true)
		local buttons = everyButton()
		-- The Drill, Forge, Geode Cracker, Crafter and Generator.
		expect(#buttons >= 5 * 2 * 2 * 3).toBe(true)
		for _, button in buttons do
			for _, hasKey in { true, false } do
				for _, hasPause in { true, false } do
					local spot = placeFor(button.price, hasPause, hasKey)
					local price = wide(button.price, UpgradeLine.TITLE_TEXT, DISPLAY)
					local gap = spot.room - (UPGRADE + price) * UpgradeLine.TEXT_SLACK
					if gap < 8 then
						error(`only {gap} between Upgrade and {button.price}`)
					end
					for _, size in { PHONE, COMPUTER } do
						local line = wide(button.line, size, BODY) * UpgradeLine.TEXT_SLACK
						if line > spot.room or linesOf(button.line, size, spot.room) ~= 1 then
							error(`"{button.line}" is {line} wide at {size}, in {spot.room}`)
						end
					end
				end
			end
		end
	end)

	it("starts further left by touch, with no key, and always has room for the arrow there", function()
		for _, button in everyButton() do
			local spot = placeFor(button.price, true, false)
			expect(spot.arrowAt).toBe(0)
			expect(spot.wordsAt).toBe(42)
			expect(spot.room).toBe(160)
		end
	end)

	it("lets the arrow go beside a key where the price needs its room", function()
		expect(placeFor("$30", true, true)).toEqual({ arrowAt = 26, wordsAt = 68, room = 134 })
		expect(placeFor("$320K", true, true)).toEqual({ arrowAt = nil, wordsAt = 34, room = 168 })
	end)

	it("takes another line for words that are too long, and the button grows by it", function()
		local room = 134
		expect(linesOf("120 → 240/min", PHONE, room)).toBe(1)
		expect(linesOf("120 → 240/min 120 → 240/min", PHONE, room)).toBe(2)
		expect(linesOf("120 → 240/min 120 → 240/min 120 → 240/min", PHONE, room)).toBe(3)
		expect(UpgradeLine.height(1, PHONE)).toBe(62)
		expect(UpgradeLine.height(2, PHONE)).toBe(62 + PHONE)
	end)
end)

describe("the Upgrade button on the card", function()
	-- A card on a phone whose button says something: its row of buttons, and the line under "Upgrade".
	local function cardSaying(words: string, input: string, price: number): { [string]: any }
		local ui = uikit.new({
			["src/shared/Assets.luau"] = {
				has = function()
					return false
				end,
			},
		})
		ui.services.TextService.GetTextSize = function(_, text: string, size: number, font: any): any
			local isDisplay = string.find(tostring(font), "Fredoka", 1, true) ~= nil
			local ok, width = pcall(wide, text, size, if isDisplay then DISPLAY else BODY)
			return { X = if ok then width else #text * size / 2, Y = size }
		end
		ui.load("src/client/ui/Viewport").compact(input == "touch")
		ui.load("src/client/state/Store").inputMode(input)
		local InspectCard = ui.load("src/client/ui/hud/InspectCard")
		local Facts = ui.load("src/client/build/Facts")
		local gui = ui.newInstance("ScreenGui", true)
		ui.load("Packages/Vide").mount(function()
			return InspectCard(
				function()
					return Facts.building({ typeId = "drill", tier = 1, speed = 1000, digs = "sunstone_ore" })
				end,
				function()
					return { state = "buy", price = price, level = 2, gives = words, why = nil }
				end,
				nil,
				function()
					return false
				end
			)
		end, gui)
		local found: { [string]: any } = {}
		for _, instance in ui.inside(gui) do
			local name = instance.Name
			if name == "Buttons" or name == "Gives" or name == "Price" then
				found[name] = instance
			end
		end
		for _, instance in ui.inside(found.Buttons) do
			if instance.Name == "Title" then
				found.Title = instance
			end
		end
		for _, instance in found.Title.Parent:GetChildren() do
			if instance.Name == "Icon" then
				found.Arrow = instance
			end
		end
		return found
	end

	it("wraps its words and grows, and never cuts or shrinks them", function()
		local parts = cardSaying("30 → 60/min", "touch", 30)
		expect(parts.Buttons.Size.Y.Offset).toBe(62)
		expect(parts.Gives.Text).toBe("30 → 60/min")
		expect(parts.Gives.TextSize).toBe(PHONE)
		parts = cardSaying("120 → 240/min 120 → 240/min", "touch", 30)
		expect(parts.Buttons.Size.Y.Offset).toBe(62 + PHONE)
		expect(parts.Gives.TextWrapped).toBe(true)
		expect(parts.Gives.TextSize).toBe(PHONE)
		expect(tostring(parts.Gives.TextTruncate) == "Enum.TextTruncate.AtEnd").toBe(false)
	end)

	it("draws the price as big as Upgrade, and moves the arrow and the words to make room for it", function()
		local function look(input: string, price: number): any
			local parts = cardSaying("120 → 240/min", input, price)
			expect(parts.Price.TextSize).toBe(parts.Title.TextSize)
			expect(parts.Gives.Position.X.Offset).toBe(parts.Title.Position.X.Offset)
			return { arrow = parts.Arrow.Visible, words = parts.Title.Position.X.Offset }
		end
		expect(look("touch", 320_000)).toEqual({ arrow = true, words = 42 })
		expect(look("mouse", 30)).toEqual({ arrow = true, words = 68 })
		expect(look("mouse", 320_000)).toEqual({ arrow = false, words = 34 })
	end)
end)
