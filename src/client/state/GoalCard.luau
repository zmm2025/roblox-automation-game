--!strict
-- A card in the notices that says one goal of a Core Quest is done, and what is next, can wait a long time for a player
-- who is away (see Presence). Meanwhile the quest goes on: the factory can meet the next goal too, and once the player
-- is back they can claim it. The card must never point at a goal that is no longer the one under way. Pure, so the
-- tests run it under Lune.
--   GoalCard.fate({ layer = 3, quest = 4, part = 1 }, { layer = 3, quest = 4, part = 2, met = true })  --> "noNext"

-- The goal a card is about: the quest, and which of its goals was done.
export type About = { layer: number, quest: number, part: number }
-- How the player's quests stand now.
export type Now = { layer: number, quest: number, part: number, met: boolean }

-- "keep" as it is; "noNext", which leaves what was done and what it paid but not what was next, since that is done too
-- or no longer next; or "drop", for a quest that is over and claimed.
export type Fate = "keep" | "noNext" | "drop"

local GoalCard = {}

function GoalCard.fate(about: About, now: Now): Fate
	if now.layer ~= about.layer or now.quest ~= about.quest then
		return "drop"
	end
	-- A message from before the goal was done can still arrive after the card: that isn't news.
	if now.met or now.part > about.part + 1 then
		return "noNext"
	end
	return "keep"
end

-- A card's lines without the one that says what is next.
export type Line = { icon: string, text: string, next: boolean? }

function GoalCard.withoutNext(parts: { Line }): { Line }
	local kept: { Line } = {}
	for _, part in parts do
		if not part.next then
			table.insert(kept, part)
		end
	end
	return kept
end

return GoalCard
