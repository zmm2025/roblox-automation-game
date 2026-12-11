--!strict
-- Buildings growing as they're placed, spinning as they're upgraded, and shrinking as they're removed.

local BuildingModel = require(script.Parent.BuildingModel)
local Motion = require(script.Parent.Motion)

type Pop = { drawn: BuildingModel.BuildingModel, startedAt: number, kind: "in" | "out" | "upgrade" }

local Pops = {}

-- More than this at once would be a whole factory appearing, which is better done without.
local MOST = 60

local SECONDS: { [string]: number } = {
	["in"] = Motion.POP_IN_SECONDS,
	out = Motion.POP_OUT_SECONDS,
	upgrade = Motion.UPGRADE_SECONDS,
}

local pops: { Pop } = {}

local function start(drawn: BuildingModel.BuildingModel, kind: "in" | "out" | "upgrade"): boolean
	if #pops >= MOST then
		return false
	end
	table.insert(pops, { drawn = drawn, startedAt = os.clock(), kind = kind })
	return true
end

function Pops.placed(drawn: BuildingModel.BuildingModel)
	if start(drawn, "in") then
		BuildingModel.scale(drawn, Motion.popIn(0))
	end
end

function Pops.upgraded(drawn: BuildingModel.BuildingModel)
	start(drawn, "upgrade")
end

-- Destroys the model when it's done.
function Pops.removed(drawn: BuildingModel.BuildingModel)
	if not start(drawn, "out") then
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
		local t = (now - pop.startedAt) / SECONDS[pop.kind]
		if t < 1 and not pop.drawn.destroyed then
			if pop.kind == "upgrade" then
				BuildingModel.scale(pop.drawn, Motion.upgrade(t))
			else
				BuildingModel.scale(pop.drawn, if pop.kind == "out" then Motion.popOut(t) else Motion.popIn(t))
			end
		else
			if pop.kind == "out" then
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
