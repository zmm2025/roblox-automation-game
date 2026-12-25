--!strict
-- A simulated player. It plays the real rules on the real simulation, one thing at a time, and writes down what happens.

local Blueprints = require("../../src/shared/rules/Blueprints")
local Calm = require("../../src/shared/rules/Calm")
local Content = require("../../src/shared/content/Content")
local Grid = require("../../src/shared/sim/Grid")
local Hash = require("../../src/shared/sim/Hash")
local Lookup = require("../../src/shared/rules/Lookup")
local Luck = require("../../src/shared/rules/Luck")
local Mining = require("../../src/shared/rules/Mining")
local Placement = require("../../src/shared/sim/Placement")
local Plans = require("./plans")
local Prices = require("../../src/shared/rules/Prices")
local Progress = require("../../src/shared/rules/Progress")
local Quests = require("../../src/shared/content/Quests")
local RebuildPlans = require("../../src/shared/rules/RebuildPlans")
local Recore = require("../../src/shared/rules/Recore")
local Rush = require("../../src/shared/rules/Rush")
local Schedule = require("../../src/shared/rules/Schedule")
local Settings = require("./settings")
local Sources = require("../../src/shared/rules/Sources")
local Sim = require("../../src/shared/sim/Sim")
local Strikes = require("../../src/shared/rules/Strikes")
local Types = require("../../src/shared/sim/Types")
local Upgrades = require("../../src/shared/rules/Upgrades")
local Uses = require("./uses")
local Wallet = require("../../src/shared/rules/Wallet")
local WorldConfig = require("../../src/shared/WorldConfig")

type Step = Plans.Step
type Op = Plans.Op

local PLOT = 1
local CELL = WorldConfig.CELL
local TICK_SECONDS = 1 / Grid.TICKS_PER_SECOND
-- The quests on layer 1 that end with the player mining for something.
local GUIDED_QUESTS = 3

-- What the player is busy with. Walking counts as part of what it is for.
export type Activity = "read" | "build" | "mine" | "wait"

-- A stretch with nothing affordable to buy.
export type Wait = {
	layer: number,
	start: number,
	finish: number,
	-- What the player was saving up for, if anything.
	saving: string?,
	-- Cash earned by hand meanwhile, and what it could have come to without a break.
	mined: number,
	couldMine: number,
}

export type Purchase = {
	time: number,
	what: string,
	floor: number,
	-- For a visit to the Shop, all of what was bought there.
	price: number,
	-- The step it is for, or the upgrade it is.
	step: string,
	-- Levels of upgrades bought in one visit to the Shop.
	levels: number?,
	-- The different kinds of thing that the player could have now, or within a minute at this income.
	choices: { string },
	-- How long an upgrade takes to earn its price back, if that is why it was bought.
	payback: number?,
}

-- One second of the opening, for how long a new player has nothing to buy or do.
export type Moment = {
	time: number,
	-- Whether anything on sale could be paid for.
	canBuy: boolean,
	-- Whether the goal has started to count, and mining by hand does nothing for it: the card has nothing left to say
	-- but to watch it sell.
	onlyCounts: boolean,
}

export type LayerReport = {
	layer: number,
	-- 1, and one more after each Recore.
	run: number,
	-- Whether its quests were all done.
	done: boolean,
	start: number,
	finish: number,
	-- Cash, and how much of it was from hand-mining.
	earned: number,
	byHand: number,
	-- Ore and geodes from drills, and how many of them were sold as they were.
	dug: number,
	soldRaw: number,
}

export type Report = {
	persona: string,
	about: string,
	seed: number,
	seconds: number,
	-- Whether the last quest of all was done.
	finished: boolean,
	-- Commands the simulation refused, and other mistakes in the plan.
	errors: { string },
	firstSale: number?,
	firstAutoSale: number?,
	-- Each quest done. `part` is always 1 and `last` always true: they are kept for older reports, from when a quest
	-- could have several goals.
	quests: {
		{
			run: number,
			layer: number,
			quest: number,
			part: number,
			last: boolean,
			time: number,
			goal: string,
			count: number,
			-- Cash in hand once it was claimed, and the dearest thing that could be bought then: a step of the plan or
			-- a Shop upgrade.
			cash: number?,
			dearest: number?,
			dearestWhat: string?,
			-- For a goal of something an earlier layer makes: how long that floor took to make it, a second, when the
			-- player left it, and how long the goal took.
			leftRate: number?,
		}
	},
	unlocks: { { time: number, what: string } },
	breakthroughs: { { run: number, layer: number, time: number } },
	recores: { { time: number, shards: number, lifetime: number } },
	purchases: { Purchase },
	-- Stretches with nothing on sale that is worth having, whatever the player's cash.
	idles: { { start: number, finish: number } },
	-- Core Boost's payback in seconds, for its next level, every so often.
	paybacks: { { time: number, seconds: number } },
	steps: { { time: number, id: string, about: string, price: number } },
	opening: { Moment },
	-- Everything there is to use in the game, and how often this player did.
	uses: { Uses.Use },
	waits: { Wait },
	spans: { { activity: Activity, start: number, finish: number } },
	-- `income` is the mean of the last Settings.incomeSeconds.
	samples: { { time: number, cash: number, income: number, lifetime: number } },
	variants: { { time: number, variant: string } },
	veins: { number },
	-- The Hyper Veins that were hit until they overcharged a floor.
	overcharges: { number },
	-- Each Rush Quest, and whether it was done in time, with what it paid.
	rushes: { { time: number, item: string, count: number, sold: number, won: boolean, cash: number } },
	-- Each server event, whether the player was told of it, and what they got from it by hand.
	events: { { time: number, kind: string, told: boolean, cash: number } },
	layers: { LayerReport },
	lifetime: number,
	sparks: number,
	offlineRate: number,
}

-- An upgrade to buy, and how long it would take to earn its price back.
type Offer = { id: string, price: number, payback: number }

-- A step that could be built now, and the cash it takes.
type Open = { plan: Step, price: number }

type Point = { floor: number, x: number, z: number }
-- A meteor on a floor, at a cell, which goes at `endsAt`.
type Meteor = { floor: number, x: number, z: number, meteor: Strikes.Meteor, endsAt: number }
type Box = { x0: number, z0: number, x1: number, z1: number }

local Bot = {}
Bot.__index = Bot

export type Bot = typeof(setmetatable(
	{} :: {
		persona: Settings.Persona,
		-- The game stops on reaching the layer after this one.
		lastLayer: number,
		world: Sim.World,
		-- When each machine started refusing what is at its input, and the ones already reported. A plan that leaves
		-- one refusing for long has sent it something it can't use.
		refusing: { [number]: number },
		jams: { [number]: boolean },
		-- When the plot was made, which a Recore does again.
		since: number,
		progress: Progress.State,
		wallet: Wallet.State,
		rate: Wallet.Rate,
		levels: Upgrades.Levels,
		owned: Prices.Owned,
		mining: Mining.State,
		veins: Mining.Veins,
		luck: Luck.Clock,
		-- Where the player stands, in studs from the floor's corner.
		at: Point,
		-- When the player is next free.
		freeAt: number,
		-- Whether they are in build mode, as they can't mine in it.
		isBuilding: boolean,
		-- When the last Hyper Vein's overcharge ends.
		boostedUntil: number,
		-- A Hyper Vein that the player lets run out.
		ignored: Mining.Vein?,
		-- The server's events, and whether Overdrive has the factory running fast.
		schedule: Schedule.State,
		fast: boolean,
		-- What keeps the player's surprises apart, whether they were told of the event that is on, and whether they
		-- have taken part in it.
		calm: Calm.State,
		told: boolean,
		tookPart: boolean,
		-- Rush Quests: what the factory has been selling and since when, and whether the player pushes for the one
		-- under way.
		rush: Rush.State?,
		tally: Rush.Tally,
		tallySince: number,
		pushing: boolean,
		-- Meteors on the player's floors, by when they go, and the Giant Geode while it's up.
		meteors: { Meteor },
		geode: Strikes.Geode?,
		-- When the player arrived, for a new player's own meteor, and whether they have had it.
		joined: number,
		hadMini: boolean,
		drills: { number },
		portals: { { floor: number, box: Box } },
		-- Whether there is a Geode Cracker.
		cracks: boolean,
		-- Items and variants found.
		codex: { [string]: boolean },
		codexCount: number,
		-- Whether there is something new to read, and the layer just reached.
		unread: boolean,
		arrived: number?,
		-- A layer just reached that has no Drill yet. Placing one comes before any upgrade.
		fresh: number?,
		-- Steps built, and everything that could be built now. Nil when that has to be worked out again.
		done: { [string]: boolean },
		open: { Open }?,
		-- When the goal under way started.
		goalAt: number,
		-- When the player gets round to claiming the quest that is met, and to breaking through to the layer that is
		-- ready. Nil when there is none.
		claimAt: number?,
		descendAt: number?,
		-- Purchases since the last break from buying things, and when that ends.
		spree: number,
		breakUntil: number,
		-- Whether a Recore is on offer, what the floors were before the last one, and which of them are whole again.
		recoring: boolean,
		-- When something last counted towards a quest.
		movedAt: number,
		saved: Blueprints.Saved?,
		plans: RebuildPlans.RebuildPlans?,
		whole: { [number]: boolean },
		-- What has gone on building each floor again since the last Recore.
		rebuilt: { [number]: number },
		waiting: Wait?,
		byHand: number,
		-- Cash from sales, now and at each second.
		sales: number,
		salesAt: { number },
		-- Since when there has been nothing to buy.
		idleSince: number?,
		-- How many of each item have been sold in all, every few seconds, and how many a second each floor made of what
		-- it makes when the player left it.
		madeAt: { { time: number, counts: { [string]: number } } },
		-- The quest just claimed, by its place in the report, for what could be bought then. See noteChoice.
		claimed: number?,
		made: { [string]: number },
		leftRates: { [string]: number },
		uses: { [string]: Uses.Use },
		report: Report,
	},
	Bot
))

local function boxOf(x: number, z: number, width: number, depth: number): Box
	return { x0 = x * CELL, z0 = z * CELL, x1 = (x + width) * CELL, z1 = (z + depth) * CELL }
end

local CORE = boxOf(Content.core.x, Content.core.z, Content.core.width, Content.core.depth)
local CORE_X = (CORE.x0 + CORE.x1) / 2

-- The middle of a cell rectangle, in studs.
local function middle(rect: WorldConfig.CellRect): (number, number)
	local x, z = WorldConfig.rectCentre(rect)
	return (x + 0.5) * CELL, (z + 0.5) * CELL
end

local PAD_X, PAD_Z = middle(WorldConfig.LIFT_PAD)

local function distanceBetween(x: number, z: number, toX: number, toZ: number): number
	return math.sqrt((toX - x) ^ 2 + (toZ - z) ^ 2)
end

-- The nearest point of a box, and how far it is.
local function nearest(box: Box, x: number, z: number): (number, number, number)
	local toX, toZ = math.clamp(x, box.x0, box.x1), math.clamp(z, box.z0, box.z1)
	return toX, toZ, distanceBetween(x, z, toX, toZ)
end

-- Up to `distance` away from a point, towards another.
local function towards(x: number, z: number, toX: number, toZ: number, distance: number): (number, number)
	local length = distanceBetween(x, z, toX, toZ)
	local part = if length > 0 then math.clamp(distance / length, 0, 1) else 0
	return x + (toX - x) * part, z + (toZ - z) * part
end

local function newLayer(layer: number, run: number, start: number): LayerReport
	return {
		layer = layer,
		run = run,
		done = false,
		start = start,
		finish = start,
		earned = 0,
		byHand = 0,
		dug = 0,
		soldRaw = 0,
	}
end

function Bot.new(personaName: string, seed: number, lastLayer: number?): Bot
	local persona = Settings.personas[personaName]
	assert(persona, `there is no persona called {personaName}`)
	local spawnX, spawnZ = middle(WorldConfig.SPAWN)
	local report: Report = {
		persona = personaName,
		about = persona.about,
		seed = seed,
		seconds = 0,
		finished = false,
		errors = {},
		quests = {},
		unlocks = {},
		breakthroughs = {},
		recores = {},
		purchases = {},
		idles = {},
		paybacks = {},
		steps = {},
		opening = {},
		uses = {},
		waits = {},
		spans = {},
		samples = {},
		variants = {},
		veins = {},
		overcharges = {},
		rushes = {},
		events = {},
		layers = { newLayer(1, 1, 0) },
		lifetime = 0,
		sparks = 0,
		offlineRate = 0,
	}
	local self = setmetatable({
		persona = persona,
		world = Sim.new(Content),
		refusing = {},
		jams = {},
		since = 0,
		progress = Progress.new(),
		wallet = Wallet.new(),
		rate = Wallet.newRate(0),
		levels = Upgrades.new(),
		owned = {} :: Prices.Owned,
		mining = Mining.new(seed),
		veins = Mining.newVeins(seed, 0),
		luck = Luck.new(seed),
		at = { floor = 1, x = spawnX, z = spawnZ },
		freeAt = 0,
		isBuilding = false,
		boostedUntil = 0,
		ignored = nil :: Mining.Vein?,
		-- Someone who isn't about for events never sees one start.
		schedule = Schedule.new(seed, if persona.events then 0 else math.huge),
		fast = false,
		calm = Calm.new(),
		told = false,
		tookPart = false,
		rush = if persona.rushShare > 0 then Rush.new(seed, 0) else nil,
		tally = Rush.newTally(0),
		tallySince = 0,
		pushing = false,
		meteors = {} :: { Meteor },
		geode = nil :: Strikes.Geode?,
		joined = 0,
		hadMini = false,
		drills = {} :: { number },
		portals = {} :: { { floor: number, box: Box } },
		cracks = false,
		codex = {} :: { [string]: boolean },
		codexCount = 0,
		-- The first goal.
		unread = true,
		arrived = nil :: number?,
		fresh = nil :: number?,
		done = {} :: { [string]: boolean },
		open = nil :: { Open }?,
		goalAt = 0,
		claimAt = nil :: number?,
		descendAt = nil :: number?,
		spree = 0,
		breakUntil = 0,
		recoring = false,
		lastLayer = lastLayer or math.huge,
		movedAt = 0,
		saved = nil :: Blueprints.Saved?,
		plans = nil :: RebuildPlans.RebuildPlans?,
		whole = {} :: { [number]: boolean },
		rebuilt = {} :: { [number]: number },
		waiting = nil :: Wait?,
		byHand = 0,
		sales = 0,
		salesAt = {} :: { number },
		idleSince = nil :: number?,
		claimed = nil :: number?,
		madeAt = {},
		made = {},
		leftRates = {},
		uses = Uses.new(),
		report = report,
	}, Bot)
	-- Which gems a geode holds depends on the recipes the quests have unlocked.
	self.mining.recipes = self.progress.recipes
	self.world:addPlot(PLOT, seed)
	return self
end

function Bot.now(self: Bot): number
	return self.since + self.world:tick(PLOT) * TICK_SECONDS
end

-- Notes that the player used something. See uses.luau, which must know of it.
local function use(self: Bot, key: string)
	local entry = self.uses[key]
	assert(entry, `uses.luau doesn't list "{key}"`)
	entry.count += 1
end

local function layerReport(self: Bot): LayerReport
	local layers = self.report.layers
	return layers[#layers]
end

-- 1, and one more after each Recore.
local function runOf(self: Bot): number
	return self.progress.recores + 1
end

-- The world -------------------------------------------------------------------------------------------------------

local function describe(unlock: Quests.Unlock): string
	if unlock.kind == "tier" then
		return `{unlock.id} Mk {unlock.tier}`
	elseif unlock.kind == "upgrade" then
		return `{unlock.id} {unlock.level}`
	elseif unlock.kind == "track" then
		return if unlock.level then `{unlock.id} {unlock.level}` else unlock.id
	elseif unlock.kind == "breakthrough" then
		return `layer {unlock.layer}`
	elseif unlock.kind == "building" then
		return unlock.id
	elseif unlock.kind == "recipe" then
		return `{unlock.id} recipe`
	elseif unlock.kind == "hyperVein" then
		return `hyper veins x{unlock.rate}`
	elseif unlock.kind == "codexLuck" then
		return "codex luck"
	end
	return unlock.kind
end

local function buildings(self: Bot): { Types.BuildingInfo }
	local list: { Types.BuildingInfo } = {}
	self.world:forEachBuilding(PLOT, function(building)
		table.insert(list, building)
	end)
	return list
end

-- Gives a variant to a random running drill.
local function giveVariant(self: Bot, variant: string)
	local running: { number } = {}
	for _, id in self.drills do
		if (self.world:view(PLOT, id)) == "Working" then
			table.insert(running, id)
		end
	end
	if #running > 0 then
		local id = running[Luck.pick(self.luck, #running)]
		self.world:apply(PLOT, { kind = "SetNextVariant", drillId = id, variant = variant })
		table.insert(self.report.variants, { time = self:now(), variant = variant })
		use(self, `variant {variant}`)
	end
end

-- Defined below, with what can be bought.
local noteChoice: (self: Bot) -> ()

-- Claims whatever is new for the Codex.
local function claim(self: Bot, sold: Types.Counts)
	for item, variants in sold do
		for variant in variants do
			local entry = `{item} {variant}`
			if not self.codex[entry] then
				use(self, `item {item}`)
				self.codex[entry] = true
				self.codexCount += 1
				self.wallet.sparks += Progress.claimSparks(variant)
			end
		end
	end
end

-- Notes down a goal that was just done.
local function noteGoal(self: Bot, layer: number, quest: number)
	self.goalAt = self:now()
	local goal = Progress.goal(self.progress, layer, quest)
	use(self, `goal {goal.kind}`)
	table.insert(self.report.quests, {
		run = runOf(self),
		layer = layer,
		quest = quest,
		part = 1,
		last = true,
		time = self:now(),
		goal = if goal.kind == "sell"
			then goal.item
			elseif goal.kind == "sellTag" then goal.tag
			else `have {goal.id}{if goal.tier then ` Mk {goal.tier}` else ""}`,
		count = goal.count,
		leftRate = if goal.kind == "sell" then self.leftRates[goal.item] else nil,
	})
end

-- How many of each item a floor's own factory made a second, over the last minute, as the player leaves it for the
-- next layer: what an earlier-floor goal is measured against.
local LEFT_SECONDS = 60
local function noteLeaving(self: Bot, floor: number)
	local samples = self.madeAt
	local last = samples[#samples]
	if last == nil then
		return
	end
	local from = samples[1]
	for index = #samples, 1, -1 do
		if last.time - samples[index].time >= LEFT_SECONDS then
			from = samples[index]
			break
		end
	end
	local seconds = last.time - from.time
	if seconds <= 0 then
		return
	end
	for item, count in last.counts do
		if Sources.layerOf(item) == floor then
			self.leftRates[item] = (count - (from.counts[item] or 0)) / seconds
		end
	end
end

local function onProgress(self: Bot, event: Progress.Event)
	local report = self.report
	local now = self:now()
	if event.kind == "QuestProgress" then
		self.movedAt = now
	elseif event.kind == "QuestMet" then
		-- The quest card says so, and the player presses it when they notice: sooner when the guide points at it.
		local isPointed = event.layer == 1 and event.quest <= Settings.pointedClaims and self.progress.recores == 0
		local seconds = self.persona.claimSeconds
		self.claimAt = now + if isPointed then math.min(seconds, Settings.pointedClaimSeconds) else seconds
	elseif event.kind == "BreakthroughReady" then
		self.descendAt = now + self.persona.claimSeconds
	elseif event.kind == "ForceVariant" then
		giveVariant(self, event.variant)
	elseif event.kind == "QuestComplete" then
		self.wallet.sparks += event.sparks
		self.unread = true
		self.open = nil
		-- Something new is worth a look.
		self.breakUntil = 0
		noteGoal(self, event.layer, event.quest)
		for _, unlock in event.unlocks do
			use(self, `unlock {unlock.kind}`)
			Upgrades.grant(self.levels, unlock)
			-- A quest claimed again after a Recore unlocks nothing new.
			if unlock.kind == "recipe" and not self.world:hasRecipe(PLOT, unlock.id) then
				self.world:apply(PLOT, { kind = "UnlockRecipe", recipeId = unlock.id })
			elseif unlock.kind == "recore" then
				self.recoring = true
			end
			table.insert(report.unlocks, { time = now, what = describe(unlock) })
		end
		self.claimed = #report.quests
		noteChoice(self)
	elseif event.kind == "Breakthrough" then
		noteLeaving(self, event.layer - 1)
		layerReport(self).finish = now
		layerReport(self).done = true
		table.insert(report.breakthroughs, { run = runOf(self), layer = event.layer, time = now })
		if event.layer > self.lastLayer then
			report.finished = true
			return
		end
		Wallet.add(self.wallet, event.cash)
		self.world:apply(PLOT, { kind = "UnlockFloor", floor = event.layer })
		self.arrived = event.layer
		-- A layer from before a Recore gets its old Drills back instead.
		local saved = self.saved and self.saved[event.layer]
		self.fresh = if saved and saved[1] then nil else event.layer
		-- A lift down from the floor above fits now.
		self.whole[event.layer - 1] = nil
		table.insert(report.layers, newLayer(event.layer, runOf(self), now))
	elseif event.kind == "Finale" then
		self.wallet.sparks += event.sparks
		layerReport(self).done = true
		report.finished = true
	end
end

-- Events and Rush Quests ------------------------------------------------------------------------------------------

-- Whether something that the player does for `share` of the time comes up, the `count`th time.
local function chance(self: Bot, salt: number, count: number, share: number): boolean
	return Hash.list({ self.report.seed, salt, count }) % 1000 < share * 1000
end

-- The Hyper Vein that the player is going for, if there is one.
local function wantedVein(self: Bot): Mining.Vein?
	local vein = self.veins.active
	return if vein and vein ~= self.ignored then vein else nil
end

-- What a Rush Quest pays, or the news that it ran out.
local function heardRush(self: Bot, change: Rush.Change?)
	if change == nil then
		return
	end
	local offer = change.offer
	if change.kind == "Offered" then
		self.pushing = chance(self, 2, (self.rush :: Rush.State).count, self.persona.rushShare)
		return
	elseif change.kind ~= "Won" and change.kind ~= "Missed" then
		return
	end
	self.pushing = false
	local won = change.kind == "Won"
	if won then
		use(self, "rush quest")
		Wallet.add(self.wallet, offer.cash)
		self.wallet.sparks += offer.sparks
		layerReport(self).earned += offer.cash
		self.sales += offer.cash
	end
	table.insert(self.report.rushes, {
		time = self:now(),
		item = offer.item,
		count = offer.count,
		sold = offer.sold,
		won = won,
		cash = if won then offer.cash else 0,
	})
end

-- Cells on a floor where a meteor may land, as the server finds them.
local function freeCells(self: Bot, floor: number): (x: number, z: number) -> boolean
	local view = self.world:placement(PLOT)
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

-- Meteors land on the deepest floor, where the player is. The server drops some on the floors above too, which the
-- player doesn't go up for.
local function dropMeteors(self: Bot, count: number, endsAt: number, salt: number)
	local floor = self.progress.deepest
	local item = Strikes.oreOf(floor)
	if item == nil then
		return
	end
	for _, cell in Strikes.spots(self.report.seed, salt, count, freeCells(self, floor)) do
		table.insert(
			self.meteors,
			{ floor = floor, x = cell.x, z = cell.z, meteor = Strikes.newMeteor(item), endsAt = endsAt }
		)
	end
end

-- Whether something may start for the player now, as the server decides it: see rules/Calm.
local function mayStart(self: Bot, now: number, kind: Calm.Kind): boolean
	return not Calm.isNew(self.progress :: any) and Calm.canStart(self.calm, now, kind)
end

-- An event is over: the Sparks for taking part, and a quiet while before the next Hyper Vein.
local function endEvent(self: Bot, now: number, kind: string)
	self.geode = nil
	if self.tookPart then
		self.wallet.sparks += Content.tuning.sparks.serverEvent
		use(self, `event {kind}`)
	end
	self.tookPart = false
	Calm.eventEnded(self.calm, now)
end

local function stepEvents(self: Bot, now: number)
	local change = Schedule.step(self.schedule, now)
	if change and change.kind == "Started" then
		local running = change.running
		-- One that comes too soon after something else runs all the same, but the player isn't told, and has no
		-- meteors.
		self.told = mayStart(self, now, "event")
		table.insert(self.report.events, { time = now, kind = running.kind, told = self.told, cash = 0 })
		if self.told then
			Calm.started(self.calm, now)
		end
		local goes = self.told and chance(self, 3, running.number, self.persona.strikeShare)
		-- Everyone there takes part in these.
		self.tookPart = running.kind == "goldRush" or running.kind == "overdrive"
		if goes and running.kind == "meteorShower" then
			dropMeteors(self, Content.events.meteor.perFloor, running.endsAt, running.number)
		elseif self.told and self.persona.geode and running.kind == "giantGeode" then
			self.geode = Strikes.newGeode(1)
		end
	elseif change and change.kind == "Ended" then
		endEvent(self, now, change.running.kind)
	end

	-- Overdrive, once it has charged, for everyone.
	local running = self.schedule.running
	local fast = running ~= nil
		and running.kind == "overdrive"
		and now >= running.startedAt + Content.events.overdrive.chargeSeconds
	if fast ~= self.fast then
		self.fast = fast
		local permille = if fast then Content.events.overdrive.speedPermille else 1000
		self.world:apply(PLOT, { kind = "SetSpeed", permille = permille })
		if fast and running then
			self.boostedUntil = math.max(self.boostedUntil, running.endsAt)
		end
	end

	-- A new player's own meteor.
	local mini = Content.events.miniMeteor
	if
		self.persona.strikeShare > 0
		and not self.hadMini
		and now - self.joined >= mini.atSeconds
		and self.progress.recores == 0
		and self.progress.deepest <= mini.maxLayer
		and not Schedule.isNear(self.schedule, now, mini.clearSeconds)
		and mayStart(self, now, "meteor")
	then
		self.hadMini = true
		Calm.started(self.calm, now)
		dropMeteors(self, 1, now + mini.lifeSeconds, 0)
	end
	for index = #self.meteors, 1, -1 do
		local meteor = self.meteors[index]
		if now >= meteor.endsAt or Strikes.isMinedOut(meteor.meteor) then
			table.remove(self.meteors, index)
		end
	end
end

-- Pays for a sale, and counts it towards the quest.
local function sell(self: Bot, sold: Types.Counts, byHand: boolean)
	if next(sold) == nil then
		return
	end
	local now = self:now()
	if not byHand then
		for item, variants in sold do
			for _, count in variants do
				self.made[item] = (self.made[item] or 0) + count
			end
		end
	end
	local paid, steady = Wallet.earn(self.wallet, sold, { levels = self.levels })
	local layer = layerReport(self)
	layer.earned += paid
	self.sales += paid
	if byHand then
		layer.byHand += paid
		self.byHand += paid
	else
		Wallet.record(self.rate, now, steady, 0, now < self.boostedUntil)
		self.report.firstAutoSale = self.report.firstAutoSale or now
	end
	self.report.firstSale = self.report.firstSale or now
	claim(self, sold)
	if self.rush then
		heardRush(self, Rush.count(self.rush, sold))
	end
	for _, event in Progress.applySales(self.progress, sold, byHand) do
		onProgress(self, event)
	end
end

-- Counts what stands on the plot towards a `have` goal, when the quest under way has one, as the server does.
local function countHave(self: Bot)
	local goal = Progress.haveGoal(self.progress)
	if goal then
		for _, event in Progress.applyHave(self.progress, Progress.countHave(goal, buildings(self) :: any)) do
			onProgress(self, event)
		end
	end
end

-- Claims the quest, or breaks through, once the player has got round to it by `now`: one press for each.
local function press(self: Bot, now: number)
	if self.claimAt and now >= self.claimAt then
		self.claimAt = nil
		for _, event in Progress.claim(self.progress) do
			onProgress(self, event)
		end
	elseif self.descendAt and now >= self.descendAt then
		self.descendAt = nil
		for _, event in Progress.breakThrough(self.progress) do
			onProgress(self, event)
		end
	end
end

local function isRaw(itemId: string): boolean
	local kind = Lookup.items[itemId].kind
	return kind == "ore" or kind == "geode"
end

local function total(counts: Types.Counts, onlyRaw: boolean): number
	local sum = 0
	for id, variants in counts do
		if not onlyRaw or isRaw(id) then
			for _, count in variants do
				sum += count
			end
		end
	end
	return sum
end

-- Whether the backpack sells where the player stands.
local function inSellRange(self: Bot): boolean
	local at = self.at
	local range = Content.handTools.backpack.sellRangeStuds
	local _, _, distance = nearest(CORE, at.x, at.z)
	for _, portal in self.portals do
		if portal.floor == at.floor then
			local _, _, portalDistance = nearest(portal.box, at.x, at.z)
			distance = math.min(distance, portalDistance)
		end
	end
	return distance <= range
end

local offerOf: (self: Bot, id: string) -> Offer?

-- How long a machine refuses what is at its input before that counts as a mistake in the plan, in seconds. Building a
-- line takes a few steps, and the items on it can get somewhere before the part that sorts them does.
local JAM_SECONDS = 60
local KINDS: { [string]: string } = {}
for _, def in Content.buildings do
	KINDS[def.id] = def.kind
end

-- Reports a machine that has refused what is at its input for a long time.
local function checkJams(self: Bot, now: number)
	self.world:forEachBuilding(PLOT, function(building)
		local kind = KINDS[building.typeId]
		if kind ~= "machine" and kind ~= "generator" then
			return
		end
		local making = self.world:making(PLOT, building.id)
		if making then
			use(self, `recipe {making}`)
		end
		if kind == "generator" then
			for fuel: string in Content.tuning.fuels :: { [string]: any } do
				if self.world:inputCount(PLOT, building.id, fuel) > 0 then
					use(self, `fuel {fuel}`)
				end
			end
		end
		local status, _, _, _, item = self.world:view(PLOT, building.id)
		if status == "IdleNoInput" or item == nil then
			self.refusing[building.id] = nil
			return
		end
		local since = self.refusing[building.id] or now
		self.refusing[building.id] = since
		if now - since >= JAM_SECONDS and not self.jams[building.id] then
			self.jams[building.id] = true
			local where = `{building.x}, {building.z} on floor {building.floor}`
			table.insert(
				self.report.errors,
				`{string.format("%.1f", now)} s: {building.typeId} at {where} can't use {item}`
			)
		end
	end)
end

-- Whether anything on sale could be paid for now. Set further down.
local canBuyNow: (self: Bot) -> boolean

-- Looks at a second of the opening: what the player could buy, and what the quest card leaves them to do.
local function noteMoment(self: Bot, now: number)
	local active = Progress.active(self.progress)
	local onlyCounts = false
	if active and not active.met and active.sold > 0 and active.goal.kind == "sell" then
		onlyCounts = true
		for _, node in Content.floors[active.layer].nodes do
			local gives: { string } = node.cycle or { node.item }
			for _, item in gives do
				if Progress.counts(active.goal, item, true) then
					onlyCounts = false
				end
			end
		end
	end
	table.insert(self.report.opening, { time = now, canBuy = canBuyNow(self), onlyCounts = onlyCounts })
end

-- Runs the world for a tick.
local function step(self: Bot)
	local world, report = self.world, self.report
	world:step()
	local now = self:now()
	local stats = world:drainStats(PLOT)
	for _, event in stats.events do
		if event.kind == "Rejected" then
			local command = event.command :: any
			local what = command.typeId or command.id or ""
			local where = if command.x then ` at {command.x}, {command.z} on floor {command.floor}` else ""
			table.insert(report.errors, `{string.format("%.1f", now)} s: {command.kind} {what}{where}: {event.reason}`)
		end
	end

	if world:tick(PLOT) % 10 == 0 then
		checkJams(self, now)
		countHave(self)
	end

	local layer = layerReport(self)
	layer.dug += total(stats.produced, true)
	layer.soldRaw += total(stats.soldCount, true)

	Wallet.record(self.rate, now, 0, TICK_SECONDS, now < self.boostedUntil)
	sell(self, stats.soldCount, false)
	if next(self.mining.bag) ~= nil and inSellRange(self) then
		use(self, "backpack")
		sell(self, Mining.sell(self.mining), true)
	end
	press(self, now)

	if Progress.variantsOpen(self.progress) then
		local entries = if self.progress.codexLuck then self.codexCount else 0
		local running = self.schedule.running
		local gold = running ~= nil and running.kind == "goldRush"
		local permille = Luck.permille({
			codexEntries = entries,
			eventPermille = if gold then Content.events.goldRush.luckPermille else nil,
		})
		for _, variant in Luck.step(self.luck, TICK_SECONDS, permille, #self.drills > 0) do
			giveVariant(self, variant)
		end
	end
	-- Veins come where the player is.
	local busy = self.schedule.running ~= nil or not mayStart(self, now, "vein")
	local vein = Mining.stepVeins(self.veins, now, { self.at.floor }, self.progress.veinRate, busy)
	if vein and vein.kind == "VeinStarted" then
		Calm.started(self.calm, now)
		table.insert(report.veins, now)
		self.ignored = if chance(self, 1, self.veins.count, self.persona.veinShare) then nil else vein.vein
	end
	stepEvents(self, now)
	if self.rush and next(stats.soldCount) then
		Rush.tally(self.tally, now, stats.soldCount)
	end

	local tick = math.floor(now * Grid.TICKS_PER_SECOND + 0.5)
	if tick % Grid.TICKS_PER_SECOND == 0 then
		local second = tick // Grid.TICKS_PER_SECOND
		local rush = self.rush
		if rush then
			-- Not while the guide is teaching layer 1, nor while a boost would throw the measured pace off.
			local canOffer = (self.progress.deepest > 1 or self.progress.recores > 0)
				and Rush.settled(now, self.boostedUntil)
			if Rush.stalled(rush, now, Rush.selling(self.tally, now)) then
				heardRush(self, Rush.drop(rush, now))
			end
			local rates = Rush.rates(self.tally, now, self.tallySince, true)
			heardRush(self, Rush.step(rush, now, canOffer, rates, Wallet.liveRate(self.rate, now)))
		end
		self.salesAt[second] = self.sales
		if second <= Settings.openingSeconds then
			noteMoment(self, second)
		end
		if second % Settings.sampleSeconds == 0 then
			local window = math.min(second, Settings.incomeSeconds)
			table.insert(report.samples, {
				time = second,
				cash = self.wallet.cash,
				income = (self.sales - (self.salesAt[second - window] or 0)) / window,
				lifetime = self.wallet.lifetime,
			})
			local offer = offerOf(self, "core_boost")
			if offer then
				table.insert(report.paybacks, { time = second, seconds = offer.payback })
			end
			table.insert(self.madeAt, { time = second, counts = table.clone(self.made) })
		end
	end
end

-- Spends the player's time on something.
local function spend(self: Bot, activity: Activity, seconds: number)
	local start = self:now()
	local arrived = self.arrived
	self.freeAt = math.max(self.freeAt, start) + seconds * self.persona.slowness
	while self:now() + TICK_SECONDS / 2 <= self.freeAt and not self.report.finished do
		step(self)
		-- Breaking through takes the player down to the new layer, whatever they were doing.
		if self.arrived ~= arrived then
			self.freeAt = self:now()
			break
		end
	end
	local finish = self:now()
	if finish <= start then
		return
	end
	local spans = self.report.spans
	local last = spans[#spans]
	if last and last.activity == activity and last.finish == start then
		last.finish = finish
	else
		table.insert(spans, { activity = activity, start = start, finish = finish })
	end
end

-- Getting about ---------------------------------------------------------------------------------------------------

-- How long it takes to get somewhere, at normal speed.
local function walkSeconds(self: Bot, floor: number, x: number, z: number): number
	local at = self.at
	if at.floor == floor then
		return distanceBetween(at.x, at.z, x, z) / Settings.walkSpeed
	end
	local distance = distanceBetween(at.x, at.z, PAD_X, PAD_Z) + distanceBetween(PAD_X, PAD_Z, x, z)
	return distance / Settings.walkSpeed + Settings.liftSeconds
end

local function walk(self: Bot, activity: Activity, floor: number, x: number, z: number)
	local seconds = walkSeconds(self, floor, x, z)
	if seconds > 0 then
		spend(self, activity, seconds)
		self.at = { floor = floor, x = x, z = z }
	end
end

-- Opens or closes build mode.
local function setBuilding(self: Bot, isBuilding: boolean)
	if self.isBuilding ~= isBuilding then
		self.isBuilding = isBuilding
		spend(self, if isBuilding then "build" else "mine", Settings.buildModeSeconds)
	end
end

-- Gets close enough to build on a cell.
local function approach(self: Bot, floor: number, cellX: number, cellZ: number)
	setBuilding(self, true)
	local x, z = (cellX + 0.5) * CELL, (cellZ + 0.5) * CELL
	local fromX, fromZ = PAD_X, PAD_Z
	if self.at.floor == floor then
		fromX, fromZ = self.at.x, self.at.z
	end
	local distance = distanceBetween(fromX, fromZ, x, z)
	local toX, toZ = towards(fromX, fromZ, x, z, distance - Settings.buildReach)
	walk(self, "build", floor, toX, toZ)
end

-- Building --------------------------------------------------------------------------------------------------------

-- The buildings touching the cells that an operation clears.
local function inTheWay(
	self: Bot,
	floor: number,
	x0: number,
	z0: number,
	x1: number,
	z1: number
): { Types.BuildingInfo }
	local found: { Types.BuildingInfo } = {}
	local seen: { [number]: boolean } = {}
	for x = x0, x1 do
		for z = z0, z1 do
			local building = self.world:buildingAt(PLOT, floor, x, z)
			if building and building.id > 0 and not seen[building.id] then
				seen[building.id] = true
				table.insert(found, building)
			end
		end
	end
	return found
end

-- What an operation costs, less what it pays back, with these buildings owned. Counts what it changes.
local function priceOf(self: Bot, op: Op, owned: Prices.Owned): number
	if op.kind == "place" then
		local cost = Prices.place(op.typeId, op.floor, Prices.owned(owned, op.typeId, op.floor))
		Prices.adjust(owned, { typeId = op.typeId, floor = op.floor }, 1)
		return cost
	elseif op.kind == "clear" then
		local removed = inTheWay(self, op.floor, op.x0, op.z0, op.x1, op.z1) :: { any }
		local refund = Prices.refundAll(removed, owned)
		for _, building in removed do
			Prices.adjust(owned, building, -1)
		end
		return -refund
	elseif op.kind == "tier" then
		local building = self.world:buildingAt(PLOT, op.floor, op.x, op.z)
		local typeId = op.typeId or (building and building.typeId)
		return if typeId then Prices.upgrade(typeId, op.floor, op.tier) else 0
	end
	return 0
end

local function copyOwned(self: Bot): Prices.Owned
	local owned: Prices.Owned = {}
	for typeId, floors in self.owned do
		owned[typeId] = table.clone(floors)
	end
	return owned
end

-- The cash a step takes: enough for each thing in turn. Also what it comes to in the end.
local function stepPrice(self: Bot, plan: Step): (number, number)
	local owned = copyOwned(self)
	local sum, most = 0, 0
	for _, op in plan.ops do
		sum += priceOf(self, op, owned)
		most = math.max(most, sum)
	end
	return most, sum
end

-- Whether a floor is still being built again after a Recore.
local function isComingBack(self: Bot, floor: number): boolean
	local saved = self.saved and self.saved[floor]
	return saved ~= nil and #saved > 0 and not self.whole[floor]
end

-- Whether a step can be built, or, with `whole`, could be if every floor had been built again.
local function isUnlocked(self: Bot, plan: Step, whole: boolean?): boolean
	local progress = self.progress
	if plan.recore == "before" and not self.recoring or plan.recore == "after" and progress.recores == 0 then
		return false
	end
	local after = plan.after
	if after then
		local layer = progress.layers[after[1]]
		if layer == nil or layer.quest <= after[2] then
			return false
		end
	end
	for _, op in plan.ops do
		if op.floor > self.progress.deepest then
			return false
		elseif not whole and isComingBack(self, op.floor) then
			-- Building the rest of it again would undo this.
			return false
		elseif op.kind == "place" then
			if not Progress.isUnlocked(progress, op.typeId) then
				return false
			end
		elseif op.kind == "belt" then
			if not Progress.isUnlocked(progress, "belt") then
				return false
			end
		elseif op.kind == "tier" then
			local building = self.world:buildingAt(PLOT, op.floor, op.x, op.z)
			local typeId = op.typeId or (building and building.typeId)
			if typeId and not Progress.isUnlocked(progress, typeId, op.tier) then
				return false
			end
		end
	end
	return true
end

local stepById: { [string]: Step } = {}
for _, list in Plans do
	for _, plan in list do
		stepById[plan.id] = plan
	end
end

-- The first thing that a step still needs, or the step itself.
local function firstNeed(self: Bot, plan: Step): Step
	for _, id in plan.needs or {} :: { string } do
		if not self.done[id] then
			return firstNeed(self, stepById[id])
		end
	end
	return plan
end

-- Whether a step is for a forge that the player doesn't see the need of yet.
local function seemsNeedless(self: Bot, plan: Step): boolean
	local persona = self.persona
	local ratio = persona.drillsPerForge
	if ratio == nil or self:now() - self.goalAt > (persona.stalledSeconds or 0) then
		return false
	end
	for _, op in plan.ops do
		if op.kind == "place" and op.typeId == "forge" then
			local forges = Prices.owned(self.owned, "forge", op.floor)
			return forges > 0 and Prices.owned(self.owned, "drill", op.floor) < ratio * (forges + 1)
		end
	end
	return false
end

-- Whether a step only raises buildings a Level.
local function isTierOnly(plan: Step): boolean
	for _, op in plan.ops do
		if op.kind ~= "tier" then
			return false
		end
	end
	return true
end

-- Whether a persona who doesn't upgrade leaves a step out: one that only raises a Level, unless the quest under way asks
-- for that building at that Level, or `levels` says nothing else is left to buy.
local function isSkipped(self: Bot, plan: Step, levels: boolean?): boolean
	if self.persona.upgrades or levels or not isTierOnly(plan) then
		return false
	end
	local goal = Progress.haveGoal(self.progress) :: any
	if goal == nil or goal.tier == nil then
		return true
	end
	for _, op in plan.ops do
		local building = if op.kind == "tier" then self.world:buildingAt(PLOT, op.floor, op.x, op.z) else nil
		if building == nil or building.typeId ~= goal.id or (op :: any).tier > goal.tier then
			return true
		end
	end
	return false
end

-- The layers whose lists come first: the deepest, and before it, the one that makes what the quest under way asks for,
-- when that is an earlier one.
local function layerOrder(self: Bot): { number }
	local order = {}
	local active = Progress.active(self.progress)
	local item = active and (active.goal :: any).item
	local from = if item then Sources.layerOf(item) else nil
	if from and from < self.progress.deepest then
		table.insert(order, from)
	end
	for layer = self.progress.deepest, 1, -1 do
		if layer ~= from or #order == 0 then
			table.insert(order, layer)
		end
	end
	return order
end

-- The floors that the plans put each kind of building on, the first one.
local firstFloor: { [string]: number } = {}
for _, list in Plans do
	for _, plan in list do
		for _, op in plan.ops do
			if op.kind == "place" then
				firstFloor[op.typeId] = math.min(firstFloor[op.typeId] or math.huge, op.floor)
			end
		end
	end
end

-- Whether a step places or raises a building that a `have` goal asks for, when those stand below floor 1: the guide
-- sends the player to them, so the player goes for them first. Layer 1's own goals of so many Drills and Forges are left
-- to the order of its list.
local function isForHave(self: Bot, plan: Step, goal: any): boolean
	if (firstFloor[goal.id] or 1) <= 1 then
		return false
	end
	for _, op in plan.ops do
		if op.kind == "place" and op.typeId == goal.id then
			return true
		elseif goal.tier and op.kind == "tier" and op.tier <= goal.tier then
			local building = self.world:buildingAt(PLOT, op.floor, op.x, op.z)
			if building and building.typeId == goal.id then
				return true
			end
		end
	end
	return false
end

-- The steps that start making each thing, by what a goal calls it.
local makers: { [string]: { Step } } = {}
for _, list in Plans do
	for _, plan in list do
		local makes = plan.makes
		if makes then
			makers[makes] = makers[makes] or {}
			table.insert(makers[makes], plan)
		end
	end
end

-- The step that the goal under way calls for, if there is one that can be built now: for a `have` goal, one that adds to
-- it, and for one of something that nothing on the plot makes yet, whatever starts making it. For gems, a line on each
-- floor's own Geode rocks counts, as more of them is all that helps.
local function stepForGoal(self: Bot): Step?
	local active = Progress.active(self.progress)
	if active == nil or active.met then
		return nil
	end
	local goal = active.goal :: any
	local function ready(plan: Step): Step?
		local first = firstNeed(self, plan)
		return if isUnlocked(self, plan) and isUnlocked(self, first) then first else nil
	end
	if goal.kind == "have" then
		for layer = 1, self.progress.deepest do
			for _, plan in Plans[layer] do
				if not self.done[plan.id] and isForHave(self, plan, goal) then
					local first = ready(plan)
					if first then
						return first
					end
				end
			end
		end
		return nil
	end
	local list = makers[goal.item or goal.tag] or {} :: { Step }
	if goal.kind == "sell" then
		for _, plan in list do
			if self.done[plan.id] then
				return nil
			end
		end
	end
	for index = #list, 1, -1 do
		local plan = list[index]
		if not self.done[plan.id] then
			local first = ready(plan)
			if first then
				return first
			end
		end
	end
	return nil
end

-- A floor that has to be whole again after a Recore before the line that the goal under way calls for can go up.
local function floorForGoal(self: Bot): number?
	local active = Progress.active(self.progress)
	if active == nil or active.met or active.goal.kind ~= "sell" then
		return nil
	end
	local list = makers[(active.goal :: any).item] or {} :: { Step }
	for _, plan in list do
		if self.done[plan.id] then
			return nil
		end
	end
	for index = #list, 1, -1 do
		local plan = list[index]
		local first = firstNeed(self, plan)
		if isUnlocked(self, plan, true) and isUnlocked(self, first, true) then
			for _, each in { first, plan } do
				for _, op in each.ops do
					if isComingBack(self, op.floor) then
						return op.floor
					end
				end
			end
		end
	end
	return nil
end

-- What to build next. If that is nothing, the first thing that is still locked. A persona who doesn't upgrade looks at
-- the Levels only when there is nothing else (`levels`).
local function nextStep(self: Bot, levels: boolean?): (Step?, Step?)
	local locked: Step?, needless: Step? = nil, nil
	if not levels then
		local wanted = stepForGoal(self)
		if wanted then
			return wanted, nil
		end
	end
	for _, layer in layerOrder(self) do
		for _, plan in Plans[layer] do
			if self.done[plan.id] then
				continue
			end
			local first = firstNeed(self, plan)
			if isSkipped(self, plan, levels) or isSkipped(self, first, levels) then
				continue
			elseif not (isUnlocked(self, plan) and isUnlocked(self, first)) then
				locked = locked or first
			elseif first == plan and seemsNeedless(self, first) then
				-- Something that a later step needs isn't needless.
				needless = needless or first
			else
				return first, nil
			end
		end
	end
	if needless == nil and not levels and not self.persona.upgrades then
		local level = nextStep(self, true)
		if level then
			return level, locked
		end
	end
	return needless, locked
end

-- Everything that could be built now.
local function openSteps(self: Bot): { Open }
	local list = self.open
	if list == nil then
		list = {} :: { Open }
		for layer = 1, self.progress.deepest do
			for _, plan in Plans[layer] do
				if
					not self.done[plan.id]
					and firstNeed(self, plan) == plan
					and isUnlocked(self, plan)
					and not isSkipped(self, plan)
				then
					table.insert(list :: { Open }, { plan = plan, price = (stepPrice(self, plan)) })
				end
			end
		end
		self.open = list
	end
	return list :: { Open }
end

-- Something so cheap that it doesn't delay what the player is saving up for: the dearest there is.
local function bargain(self: Bot, limit: number): Step?
	local best: Step?, most = nil, 0
	for _, open in openSteps(self) do
		if open.price > most and open.price <= limit and not seemsNeedless(self, open.plan) then
			best, most = open.plan, open.price
		end
	end
	return best
end

-- What a node gives in turn, when it is mined by hand. Any gem will do for a geode.
local function givesOf(node: Types.NodeDef): { string }
	return if node.item == "geode" then { "gem_common" } else node.cycle or { node.item }
end

-- What hand-mining ore on the deepest floor earns a second, going flat out.
local function handRate(self: Bot): number
	local value = 0
	for _, node in Content.floors[self.progress.deepest].nodes do
		if Lookup.items[node.item].kind == "ore" then
			local sum = 0
			local gives = givesOf(node)
			for _, item in gives do
				sum += Lookup.items[item].value
			end
			value = math.max(value, sum / #gives)
		end
	end
	local perHit = value * Upgrades.orePerHit(self.levels) * Upgrades.salePermille(self.levels) / 1000
	return perHit / (Settings.swingSeconds * self.persona.slowness)
end

-- Cash a second from sales lately.
local function incomeNow(self: Bot): number
	local second = math.floor(self:now())
	local window = math.min(second, Settings.incomeSeconds)
	return if window > 0 then (self.sales - (self.salesAt[second - window] or 0)) / window else 0
end

-- The whole plot's upgrades -----------------------------------------------------------------------------------------

-- Whether an upgrade's next level is of use and on sale, and what it would pay.
function offerOf(self: Bot, id: string): Offer?
	local levels = self.levels
	if not Upgrades.isOnSale(levels, id, self.progress) then
		return nil
	end
	local price = (Upgrades.price(levels, id) :: Upgrades.Price).amount
	local now, after = Upgrades.current(levels, id), Upgrades.next(levels, id) :: Upgrades.Level
	local income = incomeNow(self)
	local payback = price / math.max(income, 0.01) * Settings.comfortFactor
	if id == "core_boost" then
		local more = (after.salePermille :: number) / (now.salePermille :: number) - 1
		payback = price / math.max(income * more, 0.01)
	elseif id == "pickaxe_power" then
		local more = (after.orePerHit :: number) / (now.orePerHit :: number) - 1
		payback = price / (handRate(self) * more * Settings.miningShare)
	elseif id == "bigger_bag" and Upgrades.slots(levels) >= Upgrades.orePerHit(levels) * Settings.bagHits then
		payback = price / math.max(income, 0.01) * Settings.needlessFactor
	end
	return { id = id, price = price, payback = payback }
end

local TRACKS = { "core_boost", "belt_speed" }
local MINING_TRACKS = { "pickaxe_power", "bigger_bag" }

local function offers(self: Bot): { Offer }
	local list: { Offer } = {}
	local groups: { { string } } = if self.persona.mines then { TRACKS, MINING_TRACKS } else { TRACKS }
	for _, ids in groups do
		for _, id in ids do
			local offer = offerOf(self, id)
			if offer then
				table.insert(list, offer)
			end
		end
	end
	return list
end

function canBuyNow(self: Bot): boolean
	local cash = self.wallet.cash
	for _, open in openSteps(self) do
		if open.price <= cash then
			return true
		end
	end
	for _, offer in offers(self) do
		if offer.price <= cash then
			return true
		end
	end
	return false
end

-- The upgrade to buy before the next step, which costs `saving`: whatever pays for itself soonest, if that is soon
-- and it costs no more. With no step to build, any will do.
local function pickOffer(self: Bot, saving: number?): Offer?
	local best: Offer? = nil
	for _, offer in offers(self) do
		local good = saving == nil or offer.payback <= Settings.paybackSeconds and offer.price <= saving
		if good and (best == nil or offer.payback < best.payback) then
			best = offer
		end
	end
	return best
end

-- What a step is mainly for: its dearest part.
local function kindOf(self: Bot, plan: Step): string?
	local kind: string? = nil
	local most = 0
	for _, op in plan.ops do
		if op.kind == "place" or op.kind == "tier" then
			local price = priceOf(self, op, copyOwned(self))
			if price > most then
				most = price
				if op.kind == "place" then
					kind = op.typeId
				else
					local building = self.world:buildingAt(PLOT, op.floor, op.x, op.z)
					local typeId = op.typeId or (building and building.typeId)
					kind = if typeId then `{typeId} Mk {op.tier}` else nil
				end
			end
		end
	end
	return kind
end

-- The different kinds of thing that the player could have now, or soon at this income.
local function choicesNow(self: Bot): { string }
	local budget = self.wallet.cash + incomeNow(self) * Settings.soonSeconds
	local found: { [string]: boolean } = {}
	for _, open in openSteps(self) do
		local kind = kindOf(self, open.plan)
		if kind and open.price <= budget then
			found[kind] = true
		end
	end
	for _, offer in offers(self) do
		if offer.price <= budget then
			found[offer.id] = true
		end
	end
	local list = {}
	for kind in found do
		table.insert(list, kind)
	end
	table.sort(list)
	return list
end

-- Pays for something. `reason` is the step it is for, or the upgrade it is.
-- `again` is for one more level in the same visit to the Shop, which counts as part of the purchase before.
local function buy(
	self: Bot,
	reason: string,
	what: string,
	floor: number,
	price: number,
	payback: number?,
	again: boolean?
)
	local choices = if price > 0 and not again then choicesNow(self) else {}
	assert(Wallet.spend(self.wallet, { currency = "cash", amount = price }), `{reason}: can't afford {what}`)
	self.open = nil
	if what == "drill" and floor == self.fresh then
		self.fresh = nil
	end
	if again then
		local visit = self.report.purchases[#self.report.purchases]
		visit.price += price
		visit.levels = (visit.levels or 1) + 1
	elseif price > 0 then
		self.spree += 1
		table.insert(self.report.purchases, {
			time = self:now(),
			what = what,
			floor = floor,
			price = price,
			step = reason,
			choices = choices,
			payback = payback,
		})
	end
end

-- Notes a building that was put down or raised.
local function useBuilding(self: Bot, typeId: string, tier: number, settings: any)
	local isLane = Upgrades.isLane(typeId)
	use(self, Uses.building(typeId, if isLane then 1 else tier))
	if settings.filter then
		use(self, if settings.filter == "any_variant" then "sorter filter any_variant" else "sorter filter an item")
	elseif typeId == "lift" then
		use(self, if (settings.config or 0) % 2 == 1 then "lift up" else "lift down")
	end
end

local function mistake(self: Bot, plan: Step, message: string)
	table.insert(self.report.errors, `{plan.id}: {message}`)
end

-- Does one part of a step.
local function carryOut(self: Bot, plan: Step, op: Op)
	local world = self.world
	if op.kind == "belt" then
		local cells = op.cells
		approach(self, op.floor, cells[1].x, cells[1].z)
		spend(self, "build", Settings.dragSeconds + Settings.dragCellSeconds * #cells)
		local level = Upgrades.placeTier(self.levels, "belt")
		for _, cell in cells do
			local x, z, rot = cell.x, cell.z, cell.rot
			local floor = op.floor
			useBuilding(self, "belt", level, {})
			world:apply(PLOT, { kind = "Place", typeId = "belt", floor = floor, x = x, z = z, rot = rot, tier = level })
		end
	elseif op.kind == "place" then
		approach(self, op.floor, op.x, op.z)
		spend(self, "build", Settings.placeSeconds)
		buy(self, plan.id, op.typeId, op.floor, priceOf(self, op, self.owned))
		local x, z, rot = op.x, op.z, op.rot
		local level = Upgrades.placeTier(self.levels, op.typeId)
		useBuilding(self, op.typeId, level, op)
		world:apply(PLOT, {
			kind = "Place",
			typeId = op.typeId,
			floor = op.floor,
			x = x,
			z = z,
			rot = rot,
			tier = level,
			filter = op.filter,
			config = op.config,
		})
		step(self)
		local building = world:buildingAt(PLOT, op.floor, x, z)
		local def = Lookup.buildings[op.typeId]
		if building and def.kind == "drill" then
			table.insert(self.drills, building.id)
		elseif building and op.typeId == "cracker" then
			self.cracks = true
		elseif building and def.kind == "seller" then
			table.insert(self.portals, { floor = op.floor, box = boxOf(x, z, def.width, def.depth) })
		end
	elseif op.kind == "clear" then
		approach(self, op.floor, op.x0, op.z0)
		spend(self, "build", Settings.clearSeconds)
		local removed = inTheWay(self, op.floor, op.x0, op.z0, op.x1, op.z1)
		if #removed == 0 then
			mistake(self, plan, `nothing to clear at {op.x0}, {op.z0} on floor {op.floor}`)
		end
		Wallet.giveBack(self.wallet, -priceOf(self, op, self.owned))
		for _, building in removed do
			world:apply(PLOT, { kind = "Remove", id = building.id })
		end
		step(self)
	elseif op.kind == "tier" then
		local building = world:buildingAt(PLOT, op.floor, op.x, op.z)
		if building == nil then
			mistake(self, plan, `nothing to upgrade at {op.x}, {op.z} on floor {op.floor}`)
			return
		end
		approach(self, op.floor, op.x, op.z)
		spend(self, "build", Settings.tierSeconds)
		buy(self, plan.id, `{building.typeId} Mk {op.tier}`, op.floor, priceOf(self, op, self.owned))
		useBuilding(self, building.typeId, op.tier, {})
		world:apply(PLOT, { kind = "SetTier", id = building.id, tier = op.tier })
	end
end

-- Rides down to a layer just reached and reads its quest. Set further down.
local arrive: (self: Bot) -> ()

-- The first Drill of a layer just reached, if it can go in now.
local function firstDrill(self: Bot): Step?
	local first = self.fresh and Plans[self.fresh][1]
	local op = first and first.ops[1]
	if first and op and op.kind == "place" and op.typeId == "drill" and not self.done[first.id] then
		return if isUnlocked(self, first) then first else nil
	end
	return nil
end

local function build(self: Bot, plan: Step)
	local _, net = stepPrice(self, plan)
	table.insert(self.report.steps, { time = self:now(), id = plan.id, about = plan.about, price = net })
	-- On a new layer the quest makes the first Drill an easy choice.
	local opening = plan.ops[1]
	local obvious = self.fresh ~= nil and opening.kind == "place" and opening.typeId == "drill"
	if opening.kind ~= "tier" and not obvious then
		spend(self, "build", Settings.decideSeconds)
	end
	for _, op in plan.ops do
		if self.report.finished then
			return
		end
		carryOut(self, plan, op)
		-- A breakthrough part way through: the new layer's first Drill goes in before the rest.
		local first = if self.arrived then firstDrill(self) else nil
		if first and first ~= plan then
			arrive(self)
			if Prices.canAfford(self.wallet.cash, (stepPrice(self, first))) then
				build(self, first)
			end
		end
	end
	self.done[plan.id] = true
	for _, id in plan.replaces or {} :: { string } do
		self.done[id] = true
	end
	self.open = nil
end

-- Mining ----------------------------------------------------------------------------------------------------------

-- Whether the player feels like mining.
local function wantsToMine(self: Bot): boolean
	local persona = self.persona
	-- The guide asks for it until the first forge.
	local isGuided = self.progress.deepest == 1 and self.progress.layers[1].quest <= GUIDED_QUESTS
	if not persona.mines or #self.drills == 0 or isGuided then
		return persona.mines or #self.drills == 0
	end
	local habit = persona.habit
	return habit == nil or self:now() % (habit.mineSeconds + habit.restSeconds) < habit.mineSeconds
end

-- Where to stand to hit a node on the deepest floor: on the side that the player comes from, or where they are if that
-- is near enough.
local function spotFor(self: Bot, node: Types.NodeDef): (number, number)
	local fromX, fromZ = PAD_X, PAD_Z
	if self.at.floor == self.progress.deepest then
		fromX, fromZ = self.at.x, self.at.z
	end
	local x, z, distance = nearest(boxOf(node.x, node.z, Content.nodeSize, Content.nodeSize), fromX, fromZ)
	if distance <= Settings.mineReach + 0.01 then
		return fromX, fromZ
	end
	return towards(x, z, fromX, fromZ, Settings.mineReach)
end

-- Whether there is a drill on a node.
local function isTaken(self: Bot, floor: number, node: Types.NodeDef): boolean
	local building = self.world:buildingAt(PLOT, floor, node.x, node.z)
	return building ~= nil and building.id > 0
end

-- What to mine for the active quest, if mining helps.
local function questNode(self: Bot): string?
	local active = Progress.active(self.progress)
	-- Nothing counts towards a quest that waits to be claimed.
	if active and not active.met then
		for _, node in Content.floors[active.layer].nodes do
			for _, item in givesOf(node) do
				if Progress.counts(active.goal, item, true) then
					-- One Geode Cracker outdoes the pickaxe, which does better on ore.
					return if node.item == "geode" and self.cracks then nil else node.item
				end
			end
		end
	end
	return nil
end

-- The node that gives what a Rush Quest asks for, if the player is pushing for it and it is an ore on the deepest floor.
local function rushNode(self: Bot): string?
	local offer = self.rush and self.rush.active
	if offer == nil or not self.pushing then
		return nil
	end
	for _, node in Content.floors[self.progress.deepest].nodes do
		if node.item ~= "geode" and table.find(givesOf(node), offer.item) then
			return node.item
		end
	end
	return nil
end

-- A meteor on the floor the player mines on, if they go for them.
local function meteorHere(self: Bot): Meteor?
	for _, meteor in self.meteors do
		if meteor.floor == self.progress.deepest then
			return meteor
		end
	end
	return nil
end

-- The node to mine: a geode if a quest wants gems, or else the Hyper Vein, or else what a Rush Quest wants, or else the
-- ore nearest the Core. One with a drill on it looks taken, so those come last.
local function pickNode(self: Bot): (Types.NodeDef, Mining.Vein?)
	local floor = self.progress.deepest
	local wantsGems = questNode(self) == "geode"
	local vein = wantedVein(self)
	if vein and vein.floor == floor and not wantsGems then
		return vein.node, vein
	end
	local wanted = if wantsGems then "geode" else rushNode(self)
	local nodes = Content.floors[floor].nodes
	local best, bestDistance = nodes[1], math.huge
	for _, node in nodes do
		if if wanted then node.item == wanted else node.item ~= "geode" then
			local half = Content.nodeSize / 2
			local _, _, distance = nearest(CORE, (node.x + half) * CELL, (node.z + half) * CELL)
			if isTaken(self, floor, node) then
				distance += Grid.SIZE * CELL * 2
			end
			if distance < bestDistance then
				best, bestDistance = node, distance
			end
		end
	end
	return best, nil
end

-- Walks to the nearest place to sell on this floor, and sells.
local function goAndSell(self: Bot)
	setBuilding(self, false)
	spend(self, "mine", Settings.turnSeconds)
	local at = self.at
	local bestX, bestZ, best = nearest(CORE, at.x, at.z)
	for _, portal in self.portals do
		if portal.floor == at.floor then
			local x, z, distance = nearest(portal.box, at.x, at.z)
			if distance < best then
				bestX, bestZ, best = x, z, distance
			end
		end
	end
	local range = Content.handTools.backpack.sellRangeStuds - Settings.sellMargin
	local x, z = towards(at.x, at.z, bestX, bestZ, best - range)
	walk(self, "mine", at.floor, x, z)
	step(self)
end

-- Whether it is time to sell what is in the backpack. `target` is the cash being saved up for.
local function shouldSell(self: Bot, target: number?, vein: Mining.Vein?): boolean
	local mining = self.mining
	local count = Mining.bagCount(mining)
	if count == 0 then
		return false
	end
	local active = Progress.active(self.progress)
	if active and active.met then
		active = nil
	end
	local value, wanted = 0, 0
	for item, held in mining.bag do
		value += Lookup.items[item].value * held
		if active and Progress.counts(active.goal, item, true) then
			wanted += held
		end
	end
	if active and wanted >= active.goal.count - active.sold then
		return true
	elseif target and self.wallet.cash < target and self.wallet.cash + value >= target then
		return true
	end
	-- A full backpack doesn't stop a vein from being hit until it bursts.
	local bursting = vein ~= nil and vein.hits < Content.handTools.hyperVein.hitsToOvercharge
	return count >= Upgrades.slots(self.levels) and not bursting
end

-- Hits a meteor on the floor, or walks to it, or sells first if the backpack is full.
local function mineMeteor(self: Bot, meteor: Meteor, target: number?)
	if Mining.bagCount(self.mining) >= Upgrades.slots(self.levels) or shouldSell(self, target, nil) then
		goAndSell(self)
		return
	end
	setBuilding(self, false)
	local fromX, fromZ = self.at.x, self.at.z
	local x, z, distance = nearest(boxOf(meteor.x, meteor.z, Content.nodeSize, Content.nodeSize), fromX, fromZ)
	if self.at.floor ~= meteor.floor or distance > Settings.mineReach + 0.01 then
		local toX, toZ = towards(x, z, fromX, fromZ, Settings.mineReach)
		spend(self, "mine", Settings.turnSeconds)
		walk(self, "mine", meteor.floor, toX, toZ)
		return
	end
	spend(self, "mine", Settings.swingSeconds)
	Strikes.hitMeteor(meteor.meteor, self.mining, self:now(), self.levels)
	local running = self.schedule.running
	if running and running.kind == "meteorShower" then
		self.tookPart = true
	else
		use(self, "miniMeteor")
	end
end

-- One swing of the pickaxe, or a walk to where one is needed.
local function mine(self: Bot, target: number?)
	local floor = self.progress.deepest
	local node, vein = pickNode(self)
	local meteor = meteorHere(self)
	if vein == nil and meteor then
		mineMeteor(self, meteor, target)
		return
	end
	if shouldSell(self, target, vein) then
		goAndSell(self)
		return
	end
	setBuilding(self, false)
	local x, z = spotFor(self, node)
	if self.at.floor ~= floor or distanceBetween(self.at.x, self.at.z, x, z) > 0.01 then
		spend(self, "mine", Settings.turnSeconds)
		walk(self, "mine", floor, x, z)
		return
	end

	spend(self, "mine", Settings.swingSeconds)
	-- The vein may have run out during the swing.
	local isVein = vein ~= nil and self.veins.active == vein
	local hit = Mining.hit(self.mining, self:now(), node.item, self.levels, isVein, node.cycle)
	use(self, "pickaxe")
	if hit.kind == "Gem" then
		use(self, "geode")
	end
	if vein and isVein and Mining.hitVein(vein) then
		self.world:apply(PLOT, Mining.overcharge(buildings(self), floor, self.world:tick(PLOT)))
		self.boostedUntil = self:now() + Content.handTools.hyperVein.overchargeSeconds
		table.insert(self.report.overcharges, self:now())
		use(self, "hyperVein")
	end
end

-- Whether mining for cash beats waiting for it.
local function miningIsFaster(self: Bot, target: number): boolean
	local needed = target - self.wallet.cash
	local passive = Wallet.liveRate(self.rate, self:now())
	local waitTime = if passive > 0 then needed / passive else math.huge
	local node = pickNode(self)
	local x, z = spotFor(self, node)
	local mineTime = walkSeconds(self, self.progress.deepest, x, z) + needed / (passive + handRate(self))
	return waitTime - mineTime > Settings.mineSavesSeconds
end

-- Whether the goal under way is for ore, and a few swings of the pickaxe would fill it: the card asks for it, and it is
-- the quickest way.
local function goalByHand(self: Bot): boolean
	local active = Progress.active(self.progress)
	local item = questNode(self)
	if active == nil or item == nil or item == "geode" then
		return false
	end
	local gives = 0
	for _, node in Content.floors[active.layer].nodes do
		if node.item == item then
			local list = givesOf(node)
			for _, each in list do
				gives += if Progress.counts(active.goal, each, true) then 1 / #list else 0
			end
			break
		end
	end
	local held = 0
	for each, count in self.mining.bag do
		held += if Progress.counts(active.goal, each, true) then count else 0
	end
	local left = active.goal.count - active.sold - held
	local swings = math.ceil(left / (gives * Upgrades.orePerHit(self.levels)))
	return swings * Settings.swingSeconds * self.persona.slowness <= Settings.handGoalSeconds
end

-- Deciding --------------------------------------------------------------------------------------------------------

local function stopWaiting(self: Bot)
	local waiting = self.waiting
	self.waiting = nil
	if waiting and self:now() - waiting.start > Settings.waitSeconds then
		waiting.finish = self:now()
		waiting.mined = self.byHand - waiting.mined
		waiting.couldMine = handRate(self) * (waiting.finish - waiting.start)
		table.insert(self.report.waits, waiting)
	end
end

-- Keeps track of whether there is anything to buy.
local function noteIdle(self: Bot, isIdle: boolean)
	local since = self.idleSince
	if isIdle then
		self.idleSince = since or self:now()
	elseif since then
		table.insert(self.report.idles, { start = since, finish = self:now() })
		self.idleSince = nil
	end
end

-- An upgrade that can be paid for now and is wanted next: what pays for itself soonest, or anything that costs next to
-- nothing. `saving` is the price of the next step, if there is one.
local function nextOffer(self: Bot, saving: number?): Offer?
	local cash = self.wallet.cash
	local offer = pickOffer(self, saving)
	if offer then
		return if Prices.canAfford(cash, offer.price) then offer else nil
	elseif saving and Prices.canAfford(cash, saving) then
		return nil
	end
	local limit = math.min(cash, incomeNow(self) * Settings.bargainSeconds)
	for _, other in offers(self) do
		if other.price <= limit then
			return other
		end
	end
	return nil
end

-- Goes to the Shop for an upgrade, and buys whatever else there is wanted next before closing it: one press more for
-- each. `saving` is as for nextOffer. The Offline Vault is on the same screen, and Sparks buy nothing else.
local function take(self: Bot, first: Offer, saving: number?)
	spend(self, "build", Settings.shopSeconds)
	local offer: Offer? = first
	local again = false
	while offer and not self.report.finished do
		buy(self, offer.id, offer.id, 0, offer.price, offer.payback, again)
		Upgrades.raise(self.levels, offer.id)
		use(self, `upgrade {offer.id}`)
		if Upgrades.next(self.levels, offer.id) == nil then
			use(self, `upgrade {offer.id} to the top`)
		end
		for _, command in Upgrades.beltCommands(self.levels, buildings(self)) do
			self.world:apply(PLOT, command)
		end
		if nextOffer(self, saving) == nil then
			break
		end
		if not again then
			again = true
			use(self, "several levels in one visit")
		end
		spend(self, "build", Settings.shopAgainSeconds)
		-- What is wanted may have changed during the press.
		offer = nextOffer(self, saving)
	end
	local funds = { cash = 0, sparks = self.wallet.sparks }
	while Upgrades.canBuy(self.levels, "offline_vault", funds, self.progress) do
		Wallet.spend(self.wallet, Upgrades.price(self.levels, "offline_vault") :: Upgrades.Price)
		Upgrades.raise(self.levels, "offline_vault")
		use(self, "upgrade offline_vault")
		if Upgrades.next(self.levels, "offline_vault") == nil then
			use(self, "upgrade offline_vault to the top")
		end
		funds.sparks = self.wallet.sparks
	end
end

-- After a Recore ----------------------------------------------------------------------------------------------------

-- Looks over what is on the plot.
local function takeStock(self: Bot)
	self.drills = {}
	self.portals = {}
	self.cracks = false
	for _, building in buildings(self) do
		local def = Lookup.buildings[building.typeId]
		if def.kind == "drill" then
			table.insert(self.drills, building.id)
		elseif building.typeId == "cracker" then
			self.cracks = true
		elseif def.kind == "seller" then
			local box = boxOf(building.x, building.z, def.width, def.depth)
			table.insert(self.portals, { floor = building.floor, box = box })
		end
	end
	self.owned = Prices.count(self.world:layout(PLOT))
	self.open = nil
end

local function recore(self: Bot)
	local report = self.report
	stopWaiting(self)
	for _, list in Plans do
		for _, plan in list do
			if plan.recore == "before" and not self.done[plan.id] and isUnlocked(self, plan) then
				build(self, plan)
			end
		end
	end
	self.recoring = false
	step(self)
	local saved = Blueprints.capture(self.world:layout(PLOT), self.saved)
	self.saved = saved
	self.plans = RebuildPlans.new(saved)
	self.whole = {}
	self.rebuilt = {}
	local lifetime = self.wallet.lifetime
	local shards = Recore.apply(self.wallet, self.progress, self.levels)
	self.claimAt, self.descendAt = nil, nil
	local now = self:now()
	table.insert(report.recores, { time = now, shards = shards, lifetime = lifetime })
	local ended = layerReport(self)
	ended.finish = now
	ended.done = true
	table.insert(report.layers, newLayer(1, runOf(self), now))

	self.world:removePlot(PLOT)
	self.world:addPlot(PLOT, report.seed)
	self.since = now
	self.refusing, self.jams = {}, {}
	for _, command in Progress.recipeCommands(self.progress) do
		self.world:apply(PLOT, command)
	end
	self.veins.active = nil
	self.ignored = nil
	-- The factory has gone, and the events' rocks on its floors with it.
	table.clear(self.meteors)
	self.fast = false
	self.tally = Rush.newTally(now)
	self.tallySince = now
	if self.rush then
		heardRush(self, Rush.drop(self.rush, now))
	end
	takeStock(self)
	spend(self, "read", Settings.breakthroughSeconds)
	self.at = { floor = 1, x = CORE_X, z = CORE.z0 - 2 * CELL }
end

-- What it would take to build a floor again with the cash there is now.
local function rebuildOf(self: Bot, floor: number): Blueprints.Rebuild
	local now = {
		view = self.world:placement(PLOT),
		owned = self.owned,
		levels = self.levels,
		recipes = self.progress.recipes,
	}
	return (self.plans :: RebuildPlans.RebuildPlans):plan(now, floor, self.wallet.cash)
end

-- A floor to build again as it was, if any, and what with the cash there is now: one with something cheap, or else the
-- one that is least far along, with a lead for the deepest. `needed`, the one that the quest waits on, comes before any.
local function nextRebuild(self: Bot, needed: number?): (number?, Blueprints.Rebuild?)
	local saved = self.saved
	if saved == nil then
		return nil, nil
	end
	local best: number?, bestRebuild: Blueprints.Rebuild?, bestWorth = nil :: number?, nil, math.huge
	local cheap = incomeNow(self) * Settings.cheapSeconds
	-- The floors feed each other, so they all come back at about the same pace: the one furthest behind goes first, and
	-- the floors above win a tie.
	for floor = 1, self.progress.deepest do
		if saved[floor] and not self.whole[floor] then
			local rebuild = rebuildOf(self, floor)
			if #rebuild.commands == 0 and rebuild.next == nil then
				-- What waits for a layer that is still locked is no reason not to go on.
				self.whole[floor] = rebuild.waitsFor == nil or rebuild.waitsFor > self.progress.deepest
				continue
			elseif floor == needed then
				return floor, rebuild
			end
			local price = if #rebuild.commands > 0 then rebuild.price else rebuild.next :: number
			local spent = self.rebuilt[floor] or 0
			local share = spent / math.max(1, spent + math.max(rebuild.price, 0) + rebuild.left)
			-- Something cheap comes first. The quest is on the deepest floor, so that one may get further ahead.
			if floor == self.progress.deepest then
				share -= Settings.rebuildLead
			end
			local worth = if price <= cheap then share - 2 else share
			if worth < bestWorth then
				best, bestRebuild, bestWorth = floor, rebuild, worth
			end
		end
	end
	return best, bestRebuild
end

-- Builds what of a floor there is cash for.
local function buildAgain(self: Bot, floor: number)
	spend(self, "build", Settings.placeSeconds)
	local rebuild = rebuildOf(self, floor)
	if self.report.finished or self.recoring or #rebuild.commands == 0 then
		return
	elseif rebuild.price < 0 then
		Wallet.giveBack(self.wallet, -rebuild.price)
	else
		buy(self, `floor-{floor}`, "rebuild", floor, rebuild.price)
		self.rebuilt[floor] = (self.rebuilt[floor] or 0) + rebuild.price
	end
	use(self, "rebuild a floor after a Recore")
	for _, command in rebuild.commands do
		self.world:apply(PLOT, command)
	end
	step(self)
	takeStock(self)
end

-- A building of the floors before the Recore that a `have` goal asks for, when putting it back by hand, or raising it,
-- beats waiting for the rebuild to get to it. What layer 1 asks for comes back in moments anyway. Also its price, and the
-- one there already.
local function wantedBack(self: Bot): (Types.LayoutBuilding?, number, Types.BuildingInfo?)
	local goal = Progress.haveGoal(self.progress) :: any
	if self.saved == nil or goal == nil or (firstFloor[goal.id] or 1) <= 1 then
		return nil, 0, nil
	end
	for floor = 1, self.progress.deepest do
		local entries: { Types.LayoutBuilding } = self.saved[floor] or {}
		for _, entry in entries do
			local there = self.world:buildingAt(PLOT, floor, entry.x, entry.z)
			-- Belts run through its place until it is back.
			local standing = there ~= nil and there.id > 0 and there.typeId ~= "belt"
			-- No further than it was: past that, it is a step of the plan again.
			local wanted = math.min(goal.tier or 1, entry.tier or 1)
			if entry.typeId ~= goal.id then
				continue
			elseif not standing then
				local price = Prices.place(goal.id, floor, Prices.owned(self.owned, goal.id, floor))
				return entry, price, nil
			elseif there and there.typeId == goal.id and there.tier < wanted then
				return entry, Prices.upgrade(goal.id, floor, there.tier + 1), there
			end
		end
	end
	return nil, 0, nil
end

local function putBack(self: Bot, entry: Types.LayoutBuilding, price: number, there: Types.BuildingInfo?)
	approach(self, entry.floor, entry.x, entry.z)
	spend(self, "build", if there then Settings.tierSeconds else Settings.placeSeconds)
	if self.report.finished or self.recoring then
		return
	end
	local tier = if there then there.tier + 1 else 1
	buy(self, `floor-{entry.floor}`, entry.typeId, entry.floor, price)
	useBuilding(self, entry.typeId, tier, entry)
	self.rebuilt[entry.floor] = (self.rebuilt[entry.floor] or 0) + price
	if there then
		self.world:apply(PLOT, { kind = "SetTier", id = there.id, tier = tier })
	else
		local def = Lookup.buildings[entry.typeId]
		local width, depth = Grid.size(def.width, def.depth, entry.rot)
		for x = entry.x, entry.x + width - 1 do
			for z = entry.z, entry.z + depth - 1 do
				local belt = self.world:buildingAt(PLOT, entry.floor, x, z)
				if belt and belt.typeId == "belt" then
					self.world:apply(PLOT, { kind = "Remove", id = belt.id })
				end
			end
		end
		self.world:apply(PLOT, {
			kind = "Place",
			typeId = entry.typeId,
			floor = entry.floor,
			x = entry.x,
			z = entry.z,
			rot = entry.rot,
			config = entry.config,
			filter = entry.filter,
		})
	end
	step(self)
	takeStock(self)
end

-- Does the first of these that there is reason to: read, build, mine, wait.
function arrive(self: Bot)
	local arrived = self.arrived
	if arrived then
		self.arrived = nil
		stopWaiting(self)
		spend(self, "read", Settings.breakthroughSeconds)
		-- The ride ends beside the Core.
		self.at = { floor = arrived, x = CORE_X, z = CORE.z0 - 2 * CELL }
	end
	if self.unread then
		self.unread = false
		stopWaiting(self)
		spend(self, "read", Settings.readSeconds)
	end
end

-- Goes up to the Top Level, hits the Giant Geode until it cracks or the event ends, sells the gems, and comes back. A
-- breakthrough takes the player down to the new layer: they put its first Drill in and go back up.
local function smashGeode(self: Bot)
	local geode = self.geode :: Strikes.Geode
	stopWaiting(self)
	setBuilding(self, false)
	spend(self, "mine", Settings.rimTripSeconds)
	while self.geode == geode and not geode.cracked and not self.report.finished do
		spend(self, "mine", Settings.swingSeconds)
		if Strikes.hitGeode(geode, 1, self.mining, self:now()) then
			self.tookPart = true
		end
		if self.arrived then
			arrive(self)
			local first = firstDrill(self)
			if first and Prices.canAfford(self.wallet.cash, (stepPrice(self, first))) then
				build(self, first)
			end
			setBuilding(self, false)
			spend(self, "mine", Settings.rimTripSeconds)
		end
	end
	self.geode = nil
	if geode.cracked then
		-- It pays a prize in place of the Sparks for taking part.
		self.tookPart = false
		use(self, "event giantGeode")
		Schedule.endNow(self.schedule, self:now())
		endEvent(self, self:now(), "giantGeode")
		local counts: Types.Counts = {}
		for _, gem in Strikes.prize(self.mining) do
			counts[gem] = counts[gem] or {}
			counts[gem][Lookup.PLAIN] = (counts[gem][Lookup.PLAIN] or 0) + 1
		end
		local before = layerReport(self).earned
		sell(self, counts, true)
		self.wallet.sparks += Content.events.giantGeode.sparks
		local events = self.report.events
		if #events > 0 then
			events[#events].cash += layerReport(self).earned - before
		end
	end
	spend(self, "mine", Settings.rimTripSeconds)
	self.at = { floor = self.progress.deepest, x = PAD_X, z = PAD_Z }
end

-- Notes down, for the quest just claimed, the cash in hand and the dearest thing worth buying then: a step of the plan,
-- which is a new building or a Level, or a Shop upgrade.
function noteChoice(self: Bot)
	local entry: any = self.claimed and self.report.quests[self.claimed]
	self.claimed = nil
	if entry == nil then
		return
	end
	local most, what = 0, nil
	for _, open in openSteps(self) do
		if open.price > most then
			most, what = open.price, open.plan.id
		end
	end
	for _, offer in offers(self) do
		if offer.price > most then
			most, what = offer.price, offer.id
		end
	end
	entry.cash = self.wallet.cash
	entry.dearest = most
	entry.dearestWhat = what
end

local function think(self: Bot)
	if self.recoring then
		recore(self)
		return
	end
	if self.arrived or self.unread then
		arrive(self)
		return
	end
	-- Looking for what to do next, the player sees the quest card that says Claim, or Break through, and presses it
	-- before starting anything else. While busy, they press it when they notice it: see `claimSeconds`.
	if self.claimAt or self.descendAt then
		spend(self, "read", Settings.pressSeconds)
		press(self, math.huge)
		return
	end

	-- The Giant Geode is there for a minute or so.
	if self.geode and self:now() >= self.breakUntil then
		smashGeode(self)
		return
	end

	local habit = self.persona.habit
	if habit and self.spree >= habit.spree then
		self.spree = 0
		self.breakUntil = self:now() + habit.breakSeconds
	end

	-- A few swings for the goal come before more building, once a new layer has its first Drill.
	local swing = self.fresh == nil and self:now() >= self.breakUntil and wantsToMine(self) and goalByHand(self)

	if not swing then
		local back, backPrice, there = wantedBack(self)
		if back and Prices.canAfford(self.wallet.cash, backPrice) then
			stopWaiting(self)
			putBack(self, back, backPrice, there)
			return
		end
	end

	-- What was there before a Recore comes first, but for a new layer's cheaper things that the quest can do without.
	local needed = if self.persona.finishesFloors then floorForGoal(self) else nil
	local floor, rebuild = nextRebuild(self, needed)
	local plan: Step?, locked: Step? = nil, nil
	local price: number? = nil
	if floor == nil or self.saved and (self.saved[self.progress.deepest] or {})[1] == nil then
		plan, locked = nextStep(self)
		price = if plan then (stepPrice(self, plan)) else nil
	end
	if rebuild and self.fresh and plan then
		-- The new layer's first Drill comes before rebuilding.
		floor = nil
	elseif rebuild then
		local next = if #rebuild.commands > 0 then rebuild.price else rebuild.next or 0
		if price == nil or next <= price or floor == needed then
			plan = nil
			price = next
		else
			floor = nil
		end
	end
	local offer = if self.fresh then nil else pickOffer(self, price)
	noteIdle(self, plan == nil and floor == nil and offer == nil)
	if swing then
		stopWaiting(self)
		mine(self, nil)
		return
	end
	local onBreak = self:now() < self.breakUntil
	if onBreak then
		stopWaiting(self)
	elseif offer and Prices.canAfford(self.wallet.cash, offer.price) then
		stopWaiting(self)
		take(self, offer, price)
		return
	elseif offer == nil and floor and rebuild and #rebuild.commands > 0 then
		stopWaiting(self)
		buildAgain(self, floor)
		return
	elseif offer == nil and plan and price and Prices.canAfford(self.wallet.cash, price) then
		stopWaiting(self)
		build(self, plan)
		return
	else
		local limit = math.min(self.wallet.cash, incomeNow(self) * Settings.bargainSeconds)
		local cheap = bargain(self, limit)
		local others: { Offer } = if self.fresh then {} else offers(self)
		for _, other in others do
			if other.price <= limit then
				stopWaiting(self)
				take(self, other, price)
				return
			end
		end
		if cheap then
			stopWaiting(self)
			build(self, cheap)
			return
		end
	end

	if self.waiting == nil and not onBreak then
		self.waiting = {
			layer = self.progress.deepest,
			start = self:now(),
			finish = 0,
			saving = if offer
				then offer.id
				elseif plan then plan.about
				elseif floor then `layer {floor} as it was`
				else nil,
			mined = self.byHand,
			couldMine = 0,
		}
	end
	local isStuck = self:now() - self.movedAt > Settings.stuckSeconds
	if wantsToMine(self) or isStuck then
		-- The next thing to buy may still be locked, but it can be saved up for.
		local target = if offer then offer.price else price or if locked then (stepPrice(self, locked)) else 0
		local worthIt = target > self.wallet.cash and miningIsFaster(self, target)
		if questNode(self) or wantedVein(self) or rushNode(self) or meteorHere(self) or worthIt then
			mine(self, target)
			return
		end
	end
	spend(self, "wait", Settings.thinkSeconds / self.persona.slowness)
end

-- Plays until the last quest is done.
function Bot.play(self: Bot): Report
	local report = self.report
	while not report.finished and self:now() < Settings.limitSeconds do
		think(self)
	end
	stopWaiting(self)
	noteIdle(self, false)
	layerReport(self).finish = self:now()
	report.seconds = self:now()
	report.lifetime = self.wallet.lifetime
	report.sparks = self.wallet.sparks
	report.uses = Uses.list(self.uses)
	report.offlineRate = Wallet.offlineRate(self.rate, self:now())
	return report
end

return Bot
