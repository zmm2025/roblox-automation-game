--!strict
-- The pickaxe and the backpack. Each client swings its own pickaxe and says what it hit, and this decides what comes of
-- it. Walking up to something that sells empties the backpack. A node on someone else's plot can only be hit while it is
-- their Hyper Vein, which VeinService keeps.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Content = require(ReplicatedStorage.Shared.content.Content)
local EconomyService = require(script.Parent.EconomyService)
local EventPay = require(ReplicatedStorage.Shared.rules.EventPay)
local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
local Fresh = require(script.Parent.Parent.sim.Fresh)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local Mining = require(ReplicatedStorage.Shared.rules.Mining)
local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local ProgressService = require(script.Parent.ProgressService)
local Reach = require(ReplicatedStorage.Shared.Reach)
local RecoreService = require(script.Parent.RecoreService)
local SimService = require(script.Parent.Parent.sim.SimService)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local TokenBucket = require(script.Parent.Parent.sim.TokenBucket)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local VeinService = require(script.Parent.VeinService)

type Miner = {
	tools: Mining.State,
	limit: TokenBucket.TokenBucket,
	swings: number,
	-- What is in the backpack that an event brought, by event: meteor ore. Its part of a sale is the event's.
	fromEvent: { [string]: { [string]: number } },
}

-- Something that sells: its floor and its first cell.
type Seller = { floor: number, x: number, z: number }

local SELL_SECONDS = 0.25
-- A player's attribute that goes up by one with each swing, so that other players' clients can show it.
local SWINGS = "PickaxeSwings"

local MiningService = {}

local miners: { [Player]: Miner } = {}

-- Told the cash an event's things earned in a sale: see MiningService.onEventCash.
local eventCash: ((player: Player, event: string, cash: number) -> ())? = nil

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

-- Counts a swing that landed, so that everyone sees it, and tells the player what it put in their backpack.
local function landed(player: Player, miner: Miner, hit: Mining.Hit)
	miner.swings += 1
	player:SetAttribute(SWINGS, miner.swings)
	if hit.kind == "Ore" or hit.kind == "Gem" then
		tellBackpack(player)
		ProgressService.discover(player, { [hit.item] = { [Lookup.PLAIN] = 1 } })
	end
end

-- A hit on a node: on the player's own plot, or with `plot`, on someone else's Hyper Vein.
local function mine(player: Player, floor: number, index: number, plot: number?)
	local miner, data = miners[player], PlayerData.get(player)
	if miner == nil or data == nil or not miner.limit:take(os.clock()) then
		return
	end
	local own = PlotService.getPlot(player)
	local node: Types.NodeDef?, plotIndex: number? = nil, own
	if plot == nil or plot == own then
		node = nodeFor(player, floor, index)
	else
		local position = positionOf(player)
		if position and VeinService.canHelp(plot, floor, index, position) then
			node, plotIndex = Content.floors[floor].nodes[index], plot
		end
	end
	if node == nil or plotIndex == nil then
		return
	end
	local isVein = VeinService.isVein(plotIndex, floor, index)
	-- Which gems a geode can hold depends on the recipes unlocked.
	miner.tools.recipes = data.progress.recipes
	-- A mixed vein gives what its cycle has next.
	local hit = Mining.hit(miner.tools, os.clock(), node.item, data.upgrades, isVein, (node :: any).cycle)
	if hit.kind == "TooSoon" then
		return
	end
	Net.MineResult.fire(player, {
		floor = floor,
		node = index,
		hit = hit :: any,
		plot = if plotIndex ~= own then plotIndex else nil,
	})
	landed(player, miner, hit)
	-- Even with a full backpack, it counts towards the overcharge.
	if isVein then
		VeinService.hit(plotIndex, player)
	end
end

-- A hit on something that isn't a node, such as a meteor. `strike` decides what it does with the player's pickaxe and
-- backpack, and the hit doesn't count if it says TooSoon. What it puts in the backpack is `event`'s, when it is sold.
-- Returns the hit, or nil if it didn't count.
function MiningService.strike(
	player: Player,
	strike: (tools: Mining.State, levels: Upgrades.Levels) -> Mining.Hit,
	event: string?
): Mining.Hit?
	local miner, data = miners[player], PlayerData.get(player)
	if miner == nil or data == nil or not miner.limit:take(os.clock()) then
		return nil
	end
	miner.tools.recipes = data.progress.recipes
	local hit = strike(miner.tools, data.upgrades)
	if hit.kind == "TooSoon" then
		return nil
	end
	landed(player, miner, hit)
	local got: any = hit
	if event and (got.kind == "Ore" or got.kind == "Gem") then
		local carried = miner.fromEvent[event] or {}
		miner.fromEvent[event] = carried
		carried[got.item] = (carried[got.item] or 0) + (got.count or 1)
	end
	return hit
end

-- Says who to tell when what an event put in a backpack is sold, and what it earned.
function MiningService.onEventCash(tell: (player: Player, event: string, cash: number) -> ())
	eventCash = tell
end

-- A player's pickaxe and backpack, for prizes that roll gems. Nil if they have none.
function MiningService.toolsOf(player: Player): Mining.State?
	local miner, data = miners[player], PlayerData.get(player)
	if miner and data then
		miner.tools.recipes = data.progress.recipes
	end
	return if miner then miner.tools else nil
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
	for event, carried in miner.fromEvent do
		local fromEvent: Types.Counts = {}
		for item, count in carried do
			local sold = counts[item] and counts[item][Lookup.PLAIN] or 0
			if sold > 0 then
				fromEvent[item] = { [Lookup.PLAIN] = math.min(count, sold) }
			end
		end
		local share = EventPay.share(cash, fromEvent, counts)
		if share > 0 and eventCash then
			eventCash(player, event, share)
		end
	end
	table.clear(miner.fromEvent)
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

-- For testing. Puts items in a player's backpack, as many as asked even past its size, so that a test can sell more than
-- a bagful at once.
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
			tools = Mining.new(0, Fresh.number),
			limit = TokenBucket.new(SyncConfig.MINE_LIMIT, os.clock()),
			swings = 0,
			fromEvent = {},
		}
		tellBackpack(player)
	end)
	EconomyService.upgraded:Connect(tellBackpack)
	-- A Recore resets cash and the Bigger Bag, so it empties the backpack too, or what's in it would be more than it
	-- holds and sell into the new run.
	RecoreService.recored:Connect(function(player)
		local miner = miners[player]
		if miner then
			Mining.sell(miner.tools)
			table.clear(miner.fromEvent)
			tellBackpack(player)
		end
	end)
	PlayerData.released:Connect(function(player)
		miners[player] = nil
	end)
end

function MiningService.start()
	Net.MineHit.on(function(player, message)
		mine(player, message.floor, message.node, message.plot)
	end)
	RunService.Heartbeat:Connect(FrameProbe.wrap("mining", step))
end

return MiningService
