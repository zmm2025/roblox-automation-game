--!strict
-- When the quest card's step changes. Steps says what the step is now; this keeps it steady:
--   - While the player is doing what the step asked for, with the part it asked for in hand or a belt being dragged, it
--     doesn't switch to something else.
--   - After they build something, the next step waits a beat, so it doesn't flash past.
-- Nothing else changes it: not moving about, not looking away, not other things they do. No Roblox APIs, so the tests
-- run it under Lune.

local Steps = require("./Steps")

export type Input = {
	now: number,
	-- What Steps or Leads say the step is.
	step: Steps.Step?,
	-- How many times they have built or removed something.
	built: number,
	-- The part in hand while building, and whether a belt is being dragged.
	held: string?,
	dragging: boolean,
}

export type Pace = {
	update: (self: Pace, input: Input) -> Steps.Step?,
	-- The step on screen, if any.
	current: Steps.Step?,
}

local Pace = {}

-- The pause after building something before the next step.
Pace.BEAT_SECONDS = 1

-- What makes a step the same one.
function Pace.keyOf(step: Steps.Step?): string?
	if step == nil then
		return nil
	end
	return `{step.id} {step.pick} {step.anchor} {step.target} {step.part} {step.at}`
end

function Pace.new(): Pace
	local built, builtAt = -1, -math.huge
	local currentKey: string?, currentBuilt = nil, 0

	local pace = { current = nil } :: any

	local function set(step: Steps.Step?)
		local key = Pace.keyOf(step)
		if key ~= currentKey then
			currentKey, currentBuilt = key, built
		end
		pace.current = step
	end

	-- Whether what is on screen stays, instead of `want`: the player is in the middle of doing it.
	local function holds(input: Input, want: Steps.Step?): boolean
		local current = pace.current :: Steps.Step?
		if current == nil then
			return false
		elseif input.dragging then
			return true
		elseif want and want.id == current.id then
			-- The same thing to do, a stage further on: with its part in hand, it no longer says how to pick it.
			return false
		end
		local part = Steps.partOf(current)
		return part ~= nil
			and input.held == part
			and input.built == currentBuilt
			and (want == nil or Steps.partOf(want) ~= part)
	end

	function pace.update(_self: Pace, input: Input): Steps.Step?
		local now = input.now
		if input.built ~= built then
			if built >= 0 then
				builtAt = now
			end
			built = input.built
		end
		local want = input.step
		local key = Pace.keyOf(want)
		if key ~= currentKey and holds(input, want) then
			return pace.current
		end
		if want and key ~= currentKey and now - builtAt < Pace.BEAT_SECONDS then
			set(nil)
			return nil
		end
		set(want)
		return want
	end

	return pace
end

return Pace
