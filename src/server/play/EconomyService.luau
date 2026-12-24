--!strict
-- Everyone's cash, Sparks and Core Shards. Pays for what plots and players sell, and charges for buildings and upgrades.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local BuildPolicy = require(script.Parent.Parent.sim.BuildPolicy)
local Content = require(ReplicatedStorage.Shared.content.Content)
local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
local Friends = require(script.Parent.Friends)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Net = require(ServerScriptService.Net)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local Prices = require(ReplicatedStorage.Shared.rules.Prices)
local Progress = require(ReplicatedStorage.Shared.rules.Progress)
local Signal = require(ReplicatedStorage.Packages.Signal)
local SimService = require(script.Parent.Parent.sim.SimService)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local TokenBucket = require(script.Parent.Parent.sim.TokenBucket)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Vault = require(ReplicatedStorage.Shared.rules.Vault)
local Wallet = require(ReplicatedStorage.Shared.rules.Wallet)

type Event<T...> = {
	Fire: (self: any, T...) -> (),
	Connect: (self: any, handler: (T...) -> ()) -> { Disconnect: (self: any) -> () },
}

type Message = { cash: number, cashPerSecond: number, sparks: number, shards: number, lifetime: number }

type Account = {
	rate: Wallet.Rate,
	buying: TokenBucket.TokenBucket,
	-- What the player was last told.
	sent: Message?,
	-- How many more times to raise their lanes.
	raising: number,
	-- Until when, on os.clock(), something speeds their factory up for a while.
	boostedUntil: number,
	-- Until when what it earns isn't the offline rate: a little longer, for the goods still on its belts.
	leftOutUntil: number,
	-- What build requests have cost since the last tick, less what they paid back: how much more the factory would sell
	-- for than it did then.
	spent: number,
	-- The Friend Boost the player was last told of, and how many friends made it. Nil before the first time.
	friendBoost: number?,
	friends: number,
}

local TICK_SECONDS = 1 / Grid.TICKS_PER_SECOND
-- How many more times to raise lanes after buying an upgrade, SyncConfig.PLAYER_SECONDS apart.
local RAISES = 2
-- The most levels one request can buy.
local MOST_AT_ONCE = Upgrades.MOST_AT_ONCE

local EconomyService = {}

-- Why an upgrade can't be bought.
EconomyService.Reason = table.freeze({
	Ok = "Ok",
	RateLimited = "RateLimited",
	CannotAfford = "CannotAfford",
	-- It comes from a quest, or goes on sale after one.
	NotUnlocked = "NotUnlocked",
	MaxedOut = "MaxedOut",
})

-- Fires with (player, counts, byHand) when their factory or they themselves have sold something, after it's paid for.
-- `byHand` is set when the player carried it to the seller.
EconomyService.sold = (Signal.new() :: any) :: Event<Player, Types.Counts, boolean>
-- Fires with (player, id) when they get a level of an upgrade.
EconomyService.upgraded = (Signal.new() :: any) :: Event<Player, string>

local accounts: { [Player]: Account } = {}

-- Selling -------------------------------------------------------------------------------------------------------------

local function boosts(player: Player, data: PlayerData.Data): Wallet.Boosts
	return { friends = Friends.count(player), levels = data.upgrades }
end

-- What the factory would sell for, or 0 if nothing in it can earn.
local function worthOf(plotIndex: number): number
	local layout = SimService.layout(plotIndex) :: { any }
	return if Vault.canEarn(layout) then Prices.refundAll(layout, Prices.count(layout)) else 0
end

-- Tells the offline rate what the factory would sell for, if that has changed since the last tick.
local function settle(account: Account, plotIndex: number?)
	local spent, rate = account.spent, account.rate
	account.spent = 0
	if plotIndex == nil or not SimService.hasPlot(plotIndex) or (rate.worth and spent == 0) then
		return
	end
	local now = os.clock()
	if rate.worth and rate.worth > 0 and spent > 0 then
		-- What a building costs is what it would sell for.
		Wallet.standing(rate, now, rate.worth + spent)
		return
	end
	local worth = worthOf(plotIndex)
	if rate.worth == nil then
		-- As they arrived, before anything they have already done.
		Wallet.standing(rate, now, math.max(worth - spent, 0))
	end
	Wallet.standing(rate, now, worth)
end

local function payForSales(plotIndex: number, stats: Types.Stats)
	local player = PlotService.getOwner(plotIndex)
	local account = player and accounts[player]
	local data = player and PlayerData.get(player)
	if player == nil or account == nil or data == nil then
		return
	end
	settle(account, plotIndex)
	local _, steady = Wallet.earn(data.wallet, stats.soldCount, boosts(player, data))
	local now = os.clock()
	local share = Wallet.madeSince(account.rate, stats.produced, stats.soldCount)
	Wallet.record(account.rate, now, steady, TICK_SECONDS, now < account.leftOutUntil, share)
	if next(stats.soldCount) then
		EconomyService.sold:Fire(player, stats.soldCount, false)
	end
end

-- Pays for what a player carried to a seller. Returns the cash paid.
function EconomyService.sellByHand(player: Player, counts: Types.Counts): number
	local data = PlayerData.get(player)
	if data == nil then
		return 0
	end
	local paid = Wallet.earn(data.wallet, counts, boosts(player, data))
	EconomyService.sold:Fire(player, counts, true)
	return paid
end

-- Rewards -------------------------------------------------------------------------------------------------------------

-- Something speeds a player's factory up for so many seconds from now: a Hyper Vein's overcharge or an event. What it
-- earns meanwhile, and just after, still shows, but doesn't count towards the offline rate.
function EconomyService.markBoosted(player: Player, seconds: number)
	local account = accounts[player]
	if account then
		local endsAt = os.clock() + seconds
		account.boostedUntil = math.max(account.boostedUntil, endsAt)
		account.leftOutUntil = math.max(account.leftOutUntil, endsAt + Content.tuning.boostTailSeconds)
	end
end

-- When a player's factory last stopped running fast, or will: 0 if it never has.
function EconomyService.boostedUntil(player: Player): number
	local account = accounts[player]
	return if account then account.boostedUntil else 0
end

-- What a player's factory earns a second now, as the HUD shows it.
function EconomyService.cashPerSecond(player: Player): number
	local account = accounts[player]
	return if account then Wallet.liveRate(account.rate, os.clock()) else 0
end

-- Both must be whole.
function EconomyService.giveCash(player: Player, amount: number)
	local data = PlayerData.get(player)
	if data then
		Wallet.add(data.wallet, amount)
	end
end

function EconomyService.giveSparks(player: Player, amount: number)
	local data = PlayerData.get(player)
	if data then
		data.wallet.sparks += amount
	end
end

-- Spending ------------------------------------------------------------------------------------------------------------

-- What a build request costs. Below zero pays back.
local function priceOf(_player: Player, changes: { BuildPolicy.Change }): number
	local total = 0
	for _, change in changes do
		local typeId, floor, tier = change.typeId, change.floor, change.tier
		if change.kind == "Place" then
			total += Prices.place(typeId, floor, change.owned) + Prices.upgrades(typeId, floor, tier)
		elseif change.kind == "Remove" then
			total -= Prices.refund(typeId, floor, change.owned, tier)
		else
			total += Prices.upgrades(typeId, floor, tier) - Prices.upgrades(typeId, floor, change.fromTier or 1)
		end
	end
	return total
end

local function noteSpent(player: Player, amount: number)
	local account = accounts[player]
	if account then
		account.spent += amount
	end
end

local policy: BuildPolicy.Policy = {
	isUnlocked = function(player, typeId, tier)
		local data = PlayerData.get(player)
		-- Belt Speed unlocks the lanes' tiers.
		local needed = if Upgrades.isLane(typeId) then 1 else tier
		return data ~= nil and Progress.isUnlocked(data.progress, typeId, needed)
	end,
	fixedTier = function(player, typeId)
		local data = PlayerData.get(player)
		return if data and Upgrades.isLane(typeId) then Upgrades.placeTier(data.upgrades, typeId) else nil
	end,
	price = priceOf,
	charge = function(player, amount)
		local data = PlayerData.get(player)
		if data == nil or not Wallet.spend(data.wallet, { currency = "cash", amount = amount }) then
			return false
		end
		noteSpent(player, amount)
		return true
	end,
	refund = function(player, amount)
		local data = PlayerData.get(player)
		if data then
			Wallet.giveBack(data.wallet, amount)
			noteSpent(player, -amount)
		end
	end,
}

-- Brings a player's lanes up to their Belt Speed.
local function raiseLanes(player: Player)
	local data, plotIndex = PlayerData.get(player), PlotService.getPlot(player)
	if data == nil or plotIndex == nil then
		return
	end
	local buildings: { Types.BuildingInfo } = {}
	SimService.world():forEachBuilding(plotIndex, function(building)
		if Upgrades.isLane(building.typeId) then
			table.insert(buildings, building)
		end
	end)
	for _, command in Upgrades.beltCommands(data.upgrades, buildings) do
		SimService.issue(plotIndex, command)
	end
end

-- Pays for and takes the next level of an upgrade. Returns a Reason.
local function buyLevel(data: PlayerData.Data, id: string): string
	local Reason = EconomyService.Reason
	if data.upgrades[id] == nil then
		return Reason.NotUnlocked
	elseif Upgrades.next(data.upgrades, id) == nil then
		return Reason.MaxedOut
	end
	local price = Upgrades.price(data.upgrades, id)
	if price == nil or not Upgrades.isOnSale(data.upgrades, id, data.progress) then
		return Reason.NotUnlocked
	elseif not Wallet.spend(data.wallet, price) then
		return Reason.CannotAfford
	end
	Upgrades.raise(data.upgrades, id)
	return Reason.Ok
end

-- Buys levels of an upgrade, one after another at their own prices, until `most` are bought or the next can't be.
-- Returns how many were bought, and the Reason it stopped, which is Ok when it got to `most`.
function EconomyService.buyUpgrades(player: Player, id: string, most: number): (number, string)
	local data, account = PlayerData.get(player), accounts[player]
	if data == nil or account == nil then
		return 0, EconomyService.Reason.NotUnlocked
	end
	local count, reason = 0, EconomyService.Reason.Ok
	while count < most do
		reason = buyLevel(data, id)
		if reason ~= EconomyService.Reason.Ok then
			break
		end
		count += 1
	end
	if count > 0 then
		raiseLanes(player)
		-- Again in a moment, for any that were about to be placed.
		account.raising = RAISES
		EconomyService.upgraded:Fire(player, id)
	end
	return count, reason
end

-- Buys the next level of an upgrade. Returns a Reason.
function EconomyService.buyUpgrade(player: Player, id: string): string
	local _, reason = EconomyService.buyUpgrades(player, id, 1)
	return reason
end

local function answerBuy(player: Player, id: string, max: boolean)
	local account = accounts[player]
	if account == nil then
		return
	end
	local count, reason = 0, EconomyService.Reason.RateLimited
	if account.buying:take(os.clock()) then
		count, reason = EconomyService.buyUpgrades(player, id, if max then MOST_AT_ONCE else 1)
	end
	Net.UpgradeResult.fire(player, { id = id, ok = count > 0, reason = reason, count = count })
end

-- Starts measuring a player's earnings afresh, and tells them about the upgrades a Recore took back.
function EconomyService.restart(player: Player)
	local data, account = PlayerData.get(player), accounts[player]
	if data == nil or account == nil then
		return
	end
	account.rate = Wallet.newRate(os.clock(), 0)
	account.spent = 0
	data.offlineRate = 0
	data.offlineMean = 0
	data.offlineSeconds = 0
	for id in data.upgrades do
		if Upgrades.resets(id) then
			EconomyService.upgraded:Fire(player, id)
		end
	end
end

-- Telling players -------------------------------------------------------------------------------------------------------

local function tell(player: Player, account: Account, data: PlayerData.Data)
	local wallet = data.wallet
	local message: Message = {
		cash = wallet.cash,
		cashPerSecond = Wallet.liveRate(account.rate, os.clock()),
		sparks = wallet.sparks,
		shards = wallet.shards,
		lifetime = wallet.lifetime,
	}
	local sent = account.sent
	if
		sent == nil
		or sent.cash ~= message.cash
		or sent.cashPerSecond ~= message.cashPerSecond
		or sent.sparks ~= message.sparks
		or sent.shards ~= message.shards
		or sent.lifetime ~= message.lifetime
	then
		account.sent = message
		Net.Wallet.fire(player, message)
	end
end

-- Tells a player their Friend Boost when it changes, by the same rule that pays them. With one friend more than last
-- time, it says who came.
local function tellFriends(player: Player, account: Account)
	local names = Friends.names(player)
	local boost, before = Wallet.friendPermille(#names), account.friends
	account.friends = #names
	if boost ~= account.friendBoost then
		account.friendBoost = boost
		Net.FriendBoost.fire(player, {
			permille = boost,
			friend = if #names == before + 1 then names[#names] else nil,
		})
	end
end

local sinceTold = 0

local function step(dt: number)
	sinceTold += dt
	if sinceTold < SyncConfig.PLAYER_SECONDS then
		return
	end
	sinceTold = 0
	for player, account in accounts do
		local data = PlayerData.get(player)
		if data then
			tell(player, account, data)
			tellFriends(player, account)
		end
		if account.raising > 0 then
			account.raising -= 1
			raiseLanes(player)
		end
	end
end

function EconomyService.init()
	BuildPolicy.set(policy)
	SimService.statsDrained:Connect(payForSales)
	PlayerData.loaded:Connect(function(player, data)
		local now = os.clock()
		accounts[player] = {
			rate = Wallet.newRate(now, Wallet.carried(data.offlineRate, data.offlineMean, data.offlineSeconds)),
			buying = TokenBucket.new(SyncConfig.BUY_LIMIT, now),
			sent = nil,
			raising = 0,
			boostedUntil = 0,
			leftOutUntil = 0,
			spent = 0,
			friendBoost = nil,
			friends = 0,
		}
	end)
	PlayerData.saving:Connect(function(player, data)
		local account = accounts[player]
		if account then
			settle(account, PlotService.getPlot(player))
			data.offlineRate = Wallet.offlineRate(account.rate, os.clock())
			data.offlineMean, data.offlineSeconds = Wallet.offlineMean(account.rate, os.clock())
		end
	end)
	PlayerData.released:Connect(function(player)
		accounts[player] = nil
	end)
end

function EconomyService.start()
	Friends.start()
	Net.BuyUpgrade.on(FrameProbe.wrap("net.buyUpgrade", function(player, message)
		answerBuy(player, message.id, message.max == true)
	end))
	RunService.Heartbeat:Connect(FrameProbe.wrap("economy", step))
end

return EconomyService
