--!strict
-- What the Core Quest's card is at: the one answer that both of its forms read, the full card and the slim one while
-- building, so that they can never say different things. A claim is answered with a celebration that lasts
-- DONE_SECONDS, and only then does the next quest come. If that one is met already, its own goal shows for GOAL_SECONDS,
-- with its bar full, before its Claim: two claims in a row never look like one that failed. Store keeps the time. Pure,
-- so the tests run it under Lune.
--   QuestCard.phase({ claimable = true }, "done") --> "done"

-- What an order says of itself: see state/Orders.
export type Order = { claimable: boolean?, ready: boolean?, recore: boolean?, [any]: any }

-- What the card is in the middle of, after a claim: the celebration, or showing the goal of a next quest that is met.
export type Beat = "done" | "goal"

-- "goal" while there is something to do, "claim" once the player can claim it, "done" while a claim is celebrated,
-- "down" when the way to the next layer waits to be opened, and "recore" when that takes a Recore.
export type Phase = "goal" | "claim" | "done" | "down" | "recore"

local QuestCard = {}

-- How long a claimed quest is celebrated. The next one comes as it ends.
QuestCard.DONE_SECONDS = 1.7
-- How long the goal of a quest that is met already shows, before its Claim.
QuestCard.GOAL_SECONDS = 1.2

function QuestCard.phase(order: Order?, beat: Beat?): Phase
	if order and beat == "done" then
		return "done"
	elseif order == nil then
		return "goal"
	elseif order.recore then
		return "recore"
	elseif order.ready then
		return "down"
	elseif order.claimable and beat ~= "goal" then
		return "claim"
	end
	return "goal"
end

-- Whether it waits for a press: a claim, the way down, or a Recore.
function QuestCard.waits(phase: Phase): boolean
	return phase == "claim" or phase == "down" or phase == "recore"
end

-- What comes after the celebration, once `order` is on the card.
function QuestCard.after(order: Order?): Beat?
	return if order and order.claimable then "goal" else nil
end

return QuestCard
