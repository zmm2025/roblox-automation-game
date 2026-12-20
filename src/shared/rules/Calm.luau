--!strict
-- Keeps a player's surprises apart: their own meteor, their Hyper Veins, and the banner of a server event. A new player
-- gets none of them while they lay their first line, and after that there is time between any two. Plain data, so the
-- tests run it under Lune.

local Content = require("../content/Content")

-- One player's: when their last surprise started, and when the last server event ended. On os.clock().
export type State = { lastAt: number, eventEndedAt: number }

-- What is about to start.
export type Kind = "meteor" | "vein" | "event"

-- Only what Calm needs of a player's progress.
type Progress = { deepest: number, recores: number, layers: { { quest: number } } }

local Calm = {}

function Calm.new(): State
	return { lastAt = -math.huge, eventEndedAt = -math.huge }
end

-- Whether a player is still new: they haven't claimed layer 1's quest that ends it, on their first time through.
function Calm.isNew(progress: Progress): boolean
	local tuning = Content.events.calm
	local first = progress.layers[1]
	return progress.recores == 0 and progress.deepest == 1 and first ~= nil and first.quest <= tuning.quest
end

-- Whether something may start for a player now.
function Calm.canStart(state: State, now: number, kind: Kind): boolean
	local tuning = Content.events.calm
	if now - state.lastAt < tuning.gapSeconds then
		return false
	end
	return kind ~= "vein" or now - state.eventEndedAt >= tuning.veinAfterEventSeconds
end

-- Something started for the player.
function Calm.started(state: State, now: number)
	state.lastAt = now
end

-- A server event ended.
function Calm.eventEnded(state: State, now: number)
	state.eventEndedAt = now
end

return Calm
