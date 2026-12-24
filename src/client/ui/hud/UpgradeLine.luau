--!strict
-- What is on the Upgrade button of the card that says what something is (see InspectCard): a key, an arrow, "Upgrade"
-- with the price at the other end, and a line under it. The price is always PRICE_GAP or more from "Upgrade": by touch
-- there is no key, so everything starts further left, and where that isn't enough the arrow goes. The line under it is
-- never cut or drawn smaller: it goes on to another line and the button grows. Pure, so that it can be tested. In
-- design pixels.
--   UpgradeLine.place({ title = 75, price = 53, hasPause = true, hasKey = true }) --> { wordsAt = 34, room = 168 }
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
UpgradeLine.ARROW = 42
-- Between the key and the words, where there is no arrow.
UpgradeLine.KEY_GAP = 8
-- "Upgrade" and the price, and the least room between them.
UpgradeLine.TITLE_TEXT = 22
UpgradeLine.PRICE_GAP = 8
-- How tall "Upgrade" and the price are, and under them the first line of words.
UpgradeLine.TITLE = 27
UpgradeLine.FIRST = 22
-- The words' size on a computer. InspectCard draws them bigger on a phone.
UpgradeLine.TEXT = 15
-- Text is drawn at a whole number of pixels high, so small text can come out this much wider than it measures.
UpgradeLine.TEXT_SLACK = 1.06

-- How wide "Upgrade" and the price are, 0 for no price, and whether there is a Pause button and a key.
export type Widths = { title: number, price: number, hasPause: boolean, hasKey: boolean }

-- Where the arrow starts, or nil for none, and the words; and how wide the words may be.
export type Place = { arrowAt: number?, wordsAt: number, room: number }

function UpgradeLine.place(widths: Widths): Place
	local inside = UpgradeLine.ROOM - 2 * UpgradeLine.EDGE
	if widths.hasPause then
		inside -= UpgradeLine.PAUSE + UpgradeLine.GAP
	end
	local left = if widths.hasKey then UpgradeLine.KEY else 0
	local needs = widths.title * UpgradeLine.TEXT_SLACK
	if widths.price > 0 then
		needs += UpgradeLine.PRICE_GAP + widths.price * UpgradeLine.TEXT_SLACK
	end
	local withArrow = left + UpgradeLine.ARROW
	if needs <= inside - withArrow then
		return { arrowAt = left, wordsAt = withArrow, room = inside - withArrow }
	end
	local words = if widths.hasKey then left + UpgradeLine.KEY_GAP else left
	return { arrowAt = nil, wordsAt = words, room = inside - words }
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
