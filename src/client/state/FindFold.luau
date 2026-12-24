--!strict
-- The cards for rare finds, among the cards that wait for the notices' place at the bottom of the screen, so that they
-- never pile up. What a player finds while they are away is one card once there is a Golden or better among it: the best
-- of it, and how many more there were. For a player who is there, no more than MOST_WAITING wait behind the card that
-- is up: what is past that goes into the last of them in the same way. Shiny finds that wait together are one card with
-- a count, as ever. Every find is counted on some card, and cards for anything else keep their place. Pure, so the
-- tests run it under Lune. What a card says is Store's.
--   local change = FindFold.add(cards, true, { variant = "golden", rank = 50, worth = 8, away = true, ticket = 4 }, say)

-- A card in line; one with no `variant` isn't a find's. `rank` is what its variant multiplies a price by, and `worth`
-- what its item is worth. `count` is how many finds it stands for, and `mixed` whether they are more than a run of
-- Shiny finds: then it shows the best of them. `away` is whether all of them came while the player was away.
export type Card = {
	variant: string?,
	item: string?,
	icon: string?,
	ticket: number?,
	rank: number?,
	worth: number?,
	count: number?,
	mixed: boolean?,
	away: boolean?,
	[any]: any,
}

-- What a new find does to the card that is up: it steps back into line behind the find, or it now says something else.
export type Change = "aside" | "changed"

local FindFold = {}

-- The most cards of finds waiting behind the one that is up.
FindFold.MOST_WAITING = 3

local SHINY = "shiny"

local function isBetter(a: Card, b: Card): boolean
	local rankA, rankB = a.rank or 0, b.rank or 0
	if rankA ~= rankB then
		return rankA > rankB
	end
	return (a.worth or 0) > (b.worth or 0)
end

-- One card for all that two stand for. `say` puts its words on it.
local function merge(a: Card, b: Card, say: (Card) -> ()): Card
	local isRun = a.variant == SHINY and b.variant == SHINY
	local card: Card = table.clone(if not isRun and isBetter(b, a) then b else a)
	card.count = (a.count or 1) + (b.count or 1)
	card.mixed = not isRun
	card.away = a.away == true and b.away == true
	card.ticket = math.min(a.ticket or 0, b.ticket or 0)
	if isRun and a.item ~= b.item then
		card.icon = "sparkle"
	end
	say(card)
	return table.freeze(card)
end

-- Folds what waits past the most, from the back of the line. The card at the front is up, or about to be.
local function limit(cards: { Card }, say: (Card) -> ())
	local waiting = {}
	for index = 2, #cards do
		if cards[index].variant then
			table.insert(waiting, index)
		end
	end
	while #waiting > FindFold.MOST_WAITING do
		local last = table.remove(waiting) :: number
		local into = waiting[#waiting]
		cards[into] = merge(cards[into], cards[last], say)
		table.remove(cards, last)
	end
end

-- Puts a find in line. `isUp` is whether the first card is up now. A Golden or better goes ahead of what waits, and a
-- card up that isn't a find's makes way for it; a Shiny waits its turn. `say` is called on a card that now stands for
-- more finds, to put its words on it.
function FindFold.add(cards: { Card }, isUp: boolean, find: Card, say: (Card) -> ()): Change?
	if find.variant == SHINY then
		if find.away then
			-- With what else came while they were away, if that is on a card of its own already.
			for index, card in cards do
				if card.away and card.variant and card.variant ~= SHINY then
					cards[index] = merge(card, find, say)
					return if isUp and index == 1 then "changed" else nil
				end
			end
		end
		for index = if isUp then 2 else 1, #cards do
			if cards[index].variant == SHINY then
				cards[index] = merge(cards[index], find, say)
				return nil
			end
		end
		table.insert(cards, find)
		limit(cards, say)
		return nil
	end

	if find.away then
		-- All that came while they were away, the card that is up too.
		for index = #cards, if isUp then 2 else 1, -1 do
			if cards[index].away then
				find = merge(cards[index], find, say)
				table.remove(cards, index)
			end
		end
		if isUp and cards[1].away then
			cards[1] = merge(cards[1], find, say)
			return "changed"
		end
	end
	if isUp and cards[1].variant == nil then
		-- Back in line, behind the find.
		table.insert(cards, 1, find)
		limit(cards, say)
		return "aside"
	end
	-- After the find that is up, if one is, and ahead of everything else.
	table.insert(cards, if isUp then 2 else 1, find)
	limit(cards, say)
	return nil
end

return FindFold
