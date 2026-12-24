--!strict
-- The line under "Upgrade" on a building's card: no building at any Level has words that are cut, even beside Pause on a
-- 667 x 375 phone, where they are drawn biggest for their room.

local harness = require("../../harness")
local place = require("../../place")
local uikit = require("../../uikit")

local Content = place.load("src/shared/content/Content")
local Scaling = place.load("src/client/ui/Scaling")
local UpgradeLine = place.load("src/client/ui/hud/UpgradeLine")
local UpgradeOffer = place.load("src/client/build/UpgradeOffer")

local describe, it, expect = harness.describe, harness.it, harness.expect

-- How wide each letter of the line's font, Builder Sans ExtraBold, is, in thousandths of its size, and how tall a line of
-- it is by the same measure: Roblox's TextSize is that height. From the font that comes with Roblox.
-- stylua: ignore
local WIDTHS: { [string]: number } = {
	[" "] = 250, ["0"] = 660, ["1"] = 436, ["2"] = 601, ["3"] = 593, ["4"] = 645, ["5"] = 610, ["6"] = 627, ["7"] = 546,
	["8"] = 651, ["9"] = 627, ["%"] = 929, ["+"] = 526, ["/"] = 447, ["→"] = 730, U = 705, c = 542, e = 581, f = 433,
	h = 620, i = 284, k = 571, l = 284, m = 898, n = 620, o = 601, r = 436, s = 510, t = 422,
}
local LINE = 1260

local function wide(text: string, size: number): number
	local total = 0
	for _, code in utf8.codes(text) do
		local width = WIDTHS[utf8.char(code)]
		assert(width, `no width for "{utf8.char(code)}" in "{text}"`)
		total += width
	end
	return total * size / LINE
end

local function linesOf(text: string, size: number, room: number): number
	local words = {}
	for _, word in string.split(text, " ") do
		table.insert(words, wide(word, size))
	end
	return UpgradeLine.lines(words, wide(" ", size), room)
end

-- The words' size on a phone and on a computer: see hud/InspectCard.
local PHONE, COMPUTER = math.ceil(UpgradeLine.TEXT * 1.2), UpgradeLine.TEXT

-- Every line the button can have.
local function everyLine(): { string }
	local list = {}
	for _, def in Content.buildings do
		for tier = 1, #def.tiers - 1 do
			for _, isUnlocked in { true, false } do
				local offer = UpgradeOffer.of({
					typeId = def.id,
					tier = tier,
					levels = #def.tiers,
					price = 100,
					nextUnlocked = isUnlocked,
					cash = 100,
				})
				if offer then
					table.insert(list, if isUnlocked then offer.gives else offer.why)
				end
			end
		end
	end
	return list
end

describe("UpgradeLine", function()
	it("has room beside Pause for every building's every Level on one line, at the size a phone draws it", function()
		expect(Scaling.compute(667, 375, true).compact).toBe(true)
		local room = UpgradeLine.room(true)
		local lines = everyLine()
		-- The Drill, Forge, Geode Cracker, Crafter and Generator, from two Levels each, unlocked and not.
		expect(#lines >= 20).toBe(true)
		for _, text in lines do
			for _, size in { PHONE, COMPUTER } do
				if linesOf(text, size, room) ~= 1 or wide(text, size) * UpgradeLine.TEXT_SLACK > room then
					error(`"{text}" is {wide(text, size)} wide at {size}, in {room}`)
				end
			end
		end
	end)

	it("takes another line for words that are too long, and the button grows by it", function()
		local room = UpgradeLine.room(true)
		expect(linesOf("120 → 240/min", PHONE, room)).toBe(1)
		expect(linesOf("120 → 240/min 120 → 240/min", PHONE, room)).toBe(2)
		expect(linesOf("120 → 240/min 120 → 240/min 120 → 240/min", PHONE, room)).toBe(3)
		expect(UpgradeLine.height(1, PHONE)).toBe(62)
		expect(UpgradeLine.height(2, PHONE)).toBe(62 + PHONE)
	end)

	it("has more room with no Pause button", function()
		expect(UpgradeLine.room(false) - UpgradeLine.room(true)).toBe(58)
	end)
end)

describe("the Upgrade button on the card", function()
	-- A card on a phone whose button says something: its row of buttons, and the line under "Upgrade".
	local function cardSaying(words: string): (any, any)
		local ui = uikit.new({
			["src/shared/Assets.luau"] = {
				has = function()
					return false
				end,
			},
		})
		ui.services.TextService.GetTextSize = function(_, text: string, size: number): any
			local ok, width = pcall(wide, text, size)
			return { X = if ok then width else #text * size / 2, Y = size }
		end
		ui.load("src/client/ui/Viewport").compact(true)
		local InspectCard = ui.load("src/client/ui/hud/InspectCard")
		local Facts = ui.load("src/client/build/Facts")
		local gui = ui.newInstance("ScreenGui", true)
		ui.load("Packages/Vide").mount(function()
			return InspectCard(
				function()
					return Facts.building({ typeId = "drill", tier = 1, speed = 1000, digs = "sunstone_ore" })
				end,
				function()
					return { state = "buy", price = 30, level = 2, gives = words, why = nil }
				end,
				nil,
				function()
					return false
				end
			)
		end, gui)
		local buttons, line = nil, nil
		for _, instance in ui.inside(gui) do
			if instance.Name == "Buttons" then
				buttons = instance
			elseif instance.Name == "Gives" then
				line = instance
			end
		end
		return buttons, line
	end

	it("wraps its words and grows, and never cuts or shrinks them", function()
		local buttons, line = cardSaying("30 → 60/min")
		expect(buttons.Size.Y.Offset).toBe(62)
		expect(line.Text).toBe("30 → 60/min")
		expect(line.TextSize).toBe(PHONE)
		buttons, line = cardSaying("120 → 240/min 120 → 240/min")
		expect(buttons.Size.Y.Offset).toBe(62 + PHONE)
		expect(line.TextWrapped).toBe(true)
		expect(line.TextSize).toBe(PHONE)
		expect(tostring(line.TextTruncate) == "Enum.TextTruncate.AtEnd").toBe(false)
	end)
end)
