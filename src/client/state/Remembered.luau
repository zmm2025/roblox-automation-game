--!strict
-- The player's side of what the game remembers about how they play (rules/Remembered): the server sends it as they
-- arrive, and gets it back a moment after it changes, to save.
--   Remembered.isTold("travel")          -- had that tip already, this visit or an earlier one
--   Remembered.tell("travel")
--   Remembered.onLoaded(function() ... end)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Net)
local Rules = require(ReplicatedStorage.Shared.rules.Remembered)

local Remembered = {}

-- How long after the last change it is sent, so that a burst of changes goes as one.
Remembered.SEND_SECONDS = 2

local state = Rules.new()
local loaded = false
local sendAt: number? = nil
local onLoad: { () -> () } = {}

local function changed()
	sendAt = os.clock() + Remembered.SEND_SECONDS
end

-- Whether the server has sent it yet.
function Remembered.isLoaded(): boolean
	return loaded
end

-- Calls back once it's here, or at once if it is.
function Remembered.onLoaded(callback: () -> ())
	if loaded then
		task.spawn(callback)
	else
		table.insert(onLoad, callback)
	end
end

-- Whether a note or tip has been said once, done or tapped away.
function Remembered.isTold(id: string): boolean
	return Rules.isTold(state, id)
end

function Remembered.tell(id: string)
	if not Rules.isTold(state, id) and #state.told < Rules.MOST_TOLD then
		table.insert(state.told, id)
		changed()
	end
end

-- The Build bar's buildings, slot by slot, as it last had them: empty when not known.
function Remembered.hotbar(): { string }
	return state.hotbar
end

function Remembered.setHotbar(ids: { string })
	if table.concat(ids, " ") ~= table.concat(state.hotbar, " ") then
		state.hotbar = Rules.clean({ hotbar = ids }).hotbar
		changed()
	end
end

-- The floor they were last on, or nil when it isn't known.
function Remembered.floor(): number?
	return if state.floor > 0 then state.floor else nil
end

function Remembered.setFloor(floor: number)
	if floor ~= state.floor then
		state.floor = floor
		changed()
	end
end

-- Call once.
function Remembered.start()
	Net.Remembered.on(function(message)
		-- Anything already told this visit is kept, as it may have come before this did.
		local told = state.told
		state = Rules.clean(message)
		for _, id in told do
			if not Rules.isTold(state, id) then
				table.insert(state.told, id)
			end
		end
		loaded = true
		for _, callback in onLoad do
			task.spawn(callback)
		end
		table.clear(onLoad)
	end)
	RunService.Heartbeat:Connect(function()
		if sendAt and os.clock() >= sendAt and loaded then
			sendAt = nil
			Net.SetRemembered.fire(Rules.clean(state))
		end
	end)
end

return Remembered
