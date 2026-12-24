--!strict
-- Hyper Veins. Every few minutes one ore node on a player's plot glows for a minute: each hit on it gives three times
-- the ore, and the fifth overcharges every Drill and machine on that floor. Anyone may hit it, and a neighbour who does
-- helps its owner towards the overcharge.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Content = require(ReplicatedStorage.Shared.content.Content)
local EconomyService = require(script.Parent.EconomyService)
local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
local Fresh = require(script.Parent.Parent.sim.Fresh)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Mining = require(ReplicatedStorage.Shared.rules.Mining)
local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local Reach = require(ReplicatedStorage.Shared.Reach)
local SimService = require(script.Parent.Parent.sim.SimService)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

type Owner = {
	veins: Mining.Veins,
	-- Which of its floor's nodes the active vein is.
	node: number?,
	-- The floor that is overcharged, until when on os.clock().
	overcharge: { floor: number, endsAt: number }?,
}

local STEP_SECONDS = 0.5

local VeinService = {}

local owners: { [Player]: Owner } = {}

-- Seconds on os.clock() as a time on the server's clock, which the clients share.
local function serverTime(at: number): number
	return workspace:GetServerTimeNow() + at - os.clock()
end

local function positionOf(player: Player): Vector3?
	local character = player.Character
	local root = character and character.PrimaryPart
	return root and root.Position
end

local function hasOre(floor: number): boolean
	local def = Content.floors[floor]
	local nodes: { Types.NodeDef } = if def then def.nodes else {}
	for _, node in nodes do
		if Lookup.items[node.item].kind == "ore" then
			return true
		end
	end
	return false
end

-- Where a vein may come: the floor the owner is on, if it's theirs and has ore, or else their deepest that does.
local function floorsFor(player: Player, plotIndex: number): { number }
	local unlocked = math.min(PlotService.getUnlocked(plotIndex), #Content.floors)
	local position = positionOf(player)
	if position then
		local onPlot, floor = WorldConfig.locate(position)
		if onPlot == plotIndex and floor and floor <= unlocked and hasOre(floor) then
			return { floor }
		end
	end
	for floor = unlocked, 1, -1 do
		if hasOre(floor) then
			return { floor }
		end
	end
	return {}
end

local function tellVein(plotIndex: number, owner: Owner, to: Player?)
	local vein = owner.veins.active
	if vein == nil or owner.node == nil then
		return
	end
	local message = {
		kind = "Vein",
		plot = plotIndex,
		floor = vein.floor,
		node = owner.node,
		endsAt = serverTime(vein.endsAt),
		hits = math.min(vein.hits, 255),
	}
	if to then
		Net.WorldEvent.fire(to, message :: any)
	else
		Net.WorldEvent.fireAll(message :: any)
	end
end

local function tellOvercharge(plotIndex: number, owner: Owner, helper: string?, to: Player?)
	local overcharge = owner.overcharge
	if overcharge == nil then
		return
	end
	local message = {
		kind = "Overcharge",
		plot = plotIndex,
		floor = overcharge.floor,
		endsAt = serverTime(overcharge.endsAt),
		helper = helper,
	}
	if to then
		Net.WorldEvent.fire(to, message :: any)
	else
		Net.WorldEvent.fireAll(message :: any)
	end
end

local function endVein(plotIndex: number, owner: Owner)
	owner.veins.active = nil
	owner.node = nil
	Net.WorldEvent.fireAll({ kind = "VeinEnded", plot = plotIndex } :: any)
end

local function endOvercharge(plotIndex: number, owner: Owner)
	local overcharge = owner.overcharge
	if overcharge then
		owner.overcharge = nil
		Net.WorldEvent.fireAll({ kind = "Overcharge", plot = plotIndex, floor = overcharge.floor, endsAt = 0 } :: any)
	end
end

-- `forced` starts one even where it would wait: for testing.
local function step(player: Player, owner: Owner, now: number, forced: boolean?)
	local data, plotIndex = PlayerData.get(player), PlotService.getPlot(player)
	if data == nil or plotIndex == nil then
		return
	end
	local unlocked = PlotService.getUnlocked(plotIndex)
	-- After a Recore, nothing stays on a floor that was just shut.
	local vein = owner.veins.active
	if vein and vein.floor > unlocked then
		endVein(plotIndex, owner)
	end
	local overcharge = owner.overcharge
	if overcharge and now >= overcharge.endsAt then
		endOvercharge(plotIndex, owner)
	end

	-- Required here, as EventService needs this through MiningService. A vein waits while a server event runs, for a
	-- new player, and for one who had something else just now.
	local events = require(script.Parent.EventService) :: any
	local busy = not forced and (events.isRunning() or not events.mayStartVein(player))
	local change = Mining.stepVeins(owner.veins, now, floorsFor(player, plotIndex), data.progress.veinRate, busy)
	if change and change.kind == "VeinStarted" then
		events.veinStarted(player)
		owner.node = table.find(Content.floors[change.vein.floor].nodes, change.vein.node)
		tellVein(plotIndex, owner)
	elseif change and change.kind == "VeinEnded" then
		endVein(plotIndex, owner)
	end
end

-- For other services ---------------------------------------------------------------------------------------------------

-- Whether a node of a plot is its Hyper Vein now.
function VeinService.isVein(plotIndex: number, floor: number, node: number): boolean
	local owner = PlotService.getOwner(plotIndex)
	local state = owner and owners[owner]
	local vein = state and state.veins.active
	return state ~= nil and vein ~= nil and vein.floor == floor and state.node == node
end

-- Whether a player standing at `position` can reach a node on someone else's plot: only their Hyper Vein.
function VeinService.canHelp(plotIndex: number, floor: number, node: number, position: Vector3): boolean
	-- A client may name any number.
	if plotIndex < 1 or plotIndex > WorldConfig.PLOT_COUNT then
		return false
	elseif not VeinService.isVein(plotIndex, floor, node) then
		return false
	end
	local def = Content.floors[floor].nodes[node]
	local pickaxe = Content.handTools.pickaxe
	return Reach.toNode(plotIndex, floor, def, position) <= pickaxe.reachStuds + pickaxe.reachToleranceStuds
end

-- Counts a hit that landed on a plot's Hyper Vein, by its owner or anyone else. The fifth overcharges the floor.
function VeinService.hit(plotIndex: number, hitter: Player)
	local player = PlotService.getOwner(plotIndex)
	local owner = player and owners[player]
	local vein = owner and owner.veins.active
	if player == nil or owner == nil or vein == nil then
		return
	end
	-- Players in tests have no display name.
	local helper = if hitter ~= player then (hitter :: any).DisplayName or hitter.Name else nil
	if helper then
		Net.WorldEvent.fire(player, { kind = "Helped", player = helper } :: any)
	end
	if Mining.hitVein(vein) then
		local buildings: { Types.BuildingInfo } = {}
		SimService.world():forEachBuilding(plotIndex, function(building)
			table.insert(buildings, building)
		end)
		local tick = SimService.world():tick(plotIndex)
		SimService.issue(plotIndex, Mining.overcharge(buildings, vein.floor, tick))
		local seconds = Content.handTools.hyperVein.overchargeSeconds
		owner.overcharge = { floor = vein.floor, endsAt = os.clock() + seconds }
		EconomyService.markBoosted(player, seconds)
		tellOvercharge(plotIndex, owner, helper)
	end
	tellVein(plotIndex, owner)
end

-- Starts a Hyper Vein on a player's plot now, if they haven't one. For testing.
function VeinService.begin(player: Player): boolean
	local owner = owners[player]
	if owner == nil or owner.veins.active then
		return false
	end
	owner.veins.nextAt = os.clock()
	step(player, owner, os.clock(), true)
	return owner.veins.active ~= nil
end

-- What a player's Hyper Vein is doing, for tests.
function VeinService.state(player: Player): any
	local owner = owners[player]
	if owner == nil then
		return nil
	end
	local vein = owner.veins.active
	return {
		nextIn = owner.veins.nextAt - os.clock(),
		count = owner.veins.count,
		vein = if vein then { floor = vein.floor, node = owner.node, hits = vein.hits } else nil,
		overcharge = if owner.overcharge
			then { floor = owner.overcharge.floor, left = owner.overcharge.endsAt - os.clock() }
			else nil,
	}
end

local sinceStepped = 0

function VeinService.init()
	PlayerData.loaded:Connect(function(player)
		owners[player] = { veins = Mining.newVeins(Fresh.number(), os.clock()), node = nil }
		-- Everyone else's, to see.
		for other, state in owners do
			local plotIndex = PlotService.getPlot(other)
			if other ~= player and plotIndex then
				tellVein(plotIndex, state, player)
				tellOvercharge(plotIndex, state, nil, player)
			end
		end
	end)
	-- A Recore empties the plot, and the overcharge goes with the Drills and machines it was on.
	SimService.plotReset:Connect(function(plotIndex)
		local player = PlotService.getOwner(plotIndex)
		local owner = player and owners[player]
		if owner then
			endOvercharge(plotIndex, owner)
		end
	end)
	PlayerData.released:Connect(function(player)
		local owner = owners[player]
		owners[player] = nil
		local plotIndex = PlotService.getPlot(player)
		if owner and owner.veins.active and plotIndex then
			endVein(plotIndex, owner)
		end
	end)
end

function VeinService.start()
	RunService.Heartbeat:Connect(FrameProbe.wrap("veins", function(dt)
		sinceStepped += dt
		if sinceStepped < STEP_SECONDS then
			return
		end
		sinceStepped = 0
		local now = os.clock()
		for player, owner in owners do
			step(player, owner, now)
		end
	end))
end

return VeinService
