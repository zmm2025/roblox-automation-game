--!strict
-- Which goes next in the notices' place at the bottom of the screen: a toast, or a card for a find or a reward. First
-- come, first shown: each toast and each card takes a ticket as it is queued, and the lower ticket goes first, so a
-- toast never waits for a card that came after it. Two go out of turn. A warning answers something the player just did,
-- so it shows at once, and a card that is up steps aside for it, its time standing still, and comes back after it. A
-- Golden or better find's card goes with the camera's look at the find. Shiny finds that wait together fold into one
-- card with a count. Pure, so the tests run it under Lune.
--   NoticeOrder.next({ ticket = 4 }, { ticket = 2 }) --> "card"

-- The first toast or card waiting: its ticket, and whether it goes out of turn (a warning, or a Golden or better find).
export type Head = { ticket: number, urgent: boolean? }
export type Next = "toast" | "card"

local NoticeOrder = {}

-- Which of the two waiting goes first.
function NoticeOrder.next(toast: Head?, card: Head?): Next?
	if toast and toast.urgent then
		return "toast"
	elseif card and card.urgent then
		return "card"
	elseif toast and card then
		return if toast.ticket < card.ticket then "toast" else "card"
	end
	return if toast then "toast" elseif card then "card" else nil
end

-- Whether the first toast waiting shows now. `cardUp` is whether a card has the place; `card` is the first card waiting
-- behind it, if any.
function NoticeOrder.toastGoes(toast: Head, card: Head?, cardUp: boolean): boolean
	if toast.urgent then
		return true
	end
	return not cardUp and NoticeOrder.next(toast, card) == "toast"
end

-- Whether the first card waiting shows now. `toastUp` is whether a toast is up; `toast` is the first toast waiting.
-- `newUp` is whether a card for something new ("New item!") is up: a card waits for it rather than cutting it off, as
-- the two share the place, unless it is a Golden or better find's, which goes with the camera.
function NoticeOrder.cardGoes(card: Head, toast: Head?, toastUp: boolean, newUp: boolean?): boolean
	if card.urgent then
		return true
	end
	return not toastUp and not newUp and NoticeOrder.next(toast, card) == "card"
end

-- Where a new find folds in, if it does: a Shiny joins a Shiny card that waits (from `from` on, past the one that is
-- up), so a run of them is one card with a count rather than a card each.
function NoticeOrder.foldAt(cards: { any }, from: number, variant: string): number?
	if variant ~= "shiny" then
		return nil
	end
	for index = from, #cards do
		if cards[index].variant == "shiny" then
			return index
		end
	end
	return nil
end

return NoticeOrder
