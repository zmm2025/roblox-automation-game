--!strict
-- Buildings growing as they're placed and shrinking as they're removed.

local BuildingModel = require(script.Parent.BuildingModel)
local Motion = require(script.Parent.Motion)

type Pop = { drawn: BuildingModel.BuildingModel, startedAt: number, out: boolean }

local Pops = {}

-- More than this at once would be a whole factory appearing, which is better done without.
local MOST = 60

local pops: { Pop } = {}

local function start(drawn: BuildingModel.BuildingModel, out: boolean): boolean
	if #pops >= MOST then
		return false
	end
	table.insert(pops, { drawn = drawn, startedAt = os.clock(), out = out })
	return true
end

function Pops.placed(drawn: BuildingModel.BuildingModel)
	if start(drawn, false) then
		BuildingModel.scale(drawn, Motion.popIn(0))
	end
end

-- Destroys the model when it's done.
function Pops.removed(drawn: BuildingModel.BuildingModel)
	if not start(drawn, true) then
		BuildingModel.destroy(drawn)
	end
end

-- Whether a model is being scaled, so nothing else should move its parts.
function Pops.has(drawn: BuildingModel.BuildingModel): boolean
	for _, pop in pops do
		if pop.drawn == drawn then
			return true
		end
	end
	return false
end

function Pops.frame(now: number)
	for i = #pops, 1, -1 do
		local pop = pops[i]
		local t = (now - pop.startedAt) / (if pop.out then Motion.POP_OUT_SECONDS else Motion.POP_IN_SECONDS)
		if t < 1 and not pop.drawn.destroyed then
			BuildingModel.scale(pop.drawn, if pop.out then Motion.popOut(t) else Motion.popIn(t))
		else
			if pop.out then
				BuildingModel.destroy(pop.drawn)
			else
				BuildingModel.scale(pop.drawn, 1)
			end
			pops[i] = pops[#pops]
			pops[#pops] = nil
		end
	end
end

function Pops.stop()
	for _, pop in pops do
		BuildingModel.destroy(pop.drawn)
	end
	table.clear(pops)
end

return Pops
