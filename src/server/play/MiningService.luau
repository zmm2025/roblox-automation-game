--!strict
-- The pickaxe and the backpack. Each client swings its own pickaxe and says what it hit, and this decides what comes of
-- it. Walking up to something that sells empties the backpack.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Content = require(ReplicatedStorage.Shared.content.Content)
local EconomyService = require(script.Parent.EconomyService)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Mining = require(ReplicatedStorage.Shared.rules.Mining)
local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local ProgressService = require(script.Parent.ProgressService)
local Reach = require(ReplicatedStorage.Shared.Reach)
local SimService = require(script.Parent.Parent.sim.SimService)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local TokenBucket = require(script.Parent.Parent.sim.TokenBucket)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)

type Miner = {
	tools: Mining.State,
	limit: TokenBucket.TokenBucket,
	swings: number,
}

-- Something that sells: its floor and its first cell.
type Seller = { floor: number, x: number, z: number }

local SELL_SECONDS = 0.25
-- A player's attribute that goes up by one with each swing, so that other players' clients can show it.
local SWINGS = "PickaxeSwings"

local MiningService = {}

local miners: { [Player]: Miner } = {}

local function positionOf(player: Player): Vector3?
	local character = player.Character
	local root = character and character.PrimaryPart
	return root and root.Position
end

-- How many of a plot's floors are open and have anything on them.
local function floorsOf(plotIndex: number): number
	return math.min(PlotService.getUnlocked(plotIndex), #Content.floors)
end

local function tellBackpack(player: Player)
	local miner, data = miners[player], PlayerData.get(player)
	if miner and data then
		local count = Mining.bagCount(miner.tools)
		Net.Backpack.fire(player, { count = count, capacity = Upgrades.slots(data.upgrades) })
	end
end

-- Mining --------------------------------------------------------------------------------------------------------------

-- The node a player says they hit, if they could have.
local function nodeFor(player: Player, floor: number, index: number): Types.NodeDef?
	local plotIndex, position = PlotService.getPlot(player), positionOf(player)
	if plotIndex == nil or position == nil or floor < 1 or floor > floorsOf(plotIndex) then
		return nil
	end
	local node = Content.floors[floor].nodes[index]
	local pickaxe = Content.handTools.pickaxe
	local reach = pickaxe.reachStuds + pickaxe.reachToleranceStuds
	if node and Reach.toNode(plotIndex, floor, node, position) <= reach then
		return node
	end
	return nil
end

local function mine(player: Player, floor: number, index: number)
	local miner, data = miners[player], PlayerData.get(player)
	if miner == nil or data == nil or not miner.limit:take(os.clock()) then
		return
	end
	local node = nodeFor(player, floor, index)
	if node == nil then
		return
	end
	-- A mixed vein gives what its cycle has next.
	local hit = Mining.hit(miner.tools, os.clock(), node.item, data.upgrades, nil, (node :: any).cycle)
	if hit.kind == "TooSoon" then
		return
	end
	miner.swings += 1
	player:SetAttribute(SWINGS, miner.swings)
	Net.MineResult.fire(player, { floor = floor, node = index, hit = hit :: any })
	if hit.kind == "Ore" or hit.kind == "Gem" then
		tellBackpack(player)
		ProgressService.discover(player, { [hit.item] = { [Lookup.PLAIN] = 1 } })
	end
end

-- Selling -------------------------------------------------------------------------------------------------------------

-- Something that sells within reach of a position.
local function sellerNear(plotIndex: number, position: Vector3): Seller?
	local range = Content.handTools.backpack.sellRangeStuds
	local core = Content.core
	for floor = 1, floorsOf(plotIndex) do
		if Reach.toRect(plotIndex, floor, core, position) <= range then
			return { floor = floor, x = core.x, z = core.z }
		end
	end
	local found: { Seller } = {}
	SimService.world():forEachBuilding(plotIndex, function(building)
		local def = Lookup.buildings[building.typeId]
		if def.kind == "seller" then
			local width, depth = Grid.size(def.width, def.depth, building.rot)
			local rect = { x = building.x, z = building.z, width = width, depth = depth }
			if Reach.toRect(plotIndex, building.floor, rect, position) <= range then
				table.insert(found, { floor = building.floor, x = building.x, z = building.z })
			end
		end
	end)
	return found[1]
end

local function sell(player: Player, miner: Miner)
	local plotIndex, position = PlotService.getPlot(player), positionOf(player)
	local seller = plotIndex and position and sellerNear(plotIndex, position)
	if not seller then
		return
	end
	local counts = Mining.sell(miner.tools)
	local items = {}
	for item, variants in counts do
		table.insert(items, { item = item, count = variants[Lookup.PLAIN] })
	end
	local cash = EconomyService.sellByHand(player, counts)
	Net.BagSold.fire(player, { cash = cash, items = items, floor = seller.floor, x = seller.x, z = seller.z })
	tellBackpack(player)
end

local sinceSold = 0

local function step(dt: number)
	sinceSold += dt
	if sinceSold < SELL_SECONDS then
		return
	end
	sinceSold = 0
	for player, miner in miners do
		if next(miner.tools.bag) then
			sell(player, miner)
		end
	end
end

-- For testing. Puts items in a player's backpack.
function MiningService.fill(player: Player, item: string, count: number)
	local miner = miners[player]
	if miner then
		miner.tools.bag[item] = (miner.tools.bag[item] or 0) + count
		tellBackpack(player)
	end
end

-- What is in a player's backpack. Don't change it.
function MiningService.bag(player: Player): { [string]: number }
	local miner = miners[player]
	return if miner then miner.tools.bag else {}
end

function MiningService.init()
	PlayerData.loaded:Connect(function(player)
		miners[player] = {
			tools = Mining.new(math.random(0, 2 ^ 31 - 1)),
			limit = TokenBucket.new(SyncConfig.MINE_LIMIT, os.clock()),
			swings = 0,
		}
		tellBackpack(player)
	end)
	EconomyService.upgraded:Connect(tellBackpack)
	PlayerData.released:Connect(function(player)
		miners[player] = nil
	end)
end

function MiningService.start()
	Net.MineHit.on(function(player, message)
		mine(player, message.floor, message.node)
	end)
	RunService.Heartbeat:Connect(step)
end

return MiningService
