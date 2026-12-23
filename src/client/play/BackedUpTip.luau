--!strict
-- Teaches clearing a Belt, once: the first time a run of Belts into a machine on the player's plot has stayed full for
-- a while though the machine works flat out (see BackedUp), a tip says how to clear it. Clearing a Belt counts as
-- doing it. Once shown or done, it's remembered for good (state/Remembered).

local BackedUp = require("./BackedUp")
local Kinds = require(script.Parent.Parent.factory.Kinds)
local Machines = require(script.Parent.Parent.factory.Machines)
local SimClient = require(script.Parent.Parent.sim.SimClient)
local Remembered = require("../state/Remembered")
local Store = require("../state/Store")
local Tips = require("../state/Tips")

local BackedUpTip = {}

BackedUpTip.ID = "belt_backed_up"
-- How often it looks, in seconds.
local LOOK_SECONDS = 1

local state = BackedUp.new()
local told = false

-- What the machines on the player's plot are doing now, of those near enough to be watched.
local function look(): { BackedUp.Seen }
	local seen: { BackedUp.Seen } = {}
	local plotIndex = SimClient.localPlot()
	if plotIndex == nil or not SimClient.isSubscribed(plotIndex) then
		return seen
	end
	local world = SimClient.world()
	world:forEachBuilding(plotIndex, function(building)
		if Kinds.of[building.typeId] ~= "machine" then
			return
		end
		local watch = Machines.watchOf(plotIndex, building.id)
		if watch == nil then
			return
		end
		table.insert(seen, {
			id = building.id,
			full = world:fedFull(plotIndex, building.id),
			busy = watch.busy,
			stopped = watch.reason ~= nil,
		})
	end)
	return seen
end

-- The player cleared a Belt: the tip has done its job, and goes if it is up.
function BackedUpTip.cleared()
	told = true
	Remembered.tell(BackedUpTip.ID)
	Tips.done(BackedUpTip.ID)
	Tips.done(`{BackedUpTip.ID}_touch`)
	Tips.done(`{BackedUpTip.ID}_gamepad`)
end

-- The words for how the player plays.
local function tipId(): string
	local mode = Store.inputMode()
	return if mode == "touch" or mode == "gamepad" then `{BackedUpTip.ID}_{mode}` else BackedUpTip.ID
end

function BackedUpTip.start()
	task.spawn(function()
		while not told do
			task.wait(LOOK_SECONDS)
			if Remembered.isTold(BackedUpTip.ID) then
				told = true
			elseif BackedUp.step(state, look(), os.clock()) then
				told = true
				Tips.show(tipId())
				Remembered.tell(BackedUpTip.ID)
			end
		end
	end)
end

return BackedUpTip
