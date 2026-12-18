--!strict
-- When the guide says what Steps and Leads want said. They say what would help now; this keeps it from nagging:
--   - A suggestion (a patient step) waits until the player has stopped for a while, and goes away as soon as they do
--     anything. One to spend on more of something (a `once` step) is made at most once a quest.
--   - One step at a time: while the player is doing what the guide asked for, with the part it asked for in hand or a
--     belt being dragged, it doesn't switch to something else. After they build something, the next step waits a beat.
--   - "Not now": a step left on screen while the player gets on with other things goes quiet, and comes back only once
--     they stop for a while.
-- A press on the quest card (`forced`) shows whatever there is at once. No Roblox APIs, so the tests run it under Lune.

local Steps = require("./Steps")

export type Input = {
	now: number,
	-- What Steps or Leads want said.
	step: Steps.Step?,
	-- Changes whenever the player does anything at all: mining, building, opening things.
	acts: string,
	-- Changes when they do something other than mine: build, pick a part, open or close something.
	busy: string,
	-- How many times they have built or removed something.
	built: number,
	-- The part in hand while building, and whether a belt is being dragged.
	held: string?,
	dragging: boolean,
	-- What a once-a-quest suggestion is once for.
	quest: string,
	forced: boolean,
}

export type Pace = {
	update: (self: Pace, input: Input) -> Steps.Step?,
	-- The step on screen, if any.
	current: Steps.Step?,
}

local Pace = {}

-- How long the player does nothing before a suggestion, or a step that went quiet, shows.
Pace.PATIENCE_SECONDS = 8
-- How long a step stays while the player gets on with other things, before it goes quiet.
Pace.IGNORED_SECONDS = 20
-- How many other things they do in that time to count as getting on with them.
Pace.IGNORED_ACTS = 2
-- The pause after building something before the next step.
Pace.BEAT_SECONDS = 1

local function keyOf(step: Steps.Step?): string?
	if step == nil then
		return nil
	end
	return `{step.id} {step.pick} {step.anchor} {step.target} {step.part}`
end

function Pace.new(): Pace
	local acts, actedAt = "", -math.huge
	local busy, busyCount = "", 0
	local built, builtAt = -1, -math.huge
	local currentKey: string?, currentAt, currentBuilt = nil, 0, 0
	local quietKey: string? = nil
	local used: { [string]: boolean } = {}

	local pace = { current = nil } :: any

	local function set(step: Steps.Step?, now: number, quest: string)
		local key = keyOf(step)
		if key ~= currentKey then
			currentKey, currentAt, currentBuilt, busyCount = key, now, built, 0
			if step and step.once then
				used[`{quest} {step.id}`] = true
			end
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
		end
		local part = Steps.partOf(current)
		return part ~= nil
			and input.held == part
			and input.built == currentBuilt
			and (want == nil or Steps.partOf(want) ~= part)
	end

	function pace.update(_self: Pace, input: Input): Steps.Step?
		local now = input.now
		if input.acts ~= acts then
			acts, actedAt = input.acts, now
		end
		if input.busy ~= busy then
			busy, busyCount = input.busy, busyCount + 1
		end
		if input.built ~= built then
			if built >= 0 then
				builtAt = now
			end
			built = input.built
		end
		local stalled = now - actedAt >= Pace.PATIENCE_SECONDS

		local want = input.step
		local key = keyOf(want)
		if want and not input.forced then
			if want.once and key ~= currentKey and used[`{input.quest} {want.id}`] then
				want = nil
			elseif want.patient then
				-- Up until they do something, or only once they have stopped.
				local isUp = key == currentKey and actedAt <= currentAt
				if not isUp and not stalled then
					want = nil
				end
			end
			key = keyOf(want)
		end

		if key ~= currentKey and not input.forced and holds(input, want) then
			return pace.current
		end
		if want and key ~= currentKey and not input.forced and now - builtAt < Pace.BEAT_SECONDS then
			set(nil, now, input.quest)
			return nil
		end
		if want and key == quietKey then
			if stalled or input.forced then
				quietKey = nil
			else
				set(nil, now, input.quest)
				return nil
			end
		elseif want then
			-- Something else to say: whatever went quiet can come back as it was.
			quietKey = nil
		end
		if
			want
			and key == currentKey
			and not input.forced
			and now - currentAt >= Pace.IGNORED_SECONDS
			and busyCount >= Pace.IGNORED_ACTS
			and not stalled
		then
			quietKey = key
			set(nil, now, input.quest)
			return nil
		end
		set(want, now, input.quest)
		return want
	end

	return pace
end

return Pace
