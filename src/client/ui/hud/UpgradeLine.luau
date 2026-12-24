--!strict
-- The line under "Upgrade" on the card that says what something is (see InspectCard): how much room it has beside the
-- Pause button, how many lines its words take, and how tall that makes the button. Its words are never cut or drawn
-- smaller: they go on to another line and the button grows. Pure, so that it can be tested. In design pixels.
--   UpgradeLine.lines({ 30, 14, 50 }, 5, 134) --> 1
--   UpgradeLine.height(1, 18) --> 62

local UpgradeLine = {}

-- The card, and the room inside its edges.
UpgradeLine.CARD = 300
UpgradeLine.ROOM = UpgradeLine.CARD - 20
-- The button with one line under "Upgrade": as tall as a finger needs on a phone, where the card is drawn smaller.
UpgradeLine.BUTTON = 62
-- The Pause button beside it, and the gap between them.
UpgradeLine.PAUSE = 52
UpgradeLine.GAP = 6
-- The room inside the button's left and right edges, for each.
UpgradeLine.EDGE = 10
-- The key at the button's left, then the arrow, and then the words.
UpgradeLine.KEY = 26
UpgradeLine.WORDS_AT = UpgradeLine.KEY + 42
-- "Upgrade" and the price, and under them the first line of words.
UpgradeLine.TITLE = 27
UpgradeLine.FIRST = 22
-- The words' size on a computer. InspectCard draws them bigger on a phone.
UpgradeLine.TEXT = 15
-- Text is drawn at a whole number of pixels high, so small text can come out this much wider than it measures.
UpgradeLine.TEXT_SLACK = 1.06

-- How wide the words may be.
function UpgradeLine.room(hasPause: boolean): number
	local button = UpgradeLine.ROOM - (if hasPause then UpgradeLine.PAUSE + UpgradeLine.GAP else 0)
	return button - 2 * UpgradeLine.EDGE - UpgradeLine.WORDS_AT
end

-- How many lines the words take, broken between them as Roblox does it. Takes how wide each word and a space are.
function UpgradeLine.lines(words: { number }, space: number, room: number): number
	local count, at = 1, 0
	for index, word in words do
		local wide = word * UpgradeLine.TEXT_SLACK
		local beside = at + space * UpgradeLine.TEXT_SLACK + wide
		if index == 1 then
			at = wide
		elseif beside <= room then
			at = beside
		else
			count += 1
			at = wide
		end
	end
	return count
end

-- How tall the button is around so many lines of text of a size.
function UpgradeLine.height(lines: number, textSize: number): number
	return UpgradeLine.BUTTON + (lines - 1) * textSize
end

return UpgradeLine
