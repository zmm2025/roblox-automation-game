--!strict
-- The server's events, every ten minutes for a minute or so: Gold Rush, Overdrive, Meteor Shower and the Giant Geode.
-- Also a new player's own meteor, and telling everyone about each other's rarest finds. Factories never stop for any
-- of it, and a player can join one at any time.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Calm = require(ReplicatedStorage.Shared.rules.Calm)
local Content = require(ReplicatedStorage.Shared.content.Content)
local EconomyService = require(script.Parent.EconomyService)
local EventPay = require(ReplicatedStorage.Shared.rules.EventPay)
local FrameProbe = require(script.Parent.Parent.sim.FrameProbe)
local Fresh = require(script.Parent.Parent.sim.Fresh)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Hash = require(ReplicatedStorage.Shared.sim.Hash)
local Lookup = require(ReplicatedStorage.Shared.rules.Lookup)
local MiningService = require(script.Parent.MiningService)
local Net = require(ServerScriptService.Net)
local Placement = require(ReplicatedStorage.Shared.sim.Placement)
local PlayerData = require(script.Parent.PlayerData)
local PlotService = require(script.Parent.Parent.world.PlotService)
local ProgressService = require(script.Parent.ProgressService)
local Schedule = require(ReplicatedStorage.Shared.rules.Schedule)
local SimService = require(script.Parent.Parent.sim.SimService)
local Sources = require(ReplicatedStorage.Shared.rules.Sources)
local Strikes = require(ReplicatedStorage.Shared.rules.Strikes)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

-- Something to mine that an event brought.
type Strike = {
	id: number,
	-- The event it came with: one of Content.events.server.kinds, or "miniMeteor".
	event: string,
	-- 0 for a public ledge or the Top Level.
	plot: number,
	-- The floor or ledge's layer, or 0 on the Top Level.
	floor: number,
	x: number,
	y: number,
	z: number,
	size: number,
	item: string,
	meteor: Strikes.Meteor?,
	geode: Strikes.Geode?,
	-- Only this player may hit it: a plot's own meteors.
	owner: Player?,
	-- It goes at this time on os.clock(), if its event doesn't end first.
	endsAt: number?,
}

local STEP_SECONDS = 0.25
-- The least time between two messages about the Giant Geode's meter.
local METER_SECONDS = 0.2
-- Ids wrap round within what the network carries.
local MOST_IDS = 65_535

local EventService = {}

local schedule = Schedule.new(Fresh.number(), os.clock())
-- When each player who is here arrived, on os.clock().
local present: { [Player]: number } = {}
-- Keeps each player's surprises apart. See rules/Calm.
local calms: { [Player]: Calm.State } = {}
-- The players told about the event that is running. A new player isn't, and nor is one who just had something else.
local told: { [Player]: boolean } = {}
-- How many times a new player's own meteor has found no room.
local miniMisses: { [Player]: number } = {}
local strikes: { [number]: Strike } = {}
local lastId = 0
-- Who took part in the event running: hit one of its meteors, or the Giant Geode.
local takers: { [Player]: boolean } = {}
-- Who has been paid the Giant Geode's prize, and whether it cracked, in the event running.
local prized: { [Player]: boolean } = {}
-- The cash each player's part in the running event has earned them so far.
local earned: { [Player]: number } = {}
local cracked = false
-- The plots made to run at Overdrive's speed.
local fast: { [number]: boolean } = {}
local meterDirty: { [number]: boolean } = {}
-- Who hit the Giant Geode since its meter was last sent, by strike id.
local hittersOf: { [number]: { Strikes.Hitter } } = {}
local sinceMeter = 0
-- What drills dig up. A rare variant is found when one of these comes out with it, and not again as it is made into
-- something else.
local dug = Sources.dug

local function serverTime(at: number): number
	return workspace:GetServerTimeNow() + at - os.clock()
end

local function nameOf(player: Player): string
	-- Players in tests have no display name.
	return (player :: any).DisplayName or player.Name
end

local function positionOf(player: Player): Vector3?
	local character = player.Character
	local root = character and character.PrimaryPart
	return root and root.Position
end

-- Telling players ------------------------------------------------------------------------------------------------------

-- What a player is told about the events: the one running, unless they weren't told about it, and when the next is due.
local function scheduleMessage(player: Player?): any
	local running = schedule.running
	if running and player and not told[player] then
		running = nil
	end
	return {
		kind = "Schedule",
		event = if running then running.kind else nil,
		startedAt = if running then serverTime(running.startedAt) else 0,
		endsAt = if running then serverTime(running.endsAt) else 0,
		nextAt = serverTime(schedule.nextAt),
	}
end

-- Whether something may start for a player now: never for one who is still new, and not too soon after the last.
local function mayStart(player: Player, kind: Calm.Kind): boolean
	local data, calm = PlayerData.get(player), calms[player]
	return data ~= nil
		and calm ~= nil
		and not Calm.isNew(data.progress :: any)
		and Calm.canStart(calm, os.clock(), kind)
end

local function noteStart(player: Player)
	local calm = calms[player]
	if calm then
		Calm.started(calm, os.clock())
	end
end

-- Tells each player about the event, or not: see `told`.
local function tellSchedule()
	for player in present do
		Net.WorldEvent.fire(player, scheduleMessage(player))
	end
end

local function leftOf(strike: Strike): number
	if strike.meteor then
		return strike.meteor.needed - strike.meteor.hits
	end
	local geode = strike.geode :: Strikes.Geode
	return geode.needed - geode.hits
end

local function wired(strike: Strike): any
	return {
		id = strike.id,
		plot = strike.plot,
		floor = strike.floor,
		x = strike.x,
		y = strike.y,
		z = strike.z,
		size = strike.size,
		item = strike.item,
		left = leftOf(strike),
		needed = if strike.meteor then strike.meteor.needed else (strike.geode :: Strikes.Geode).needed,
		mini = strike.event == "miniMeteor",
		-- When it goes if it isn't mined, on the server's clock: its own time, or the event's. 0 if it doesn't.
		endsAt = if strike.endsAt
			then serverTime(strike.endsAt)
			elseif schedule.running then serverTime(schedule.running.endsAt)
			else 0,
	}
end

local function tellStrikes(list: { Strike }, all: boolean, to: Player?)
	local message = { kind = "Strikes", strikes = {}, all = all }
	for _, strike in list do
		table.insert(message.strikes, wired(strike))
	end
	if to then
		Net.WorldEvent.fire(to, message :: any)
	else
		Net.WorldEvent.fireAll(message :: any)
	end
end

local function allStrikes(): { Strike }
	local list = {}
	for _, strike in strikes do
		table.insert(list, strike)
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

local function remove(strike: Strike, mined: boolean)
	strikes[strike.id] = nil
	meterDirty[strike.id] = nil
	hittersOf[strike.id] = nil
	Net.WorldEvent.fireAll({ kind = "StrikeGone", id = strike.id, mined = mined } :: any)
end

-- Making strikes -------------------------------------------------------------------------------------------------------

local function nextId(): number
	repeat
		lastId = lastId % MOST_IDS + 1
	until strikes[lastId] == nil
	return lastId
end

local function add(strike: Strike): Strike
	strikes[strike.id] = strike
	return strike
end

-- Whether a cell of a plot's floor is empty: no building, ore node, Core or lift pad. A meteor there can't be on a
-- building or in the way of a belt.
local function freeCells(plotIndex: number, floor: number): (x: number, z: number) -> boolean
	local view = SimService.world():placement(plotIndex)
	local info = view.catalog.floors[floor]
	return function(x: number, z: number): boolean
		local key = Grid.cell(x, z)
		if WorldConfig.inRect(WorldConfig.CORE, x, z) or WorldConfig.inRect(WorldConfig.LIFT_PAD, x, z) then
			return false
		end
		return Placement.at(view, floor, x, z) == nil
			and (info == nil or (info.nodes[key] == nil and not info.blocked[key]))
	end
end

-- Meteors that land on a plot's floor, for its owner. `misses` is how many times there has been no room for them: each
-- looks at other cells.
local function meteorsOn(
	player: Player,
	plotIndex: number,
	floor: number,
	count: number,
	event: string,
	misses: number?
): { Strike }
	local item = Strikes.oreOf(floor)
	if item == nil or not SimService.hasPlot(plotIndex) then
		return {}
	end
	local made: { Strike } = {}
	local size = Content.nodeSize * WorldConfig.CELL * 0.8
	local salt = schedule.count * 64 + plotIndex * 8 + floor
	local seed = if misses then Hash.list({ schedule.seed, misses }) else schedule.seed
	for _, spot in Strikes.spots(seed, salt, count, freeCells(plotIndex, floor)) do
		local half = (Content.nodeSize - 1) / 2
		local x, y, z = WorldConfig.cellToWorldXYZ(plotIndex, floor, spot.x + half, spot.z + half)
		table.insert(
			made,
			add({
				id = nextId(),
				event = event,
				plot = plotIndex,
				floor = floor,
				x = x,
				y = y + size / 2,
				z = z,
				size = size,
				item = item,
				meteor = Strikes.newMeteor(item),
				owner = player,
			})
		)
	end
	return made
end

-- Meteors on the public ledge at a layer's depth, for anyone who has reached it.
local function meteorsOnLedge(layer: number, count: number): { Strike }
	local item = Strikes.oreOf(layer)
	if item == nil then
		return {}
	end
	local made: { Strike } = {}
	local size = Content.nodeSize * WorldConfig.CELL * 0.8
	local studs = (WorldConfig.LEDGE_APOTHEM + WorldConfig.SHAFT_APOTHEM) / 2
	for index = 1, count do
		local roll = Hash.list({ schedule.seed, schedule.count, layer, index })
		-- Somewhere along one of the six sides, away from its ends.
		local along = (roll // WorldConfig.PLOT_COUNT % 1000) / 1000 - 0.5
		local turns = roll % WorldConfig.PLOT_COUNT + along * 0.5
		local angle = turns * 2 * math.pi / WorldConfig.PLOT_COUNT
		table.insert(
			made,
			add({
				id = nextId(),
				event = "meteorShower",
				plot = 0,
				floor = layer,
				x = math.sin(angle) * studs,
				y = WorldConfig.floorY(layer) + size / 2,
				z = math.cos(angle) * studs,
				size = size,
				item = item,
				meteor = Strikes.newMeteor(item),
			})
		)
	end
	return made
end

local function startShower()
	local tuning = Content.events.meteor
	local made: { Strike } = {}
	local deepest = 0
	for player in present do
		local plotIndex = PlotService.getPlot(player)
		-- Not on the plot of a player who wasn't told.
		if plotIndex and told[player] then
			local unlocked = math.min(PlotService.getUnlocked(plotIndex), #Content.floors)
			deepest = math.max(deepest, unlocked)
			for floor = unlocked, math.max(1, unlocked - tuning.floors + 1), -1 do
				for _, strike in meteorsOn(player, plotIndex, floor, tuning.perFloor, "meteorShower") do
					table.insert(made, strike)
				end
			end
		end
	end
	for layer = 1, deepest do
		for _, strike in meteorsOnLedge(layer, tuning.perLedge) do
			table.insert(made, strike)
		end
	end
	tellStrikes(made, false)
end

local function startGeode()
	local tuning = Content.events.giantGeode
	-- On the event stage, standing on its deck.
	local x, y, z = WorldConfig.stageXYZ()
	local count = 0
	for _ in present do
		count += 1
	end
	local strike = add({
		id = nextId(),
		event = "giantGeode",
		plot = 0,
		floor = 0,
		x = x,
		y = y + Visuals.eventStage.deckStuds + tuning.sizeStuds / 2,
		z = z,
		size = tuning.sizeStuds,
		item = "geode",
		geode = Strikes.newGeode(count),
	})
	tellStrikes({ strike }, false)
end

-- Gives a new player their own meteor, once. With nowhere for it to land, it is still to come.
local function dropMini(player: Player): boolean
	local data, plotIndex = PlayerData.get(player), PlotService.getPlot(player)
	if data == nil or plotIndex == nil then
		return false
	end
	local floor = math.min(PlotService.getUnlocked(plotIndex), #Content.floors)
	local made = meteorsOn(player, plotIndex, floor, 1, "miniMeteor", miniMisses[player])
	if #made == 0 then
		miniMisses[player] = (miniMisses[player] or 0) + 1
		return false
	end
	for _, strike in made do
		strike.endsAt = os.clock() + Content.events.miniMeteor.lifeSeconds
	end
	data.progress.miniMeteor = true
	noteStart(player)
	tellStrikes(made, false)
	return true
end

-- Running an event -------------------------------------------------------------------------------------------------------

local function setSpeed(plotIndex: number, permille: number)
	if SimService.hasPlot(plotIndex) then
		SimService.issue(plotIndex, { kind = "SetSpeed", permille = permille })
	end
end

-- Overdrive's speed, once it has charged up, for every plot.
local function speedUp(running: Schedule.Running)
	local speed = Content.events.overdrive.speedPermille
	for player in present do
		local plotIndex = PlotService.getPlot(player)
		if plotIndex and not fast[plotIndex] then
			fast[plotIndex] = true
			setSpeed(plotIndex, speed)
			EconomyService.markBoosted(player, running.endsAt - os.clock())
		end
	end
end

local function slowDown()
	for plotIndex in fast do
		setSpeed(plotIndex, 1000)
	end
	table.clear(fast)
end

-- Sparks for taking part, as its own small notice: never another prize. See EventPay. A player who wasn't told of the
-- event is paid without the notice, which would thank them for what they never saw, unless they hit something in it.
local function payTakers(kind: string)
	local paid = EventPay.atEnd({
		kind = kind,
		cracked = cracked,
		sparks = Content.tuning.sparks.serverEvent,
		present = present,
		takers = takers,
		prized = prized,
	})
	for player, pay in paid do
		if PlayerData.get(player) then
			EconomyService.giveSparks(player, pay.sparks)
			if told[player] or takers[player] then
				Net.WorldEvent.fire(
					player,
					{
						kind = "Thanks",
						event = kind,
						sparks = pay.sparks,
						cash = earned[player] or 0,
						escaped = pay.escaped,
					} :: any
				)
			end
		end
	end
	table.clear(takers)
	table.clear(prized)
	table.clear(earned)
	cracked = false
end

-- A change to the schedule. A forced one, for testing, tells everyone.
local function handle(change: Schedule.Change, forced: boolean?)
	local running = change.running
	local now = os.clock()
	if change.kind == "Started" then
		table.clear(takers)
		table.clear(prized)
		table.clear(earned)
		table.clear(told)
		cracked = false
		for player in present do
			if forced or mayStart(player, "event") then
				told[player] = true
				noteStart(player)
			end
		end
		if running.kind == "meteorShower" then
			startShower()
		elseif running.kind == "giantGeode" then
			startGeode()
		end
	else
		if running.kind == "overdrive" then
			slowDown()
		end
		for _, strike in allStrikes() do
			if strike.event == running.kind then
				remove(strike, false)
			end
		end
		payTakers(running.kind)
		table.clear(told)
		for _, calm in calms do
			Calm.eventEnded(calm, now)
		end
	end
	tellSchedule()
end

-- Cash a player's part in an event earned them, told to them as it comes so it reads apart from their factory's. It
-- counts towards the event's total while that event runs.
local function credit(player: Player, event: string, cash: number)
	if cash <= 0 then
		return
	end
	local running = schedule.running
	local total = 0
	if running and running.kind == event then
		total = (earned[player] or 0) + cash
		earned[player] = total
	end
	Net.WorldEvent.fire(player, { kind = "EventCash", event = event, cash = cash, total = total } :: any)
end

-- Hitting strikes ------------------------------------------------------------------------------------------------------

local function crack(strike: Strike, geode: Strikes.Geode)
	local tuning = Content.events.giantGeode
	for player in present do
		local tools = MiningService.toolsOf(player)
		if geode.takers[player.UserId] and tools then
			local gems = Strikes.prize(tools)
			local counts: Types.Counts = {}
			for _, gem in gems do
				counts[gem] = counts[gem] or {}
				counts[gem][Lookup.PLAIN] = (counts[gem][Lookup.PLAIN] or 0) + 1
			end
			ProgressService.discover(player, counts)
			local cash = EconomyService.sellByHand(player, counts)
			EconomyService.giveSparks(player, tuning.sparks)
			prized[player] = true
			Net.WorldEvent.fire(
				player,
				{
					kind = "Prize",
					event = "giantGeode",
					sparks = tuning.sparks,
					cash = cash,
					gems = gems,
				} :: any
			)
			credit(player, "giantGeode", cash)
		end
	end
	remove(strike, true)
	cracked = true
	-- It's over for everyone: the chip and its Go go, and nobody is sent to an empty stage.
	local running = schedule.running
	if running and running.kind == "giantGeode" then
		local change = Schedule.endNow(schedule, os.clock())
		if change then
			handle(change)
		end
	end
end

-- Whether a player may hit a strike from where they stand.
local function canHit(player: Player, strike: Strike): boolean
	if strike.owner and strike.owner ~= player then
		return false
	end
	local data, position = PlayerData.get(player), positionOf(player)
	if data == nil or position == nil then
		return false
	end
	-- A ledge's meteors are for those who have reached its layer.
	if strike.plot == 0 and strike.floor > 0 and data.progress.deepest < strike.floor then
		return false
	end
	local pickaxe = Content.handTools.pickaxe
	local reach = if strike.geode then Content.events.giantGeode.reachStuds else pickaxe.reachStuds
	local dx, dy, dz = position.X - strike.x, position.Y - strike.y, position.Z - strike.z
	local studs = math.sqrt(dx * dx + dy * dy + dz * dz) - strike.size / 2
	return studs <= reach + pickaxe.reachToleranceStuds
end

local function hit(player: Player, id: number)
	local strike = strikes[id]
	if strike == nil or not canHit(player, strike) then
		return
	end
	local meteor, geode = strike.meteor, strike.geode
	local didCrack = false
	local result = MiningService.strike(player, function(tools, levels)
		if meteor then
			return Strikes.hitMeteor(meteor, tools, os.clock(), levels)
		end
		local counted, broke = Strikes.hitGeode(geode :: Strikes.Geode, player.UserId, tools, os.clock())
		didCrack = broke
		if not counted then
			return { kind = "TooSoon" }
		end
		local left = leftOf(strike)
		return { kind = "Crack", left = math.clamp(left, 0, 255) }
	end, strike.event)
	if result == nil then
		return
	end
	Net.StrikeResult.fire(player, { id = id, hit = result :: any })
	if strike.event ~= "miniMeteor" then
		takers[player] = true
	end
	if geode then
		local position = positionOf(player)
		if position then
			hittersOf[id] = hittersOf[id] or {}
			Strikes.noteHitter(hittersOf[id], player.UserId, position.X, position.Y, position.Z)
		end
	end
	if meteor and Strikes.isMinedOut(meteor) then
		remove(strike, true)
	elseif geode and didCrack then
		crack(strike, geode)
	else
		meterDirty[id] = true
	end
end

-- Keeping things tidy ----------------------------------------------------------------------------------------------------

-- Strikes whose time is up, or on a floor a Recore has just shut, go.
local function tidy(now: number)
	for _, strike in allStrikes() do
		local shut = strike.plot > 0 and strike.floor > PlotService.getUnlocked(strike.plot)
		local gone = strike.owner ~= nil and present[strike.owner] == nil
		if shut or gone or (strike.endsAt and now >= strike.endsAt) then
			remove(strike, false)
		end
	end
end

local function sendMeters()
	for id in meterDirty do
		local strike = strikes[id]
		if strike then
			local geode = strike.geode
			Net.WorldEvent.fireAll({
				kind = "Struck",
				id = id,
				left = leftOf(strike),
				crew = if geode then math.min(Strikes.crew(geode), 255) else 0,
				hitters = hittersOf[id] or {},
			} :: any)
		end
	end
	table.clear(meterDirty)
	table.clear(hittersOf)
end

local function checkMinis(now: number)
	local tuning = Content.events.miniMeteor
	for player, since in present do
		local data = PlayerData.get(player)
		local progress = data and data.progress
		if
			progress
			and not progress.miniMeteor
			and progress.recores == 0
			and progress.deepest <= tuning.maxLayer
			and now - since >= tuning.atSeconds
			and not Schedule.isNear(schedule, now, tuning.clearSeconds)
			and mayStart(player, "meteor")
		then
			dropMini(player)
		end
	end
end

-- Rare finds -----------------------------------------------------------------------------------------------------------

local function shareFinds(plotIndex: number, stats: Types.Stats)
	local finder = PlotService.getOwner(plotIndex)
	if finder == nil or next(stats.produced) == nil then
		return
	end
	local finds = Content.events.rareFinds
	for item, variants in stats.produced do
		if dug[item] then
			for variant, count in variants do
				if count > 0 and (finds.ticker[variant] or finds.banner[variant]) then
					local message = { kind = "RareFind", player = nameOf(finder), item = item, variant = variant }
					for player in present do
						if player ~= finder then
							Net.WorldEvent.fire(player, message :: any)
						end
					end
				end
			end
		end
	end
end

-- For other services ----------------------------------------------------------------------------------------------------

-- How many times as lucky everyone is now, in permille.
function EventService.luckPermille(): number
	local running = schedule.running
	return if running and running.kind == "goldRush" then Content.events.goldRush.luckPermille else 1000
end

-- Whether a Hyper Vein may start for a player now. See rules/Calm.
function EventService.mayStartVein(player: Player): boolean
	return mayStart(player, "vein")
end

-- A Hyper Vein started for a player.
function EventService.veinStarted(player: Player)
	noteStart(player)
end

-- Starts an event now, for testing: one of Content.events.server.kinds, or "miniMeteor" to drop a player's own meteor.
function EventService.force(kind: string, player: Player?): boolean
	if kind == "miniMeteor" then
		return player ~= nil and dropMini(player)
	elseif Schedule.kindOf(kind) == nil then
		return false
	end
	for _, change in Schedule.force(schedule, os.clock(), kind) do
		handle(change, true)
	end
	return true
end

-- Ends the event running now, for testing.
-- For Studio tests only: a hit on the Giant Geode from someone who isn't a player, such as a stand-in on the stage, by
-- a made-up UserId and where they stand. It counts like a player's hit, and they are part of its crew. Returns whether
-- there was a Giant Geode to hit.
function EventService.standInHit(user: number, position: Vector3): boolean
	if not RunService:IsStudio() then
		return false
	end
	for id, strike in strikes do
		local geode = strike.geode
		if geode and not geode.cracked then
			geode.hits += 1
			geode.takers[user] = (geode.takers[user] or 0) + 1
			hittersOf[id] = hittersOf[id] or {}
			Strikes.noteHitter(hittersOf[id], user, position.X, position.Y, position.Z)
			if geode.hits >= geode.needed then
				geode.cracked = true
				crack(strike, geode)
			else
				meterDirty[id] = true
			end
			return true
		end
	end
	return false
end

-- Where the Giant Geode stands, and how big it is, while there is one.
function EventService.geode(): (Vector3?, number?)
	for _, strike in strikes do
		if strike.geode then
			return Vector3.new(strike.x, strike.y, strike.z), strike.size
		end
	end
	return nil, nil
end

function EventService.finish(): boolean
	local change = Schedule.endNow(schedule, os.clock())
	if change == nil then
		return false
	end
	handle(change)
	return true
end

-- Whether a server event is on.
function EventService.isRunning(): boolean
	return schedule.running ~= nil
end

-- What is going on, for tests.
function EventService.state(): any
	local running = schedule.running
	local list = {}
	for _, strike in allStrikes() do
		table.insert(list, {
			id = strike.id,
			event = strike.event,
			plot = strike.plot,
			floor = strike.floor,
			item = strike.item,
			left = leftOf(strike),
			owner = if strike.owner then strike.owner.UserId else nil,
			x = strike.x,
			y = strike.y,
			z = strike.z,
		})
	end
	local fastList = {}
	for plotIndex in fast do
		table.insert(fastList, plotIndex)
	end
	return {
		running = if running then { kind = running.kind, left = running.endsAt - os.clock() } else nil,
		nextIn = schedule.nextAt - os.clock(),
		strikes = list,
		fast = fastList,
		luck = EventService.luckPermille(),
	}
end

local sinceStepped = 0

local function step(dt: number)
	sinceStepped += dt
	sinceMeter += dt
	if sinceMeter >= METER_SECONDS then
		sinceMeter = 0
		sendMeters()
	end
	if sinceStepped < STEP_SECONDS then
		return
	end
	sinceStepped = 0
	local now = os.clock()
	local change = Schedule.step(schedule, now)
	if change then
		handle(change)
	end
	local running = schedule.running
	if
		running
		and running.kind == "overdrive"
		and now >= running.startedAt + Content.events.overdrive.chargeSeconds
	then
		speedUp(running)
	end
	tidy(now)
	checkMinis(now)
end

function EventService.init()
	PlayerData.loaded:Connect(function(player)
		present[player] = os.clock()
		calms[player] = Calm.new()
		-- One who joins while an event runs is told about it, unless they are new.
		if schedule.running and mayStart(player, "event") then
			told[player] = true
			noteStart(player)
		end
		Net.WorldEvent.fire(player, scheduleMessage(player))
		tellStrikes(allStrikes(), true, player)
	end)
	PlayerData.released:Connect(function(player)
		present[player] = nil
		calms[player] = nil
		told[player] = nil
		miniMisses[player] = nil
		takers[player] = nil
		prized[player] = nil
		earned[player] = nil
		tidy(os.clock())
	end)
	-- A plot that is new, or emptied by a Recore, runs at normal speed until Overdrive catches up with it.
	local function renewed(plotIndex: number)
		fast[plotIndex] = nil
	end
	SimService.plotAdded:Connect(renewed)
	SimService.plotReset:Connect(renewed)
	SimService.statsDrained:Connect(shareFinds)
end

function EventService.start()
	MiningService.onEventCash(credit)
	Net.StrikeHit.on(function(player, message)
		hit(player, message.id)
	end)
	RunService.Heartbeat:Connect(FrameProbe.wrap("events", step))
end

return EventService
