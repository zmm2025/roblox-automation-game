--!strict
-- The player's side of what the game remembers about how they play (rules/Remembered): the server sends it as they
-- arrive, and gets it back a moment after it changes, to save.
--   Remembered.isTold("travel")          -- had that tip already, this visit or an earlier one
--   Remembered.tell("travel")
--   Remembered.onArrived(function() ... end)   -- each time the server sends it, which is as they arrive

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
local onArrive: { () -> () } = {}

local function changed()
	sendAt = os.clock() + Remembered.SEND_SECONDS
end

-- Whether the server has sent it yet.
function Remembered.isLoaded(): boolean
	return loaded
end

-- Calls back each time the server sends it: as the player arrives, and again if their save is loaded again.
function Remembered.onArrived(callback: () -> ())
	table.insert(onArrive, callback)
end

-- Whether a note or tip has been said once, done or tapped away.
function Remembered.isTold(id: string): boolean
	return Rules.isTold(state, id)
end

function Remembered.tell(id: string)
	-- A tip with a key of its own, such as one for each boosted recipe, isn't kept: the server would drop it.
	if Rules.isSayable(id) and not Rules.isTold(state, id) and #state.told < Rules.MOST_TOLD then
		table.insert(state.told, id)
		changed()
	end
end

-- What has been told, in the order it was.
function Remembered.told(): { string }
	return state.told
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
				changed()
			end
		end
		loaded = true
		for _, callback in onArrive do
			task.spawn(callback)
		end
	end)
	RunService.Heartbeat:Connect(function()
		if sendAt and os.clock() >= sendAt and loaded then
			sendAt = nil
			Net.SetRemembered.fire(Rules.clean(state))
		end
	end)
end

return Remembered
