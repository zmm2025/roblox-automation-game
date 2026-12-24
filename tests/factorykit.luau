--!strict
-- Random factories. From a seed, builds a plot with the game's own content and runs it for a few thousand ticks, sending
-- every command the way the server does: packed and unpacked as the network sends it, checked against a Draft, paid for
-- through Intake with the economy's prices, and only then run by the simulation. A client's world gets the same commands
-- off the wire, and a world restored from a snapshot part way through gets them too. After every tick, the rules that
-- must hold for any factory are checked (see RULES below).
--
--	local result = factorykit.run(seed, { ticks = 3000 })
--	if not result.ok then print(result.problem) end
--
-- A run records what it did as plain data, so a failure can be played again, and cut down, without the generator.
-- tools/sim/random.luau runs thousands of seeds; tests/unit/sim/Random.spec.luau runs a few hundred.

local Catalog = require("../src/shared/sim/Catalog")
local Commands = require("../src/shared/sim/Commands")
local Content = require("../src/shared/content/Content")
local Grid = require("../src/shared/sim/Grid")
local Links = require("../src/shared/sim/Links")
local Model = require("../src/shared/sim/Model")
local Placement = require("../src/shared/sim/Placement")
local Prices = require("../src/shared/rules/Prices")
local Progress = require("../src/shared/rules/Progress")
local Recore = require("../src/shared/rules/Recore")
local SavedLayout = require("../src/shared/rules/SavedLayout")
local Sim = require("../src/shared/sim/Sim")
local Tracks = require("../src/shared/content/Upgrades")
local Types = require("../src/shared/sim/Types")
local Upgrades = require("../src/shared/rules/Upgrades")
local Wallet = require("../src/shared/rules/Wallet")
local Wire = require("../src/shared/net/Wire")
local place = require("./place")
local simkit = require("./simkit")

local BuildPolicy = place.load("src/server/sim/BuildPolicy")
local Draft = place.load("src/server/sim/Draft")
local Intake = place.load("src/server/sim/Intake")
local Waiting = place.load("src/server/sim/Waiting")

local VARIANT, SIDE = Catalog.VARIANT, Catalog.SIDE
local DX, DZ = Grid.DX, Grid.DZ
local PLOT = 1
local CORE_X, CORE_Z = Content.core.x, Content.core.z
-- How often the copies are compared with the server's world, unless a run says otherwise.
local COMPARE_EVERY = 25
-- A building id that is never handed out.
local NO_ID = 999_999

local factorykit = {}

-- The rules, by the name a failure gives. Each failure starts with one of these.
factorykit.RULES = {
	error = "a command or a tick raised an error",
	client = "a client fed the same commands off the wire has a different hash",
	snapshot = "a world restored from a snapshot and fed the same commands has a different hash",
	twice = "the same seed gave a different result the second time",
	whole = "a copy with the same hash differs somewhere in its whole state",
	rebuilds = "a tick worked out the plot's links more than once",
	order = "the same layout placed in another order gives a different hash",
	rejoin = "the plot saved, loaded and placed again the way a rejoin does is not the same plot",
	created = "a command made items",
	deleted = "a command that deletes nothing deleted items",
	conserve = "items were made or lost in a tick: made - sold - used is not what is on the plot",
	recipe = "a craft made something other than its recipe's outputs",
	negative = "a count went below zero",
	capacity = "a lane, buffer or machine holds more than it may",
	stuck = "a machine or generator with everything it needs did nothing",
	paused = "a paused building took something in or started something new",
	cleared = "a cleared belt, or its run as the tick began, still holds items",
	pausing = "a Pause or a copied paused building didn't take",
	refused = "a refused request changed something",
	paid = "the server took and charged for a command that the simulation then refused",
	cash = "cash is not what was earned and given, less what was spent",
	sparks = "Sparks are not what was given, less what was spent",
	quest = "a quest's count went down",
	claim = "a quest paid out more than once",
}

export type Ref = { floor: number, x: number, z: number }

-- One thing the player or the server does between two ticks, as plain data. Building ids are found from `ref`, a cell,
-- when it is played, so that a run can be played again with some of its actions left out.
export type Action = {
	tick: number,
	kind: string,
	commands: { any }?,
	track: string?,
	item: string?,
	count: number?,
	seed: number?,
	note: string?,
}

export type Options = {
	ticks: number?,
	-- Play these actions instead of making new ones.
	actions: { Action }?,
	-- The tick a snapshot is taken at, for the restored copy. 0 for none.
	snapshotAt: number?,
	-- Check that the end layout gives the same hash in another order.
	order: boolean?,
	-- Compare the copies with the server's world this often, in ticks, and their whole state as well as their hash.
	compareEvery: number?,
	-- Do several things in some ticks, with clears and changes mixed, as requests held up on the way arrive.
	bursts: boolean?,
	-- How the player starts: "fresh", a new player, or "rich", with everything unlocked and plenty of cash.
	start: string?,
}

export type Result = {
	seed: number,
	ok: boolean,
	problem: string?,
	rule: string?,
	tick: number,
	actions: { Action },
	-- What happened, for the report.
	buildings: number,
	sold: number,
	made: number,
	crafts: number,
	accepted: number,
	refusedCount: number,
	hash: number,
	-- How often each kind of command went through, and also "Turn" (a Move that only turns), "Drag" (several Places in
	-- one request), "Mixed" (a tick that clears belts and changes the layout) and "Recore".
	did: { [string]: number },
	-- What stood on the plot at the end.
	layout: { Types.LayoutBuilding },
}

-- Failing ---------------------------------------------------------------------------------------------------------

local FAILURE = {}

local function fail(rule: string, detail: string): never
	assert((factorykit.RULES :: any)[rule], `no rule called {rule}`)
	error({ [FAILURE] = true, rule = rule, detail = detail }, 0)
end

local function check(condition: boolean, rule: string, detail: () -> string)
	if not condition then
		fail(rule, detail())
	end
end

-- The machines that finish crafts are seen through Model.addOutput, which the simulation calls for each item made.
type Craft = { station: any, recipe: any, crafts: number, kinds: { number } }
local watching: any = nil
local crafted: { [any]: Craft } = {}
local originalAddOutput = Model.addOutput

local function watchedAddOutput(station: any, kind: number, uid: number)
	if watching and station.op == Model.MACHINE and watching.byId[station.building.id] == station.building then
		local craft = crafted[station]
		if craft == nil or craft.crafts ~= station.crafts then
			craft = { station = station, recipe = station.recipe, crafts = station.crafts, kinds = {} }
			crafted[station] = craft
			table.insert(watching.craftList, craft)
		end
		table.insert(craft.kinds, kind)
	end
	originalAddOutput(station, kind, uid)
end

-- How often the plot's links have been worked out, on any world.
local rebuilds = 0
local originalRebuild = Links.rebuild

local function watchedRebuild(plot: Model.Plot)
	rebuilds += 1
	originalRebuild(plot)
end

-- The server ------------------------------------------------------------------------------------------------------

type Data = { wallet: Wallet.State, progress: Progress.State, upgrades: Upgrades.Levels }

type Run = {
	seed: number,
	rng: simkit.Rng,
	world: Sim.World,
	client: Sim.World,
	copy: Sim.World?,
	wire: any,
	player: any,
	stranger: any,
	data: Data,
	-- Commands for the next tick.
	waiting: any,
	-- The commands the player asked for and paid for, which the simulation must not refuse.
	judged: { [any]: boolean },
	-- Placed buildings that should be paused: a copy of a paused one.
	wantPaused: { [any]: boolean },
	draft: any,
	-- What the wallet should hold, less what the plot is worth.
	ledger: { base: number, earned: number, given: number, spent: number, sparks: number },
	accepted: number,
	refusedCount: number,
	sold: number,
	made: number,
	crafts: number,
	quest: { layer: number, number: number, sold: number, have: boolean }?,
	-- Machines that could start on the last tick, and what they had made by then.
	ready: { [any]: number },
	paused: { [any]: any },
	recorded: { Action },
	did: { [string]: number },
	compareEvery: number?,
	tick: number,
	-- Something was done since the last tick.
	acted: boolean,
}

local current: Run? = nil

local function tally(run: Run, what: string)
	run.did[what] = (run.did[what] or 0) + 1
end

local function runOf(): Run
	return assert(current, "no random factory is running")
end

-- The same as EconomyService's: a change there has to be made here too.
local function priceOf(_player: any, changes: { any }): number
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

local policy = {
	isUnlocked = function(player: any, typeId: string, tier: number): boolean
		local run = runOf()
		local needed = if Upgrades.isLane(typeId) then 1 else tier
		return player == run.player and Progress.isUnlocked(run.data.progress, typeId, needed)
	end,
	fixedTier = function(_player: any, typeId: string): number?
		local run = runOf()
		return if Upgrades.isLane(typeId) then Upgrades.placeTier(run.data.upgrades, typeId) else nil
	end,
	price = priceOf,
	charge = function(_player: any, amount: number): boolean
		return Wallet.spend(runOf().data.wallet, { currency = "cash", amount = amount })
	end,
	refund = function(_player: any, amount: number)
		Wallet.giveBack(runOf().data.wallet, amount)
	end,
}

local function draftOf(run: Run): any
	if run.draft == nil then
		local draft = Draft.new(run.world, PLOT, Content.tuning.buildingsPerFloor)
		for _, command in (run.waiting:list()) do
			draft:try(command)
		end
		run.draft = draft
	end
	return run.draft
end

local function queue(run: Run, command: any, wired: any)
	run.waiting:add(command, wired)
end

-- SimService.issue: a command from the server itself, without checks or payment.
local function issue(run: Run, command: any): boolean
	local wired = run.wire:pack(command)
	if wired == nil then
		return false
	end
	local same = run.wire:unpack(wired)
	if run.draft then
		run.draft:try(same)
	end
	queue(run, same, wired)
	return true
end

-- What a refused request must leave as it was.
local function fingerprint(run: Run): string
	local wallet = run.data.wallet
	local draft = draftOf(run)
	return table.concat({
		wallet.cash,
		wallet.sparks,
		wallet.lifetime,
		run.waiting:count(),
		if draft then #draft.journal else -1,
	}, ",")
end

-- SimService's judge: a player's build request, as packed commands. Returns a reason.
local function judge(run: Run, player: any, plotOwner: any, actions: { any }): (string, { any })
	if player ~= plotOwner then
		return Intake.Reason.NotYourPlot, {}
	end
	local commands, wired = {}, {}
	for _, action in actions do
		local command = if Wire.isForPlayers(action.kind) then run.wire:unpack(action) else nil
		if command == nil then
			return Intake.Reason.BadRequest, {}
		end
		if command.kind == "Place" then
			local tier = BuildPolicy.get().fixedTier(player, command.typeId)
			if tier and tier ~= command.tier then
				command.tier = tier
				action = run.wire:pack(command)
			end
		end
		table.insert(commands, command)
		table.insert(wired, action)
	end
	local reason = Intake.accept(player, draftOf(run), commands)
	if reason == Intake.Reason.Ok then
		for i, command in commands do
			queue(run, command, wired[i])
			run.judged[command] = true
		end
	end
	return reason, commands
end

-- Ids, from cells -------------------------------------------------------------------------------------------------

local function idAt(run: Run, ref: any): number
	if type(ref) ~= "table" then
		return if type(ref) == "number" then ref else NO_ID
	end
	local building = Placement.at(draftOf(run).view, ref.floor, ref.x, ref.z)
	-- Something still to be placed has no id yet, and nobody can name it.
	if building == nil or building.id <= -1000 then
		return NO_ID
	end
	return building.id
end

-- A command with its cells turned into ids.
local function resolve(run: Run, command: any): any
	local out = table.clone(command)
	if out.ref ~= nil then
		out.id = idAt(run, out.ref)
		out.ref = nil
	end
	if out.refs ~= nil then
		out.buildingIds = {}
		for _, ref in out.refs do
			table.insert(out.buildingIds, idAt(run, ref))
		end
		out.refs = nil
	end
	if out.drillRef ~= nil then
		out.drillId = idAt(run, out.drillRef)
		out.drillRef = nil
	end
	return out
end

-- The economy -----------------------------------------------------------------------------------------------------

local function raiseLanes(run: Run)
	local buildings: { Types.BuildingInfo } = {}
	run.world:forEachBuilding(PLOT, function(building)
		if Upgrades.isLane(building.typeId) then
			table.insert(buildings, building)
		end
	end)
	table.sort(buildings, function(a, b)
		return a.id < b.id
	end)
	for _, command in Upgrades.beltCommands(run.data.upgrades, buildings) do
		issue(run, command)
	end
end

local function handle(run: Run, events: { any })
	local data = run.data
	for _, event in events do
		if event.kind == "QuestComplete" then
			data.wallet.sparks += event.sparks
			run.ledger.sparks += event.sparks
			for _, unlock in event.unlocks do
				if unlock.kind == "upgrade" then
					Upgrades.grant(data.upgrades, unlock)
					raiseLanes(run)
				elseif unlock.kind == "recipe" and not run.world:hasRecipe(PLOT, unlock.id) then
					issue(run, { kind = "UnlockRecipe", recipeId = unlock.id })
				end
			end
		elseif event.kind == "Finale" then
			data.wallet.sparks += event.sparks
			run.ledger.sparks += event.sparks
		elseif event.kind == "Breakthrough" then
			Wallet.add(data.wallet, event.cash)
			run.ledger.given += event.cash
			local floor = math.min(data.progress.deepest, #Content.floors)
			if floor > run.world:floors(PLOT) then
				issue(run, { kind = "UnlockFloor", floor = floor })
			end
		elseif event.kind == "ForceVariant" then
			local drill: number? = nil
			run.world:forEachBuilding(PLOT, function(building)
				if building.typeId == "drill" and (drill == nil or building.id < drill) then
					drill = building.id
				end
			end)
			if drill then
				issue(run, { kind = "SetNextVariant", drillId = drill, variant = event.variant })
			end
		end
	end
end

-- What the plot's buildings would pay back, all of them: what was paid for them.
local function plotValue(world: Sim.World): number
	local owned: Prices.Owned = {}
	local total = 0
	for _, entry in world:layout(PLOT) do
		total += Prices.place(entry.typeId, entry.floor, Prices.owned(owned, entry.typeId, entry.floor))
		total += Prices.upgrades(entry.typeId, entry.floor, entry.tier or 1)
		Prices.adjust(owned, entry :: any, 1)
	end
	return total
end

local function checkMoney(run: Run)
	local wallet, ledger = run.data.wallet, run.ledger
	check(wallet.cash >= 0 and wallet.sparks >= 0 and wallet.carry >= 0, "negative", function()
		return `cash {wallet.cash}, Sparks {wallet.sparks}, carry {wallet.carry}`
	end)
	local value = plotValue(run.world)
	local expected = ledger.base + ledger.earned + ledger.given - ledger.spent
	check(wallet.cash + value == expected, "cash", function()
		return `cash {wallet.cash} and buildings worth {value}, but {ledger.base} to start + {ledger.earned} earned`
			.. ` + {ledger.given} given - {ledger.spent} spent on upgrades is {expected}`
	end)
	check(wallet.sparks == ledger.sparks, "sparks", function()
		return `{wallet.sparks} Sparks, {ledger.sparks} expected`
	end)
end

local function checkQuest(run: Run)
	local active = Progress.active(run.data.progress)
	if active == nil then
		run.quest = nil
		return
	end
	local before = run.quest
	local have = active.goal.kind == "have"
	if before and before.layer == active.layer and before.number == active.number and not have then
		check(active.sold >= before.sold, "quest", function()
			return `layer {active.layer} quest {active.number} went from {before.sold} to {active.sold}`
		end)
	end
	check(active.sold >= 0, "negative", function()
		return `layer {active.layer} quest {active.number} is at {active.sold}`
	end)
	run.quest = { layer = active.layer, number = active.number, sold = active.sold, have = have }
end

local function haveCount(run: Run)
	local goal = Progress.haveGoal(run.data.progress)
	if goal == nil then
		return
	end
	local standing: { Progress.Standing } = {}
	run.world:forEachBuilding(PLOT, function(building)
		table.insert(standing, { typeId = building.typeId, tier = building.tier })
	end)
	handle(run, Progress.applyHave(run.data.progress, Progress.countHave(goal, standing)))
end

local function claim(run: Run, again: boolean)
	local before = run.data.wallet.sparks
	local events = Progress.claim(run.data.progress)
	handle(run, events)
	if again then
		local paid = run.data.wallet.sparks
		local more = Progress.claim(run.data.progress)
		check(#more == 0 and run.data.wallet.sparks == paid, "claim", function()
			return `a second claim straight after gave {#more} events, and Sparks went from {before} to {paid} to {run.data.wallet.sparks}`
		end)
	end
end

local function buy(run: Run, id: string)
	local data = run.data
	local price = Upgrades.price(data.upgrades, id)
	if price == nil or not Upgrades.isOnSale(data.upgrades, id, data.progress) then
		return
	end
	if not Wallet.spend(data.wallet, price) then
		return
	end
	if price.currency == "cash" then
		run.ledger.spent += price.amount
	else
		run.ledger.sparks -= price.amount
	end
	Upgrades.raise(data.upgrades, id)
	if id == "belt_speed" then
		raiseLanes(run)
	end
end

local function sellByHand(run: Run, item: string, count: number)
	local counts = { [item] = { [Content.variants[1].id] = count } }
	local paid = Wallet.earn(run.data.wallet, counts, { levels = run.data.upgrades })
	run.ledger.earned += paid
	handle(run, Progress.applySales(run.data.progress, counts, true))
end

-- RecoreService: the plot is emptied, the wallet starts again, and the plot's recipes are turned on again.
local function recore(run: Run, seed: number)
	local data = run.data
	if not Recore.isAvailable(data.progress) then
		return
	end
	Recore.apply(data.wallet, data.progress, data.upgrades)
	local worlds = { run.world, run.client }
	if run.copy then
		table.insert(worlds, run.copy)
	end
	for _, world in worlds do
		world:removePlot(PLOT)
		world:addPlot(PLOT, seed)
	end
	run.waiting = Waiting.new()
	run.draft = nil
	run.ready = {}
	run.paused = {}
	tally(run, "Recore")
	run.ledger = { base = data.wallet.cash, earned = 0, given = 0, spent = 0, sparks = run.ledger.sparks }
	for _, command in Progress.recipeCommands(data.progress) do
		issue(run, command)
	end
end

-- Playing an action -----------------------------------------------------------------------------------------------

local function play(run: Run, action: Action)
	local kind = action.kind
	run.acted = true
	if kind == "request" or kind == "foreign" or kind == "garbage" then
		local packed = {}
		for _, command in (action.commands or {}) :: { any } do
			if kind == "garbage" then
				table.insert(packed, command)
			else
				local wired = run.wire:pack(resolve(run, command))
				-- A client can't send what it can't pack, such as a building that isn't in the content.
				table.insert(
					packed,
					wired or { kind = "Place", typeIndex = 250, floor = 1, x = 0, z = 0, rot = 0, tier = 1 }
				)
			end
		end
		local before = fingerprint(run)
		local player = if kind == "foreign" then run.stranger else run.player
		local reason, taken = judge(run, player, run.player, packed)
		action.note = reason
		if reason == Intake.Reason.Ok then
			run.accepted += 1
			if #packed > 1 and packed[1].kind == "Place" then
				tally(run, "Drag")
			end
			for i, command in (action.commands or {}) :: { any } do
				if command.kind == "Place" and command.paused ~= nil then
					run.wantPaused[taken[i]] = command.paused
				end
			end
		else
			run.refusedCount += 1
			check(fingerprint(run) == before, "refused", function()
				return `a request refused as {reason} changed {before} to {fingerprint(run)}`
			end)
		end
	elseif kind == "issue" then
		for _, command in (action.commands or {}) :: { any } do
			issue(run, resolve(run, command))
		end
	elseif kind == "buy" then
		buy(run, action.track :: string)
	elseif kind == "claim" then
		claim(run, false)
	elseif kind == "claimTwice" then
		claim(run, true)
	elseif kind == "breakthrough" then
		handle(run, Progress.breakThrough(run.data.progress))
	elseif kind == "recore" then
		recore(run, action.seed or 0)
	elseif kind == "sell" then
		sellByHand(run, action.item :: string, action.count or 1)
	end
end

-- Watching a tick -------------------------------------------------------------------------------------------------

-- How many of each item are on the plot: riding lanes, waiting in machines, being worked on, or waiting to leave.
local function inventory(plot: Model.Plot): { [number]: number }
	local found: { [number]: number } = {}
	local function add(item: number, count: number)
		found[item] = (found[item] or 0) + count
	end
	for _, building in plot.byId do
		for _, lane in building.lanes do
			for k = 1, lane.n do
				add(lane.dat[k] % SIDE % VARIANT, 1)
			end
		end
		local station = building.station
		if station then
			for item, count in station.inCount do
				add(item, count)
			end
			for i = 1, station.outN do
				add(station.out[i] % VARIANT, 1)
			end
			if station.recipe then
				for _, input in station.recipe.inputs do
					add(input.item, input.count)
				end
			end
		end
	end
	return found
end

local function itemName(item: number): string
	local def = Content.items[item]
	return if def then def.id else `item {item}`
end

-- Commands that change the layout, or may.
local CHANGES = { Place = true, Remove = true, Move = true, SetTier = true, Configure = true, UnlockFloor = true }

-- Commands that may delete items: the items in what they take up or empty.
local DELETES = { Remove = true, Move = true, ClearBelt = true, ClearItems = true, Configure = true }

-- Checks what the commands of a tick did, on the server's plot. Runs them itself, so it can look before and after.
local function runCommands(run: Run, plot: Model.Plot)
	if #plot.queue == 0 then
		return
	end
	local list = plot.queue
	local before = inventory(plot)
	local eventsBefore = #plot.events
	-- The lanes that each clear must empty.
	local runs: { [any]: { any } } = {}
	local clears, changes = false, false
	for _, command: any in list do
		local building = if command.kind == "ClearBelt" then plot.byId[command.id] else nil
		if building then
			runs[command] = if command.whole then Model.run(building) else building.lanes
		end
		clears = clears or building ~= nil
		changes = changes or CHANGES[command.kind] == true
	end
	if clears and changes then
		tally(run, "Mixed")
	end
	local rebuildsBefore = rebuilds
	local turns: { [any]: boolean } = {}
	for _, command: any in list do
		local building = if command.kind == "Move" then plot.byId[command.id] else nil
		turns[command] = building ~= nil
			and building.floor == command.floor
			and building.x == command.x
			and building.z == command.z
			and building.rot ~= command.rot
	end
	Commands.run(plot)
	if plot.dirty then
		Links.rebuild(plot)
	end
	check(rebuilds - rebuildsBefore <= 1, "rebuilds", function()
		return `{#list} commands took {rebuilds - rebuildsBefore}`
	end)
	local after = inventory(plot)
	local deletes = false
	for _, command: any in list do
		deletes = deletes or DELETES[command.kind] == true
	end
	for item, count in after do
		check(count <= (before[item] or 0), "created", function()
			return `{itemName(item)} went from {before[item] or 0} to {count}`
		end)
	end
	if not deletes then
		for item, count in before do
			check((after[item] or 0) == count, "deleted", function()
				return `{itemName(item)} went from {count} to {after[item] or 0}`
			end)
		end
	end

	local rejected: { [any]: string } = {}
	for i = eventsBefore + 1, #plot.events do
		local event: any = plot.events[i]
		if event.kind == "Rejected" then
			rejected[event.command] = event.reason
		end
	end
	for _, command: any in list do
		local reason = rejected[command]
		if reason == nil then
			tally(run, if turns[command] then "Turn" else command.kind)
		end
		if reason and run.judged[command] and command.kind ~= "ClearBelt" and command.kind ~= "Pause" then
			fail("paid", `{command.kind} {command.id or command.typeId or ""} was refused as {reason}`)
		end
		local building = if type(command.id) == "number" then plot.byId[command.id] else nil
		if reason == nil and command.kind == "ClearBelt" then
			for _, lane in runs[command] do
				check(lane.n == 0, "cleared", function()
					return `lane {lane.buildingId}/{lane.slot} holds {lane.n} after ClearBelt {command.id}`
				end)
			end
		elseif reason == nil and command.kind == "Pause" and building then
			check(building.paused == command.paused, "pausing", function()
				return `building {command.id} is not paused = {command.paused}`
			end)
		elseif reason == nil and command.kind == "Place" and run.wantPaused[command] ~= nil then
			local placed = plot.grid[command.floor][Grid.cell(command.x, command.z)]
			local station = placed and placed.station
			local wanted = run.wantPaused[command] and station ~= nil and station.op ~= Model.SELLER
			check(placed and placed.paused == wanted, "pausing", function()
				return `a copy of a paused {command.typeId} at {command.floor}, {command.x}, {command.z} is paused = {placed and placed.paused}, not {wanted}`
			end)
		end
	end
	run.judged = {}
	run.wantPaused = {}
end

-- What a station looks like before a tick, to compare after it.
type Seen = { inN: number, outN: number, work: number, crafts: number, recipe: any, burnLeft: number, first: number }

local function seen(station: any): Seen
	return {
		inN = station.inN,
		outN = station.outN,
		work = station.work,
		crafts = station.crafts,
		recipe = station.recipe,
		burnLeft = station.burnLeft,
		first = if station.inN > 0 then station.inputs[1] % VARIANT else 0,
	}
end

local function canStart(station: any): boolean
	for _, recipe in station.recipes do
		local ok = station.outN + recipe.outputCount <= recipe.room
		for _, input in recipe.inputs do
			ok = ok and (station.inCount[input.item] or 0) >= input.count
		end
		if ok then
			return true
		end
	end
	return false
end

-- Capacity, and every count at or above zero. simkit.broken checks lanes and buffers; this adds the rest.
local function checkCapacity(plot: Model.Plot)
	local problem = simkit.broken({ plots = { [1] = plot } } :: any)
	if problem then
		fail("capacity", problem)
	end
	for id, building in plot.byId do
		local station = building.station
		if station then
			check(
				station.inN >= 0 and station.outN >= 0 and station.burnLeft >= 0 and station.crafts >= 0,
				"negative",
				function()
					return `building {id}: {station.inN} in, {station.outN} out, {station.burnLeft} burning`
				end
			)
			if station.op == Model.GENERATOR then
				check(station.inN <= Model.GENERATOR_CAPACITY, "capacity", function()
					return `generator {id} holds {station.inN} fuel`
				end)
			end
		end
	end
end

-- One tick on every world, with every check.
local function tick(run: Run)
	local world = run.world
	local copy = run.copy
	local commands, wired = run.waiting:list()
	for i, command in commands do
		world:apply(PLOT, command)
		run.client:apply(PLOT, run.wire:unpack(wired[i]))
		if copy then
			copy:apply(PLOT, table.clone(command))
		end
	end
	local hadCommands = #commands > 0
	run.waiting = Waiting.new()
	run.draft = nil

	local plot = world.plots[PLOT]
	runCommands(run, plot)

	-- Before the tick.
	local before = inventory(plot)
	local stations: { [any]: Seen } = {}
	for _, building in plot.byId do
		local station = building.station
		if station and station.op ~= Model.SELLER then
			stations[station] = seen(station)
		end
	end
	local speed = plot.speed
	watching = plot
	watching.craftList = {}
	table.clear(crafted)
	world:stepPlot(PLOT)
	local craftList: { Craft } = watching.craftList
	watching.craftList = nil
	watching = nil
	run.client:stepPlot(PLOT)
	if copy then
		copy:stepPlot(PLOT)
	end
	run.tick += 1

	-- Items: made - sold - used must be what changed on the plot.
	local stats = world:drainStats(PLOT)
	run.client:drainStats(PLOT)
	if copy then
		copy:drainStats(PLOT)
	end
	local change: { [number]: number } = {}
	local function add(item: number, count: number)
		change[item] = (change[item] or 0) + count
	end
	local catalog = world.catalog
	for itemId, variants in stats.produced do
		for _, count in variants do
			add(catalog.itemIndex[itemId], count)
			run.made += count
		end
	end
	for itemId, variants in stats.soldCount do
		for _, count in variants do
			add(catalog.itemIndex[itemId], -count)
			run.sold += count
		end
	end
	for _, craft in craftList do
		local recipe = craft.recipe
		run.crafts += 1
		if recipe == nil then
			fail("recipe", `building {craft.station.building.id} made something with no recipe under way`)
		end
		for _, input in recipe.inputs do
			add(input.item, -input.count)
		end
		local made: { number } = {}
		for _, kind in craft.kinds do
			table.insert(made, kind % VARIANT)
		end
		table.sort(made)
		local wanted = table.clone(recipe.outputs)
		table.sort(wanted)
		if recipe.rolls then
			local fits = #made == 1
			local any = false
			for _, entry in recipe.rolls do
				any = any or entry.item == made[1]
			end
			check(fits and any, "recipe", function()
				return `{recipe.id} rolled {#made} items, the first {itemName(made[1] or 0)}`
			end)
		else
			check(table.concat(made, ",") == table.concat(wanted, ","), "recipe", function()
				return `{recipe.id} made {table.concat(made, ",")}, not {table.concat(wanted, ",")}`
			end)
		end
	end
	for station, was in stations do
		if station.op == Model.GENERATOR and was.burnLeft == 0 and station.burnLeft > 0 then
			add(was.first, -1)
		end
	end
	local after = inventory(plot)
	for item in catalog.content.items do
		local expected = (before[item] or 0) + (change[item] or 0)
		check((after[item] or 0) == expected, "conserve", function()
			return `{itemName(item)}: {before[item] or 0} before, {change[item] or 0} made less sold and used, but {after[item] or 0} after`
		end)
		check((after[item] or 0) >= 0, "negative", function()
			return `{after[item]} {itemName(item)}`
		end)
	end

	checkCapacity(plot)

	-- Paused buildings, and ones that should be working.
	for station, was in stations do
		local building = station.building
		if plot.byId[building.id] == building and building.paused and run.paused[station] then
			if station.op == Model.DRILL then
				check(station.outN <= was.outN and station.work == was.work, "paused", function()
					return `paused drill {building.id} went from {was.outN} to {station.outN} items`
				end)
			else
				check(station.inN <= was.inN, "paused", function()
					return `paused {building.typeId} {building.id} took items in: {was.inN} to {station.inN}`
				end)
				check(
					was.recipe ~= nil or (station.recipe == nil and station.crafts == was.crafts),
					"paused",
					function()
						return `paused {building.typeId} {building.id} started a craft`
					end
				)
				check(not (was.burnLeft == 0 and station.burnLeft > 0), "paused", function()
					return `paused generator {building.id} lit fuel`
				end)
				if was.recipe ~= nil and speed > 0 then
					check(station.work > was.work or station.crafts > was.crafts, "stuck", function()
						return `paused {building.typeId} {building.id} isn't finishing its craft`
					end)
				end
			end
		end
	end
	if not hadCommands then
		for station, crafts in run.ready do
			local building = station.building
			if plot.byId[building.id] == building and not building.paused and speed > 0 then
				check(station.recipe ~= nil or station.crafts ~= crafts, "stuck", function()
					return `{building.typeId} {building.id} has every input and room, and didn't start`
				end)
			end
		end
		for station, was in stations do
			local building = station.building
			if station.op == Model.GENERATOR and not building.paused and was.burnLeft == 0 and was.inN > 0 then
				check(station.burnLeft > 0, "stuck", function()
					return `generator {building.id} has fuel and didn't light it`
				end)
			end
		end
	end
	run.ready = {}
	run.paused = {}
	for _, building in plot.byId do
		local station = building.station
		if station and station.op == Model.MACHINE and not building.paused and station.recipe == nil then
			if canStart(station) then
				run.ready[station] = station.crafts
			end
		end
		if station and building.paused then
			run.paused[station] = true
		end
	end

	-- Money and quests, as the economy does them.
	local paid = Wallet.earn(run.data.wallet, stats.soldCount, { levels = run.data.upgrades })
	run.ledger.earned += paid
	handle(run, Progress.applySales(run.data.progress, stats.soldCount))
	haveCount(run)
	checkQuest(run)
	-- Working out what the plot is worth takes a while, so only after something could have changed it, and now and then.
	if hadCommands or run.acted or run.tick % 10 == 0 then
		checkMoney(run)
	end
	run.acted = false

	if run.tick % (run.compareEvery or COMPARE_EVERY) == 0 then
		local hash = world:hash(PLOT)
		check(run.client:hash(PLOT) == hash, "client", function()
			return `{run.client:hash(PLOT)} on the client, {hash} on the server`
		end)
		if copy then
			check(copy:hash(PLOT) == hash, "snapshot", function()
				return `{copy:hash(PLOT)} restored, {hash} on the server`
			end)
		end
		if run.compareEvery then
			local whole = buffer.tostring(world:snapshot(PLOT))
			check(buffer.tostring(run.client:snapshot(PLOT)) == whole, "whole", function()
				return "the client's"
			end)
			check(copy == nil or buffer.tostring(copy:snapshot(PLOT)) == whole, "whole", function()
				return "the restored world's"
			end)
		end
	end
end

-- Making actions --------------------------------------------------------------------------------------------------

local function rngPick<T>(rng: simkit.Rng, list: { T }): T
	return list[rng(1, #list)]
end

local function placeCommand(typeId: string, floor: number, x: number, z: number, rot: number, extra: any?): any
	local command: any =
		{ kind = "Place", typeId = typeId, floor = floor, x = x, z = z, rot = rot, tier = 1, config = 0 }
	for key, value in extra or {} do
		command[key] = value
	end
	return command
end

-- Records an action and plays it at once.
local function act(run: Run, action: Action)
	action.tick = run.tick
	table.insert(run.recorded, action)
	play(run, action)
end

local function request(run: Run, commands: { any }): boolean
	local before = run.accepted
	act(run, { tick = 0, kind = "request", commands = commands })
	return run.accepted > before
end

local MACHINES = { "forge", "forge", "cracker", "assembler" }

-- The way to the Core from a cell: across to it, then down into its top edge.
local function towardCore(x: number, z: number): number
	local left, right = CORE_X, CORE_X + Content.core.width - 1
	if z >= CORE_Z - 1 then
		return if x < left then 1 elseif x > right then 3 else 2
	elseif x < left then
		return if (x + z) % 2 == 0 then 1 else 2
	elseif x > right then
		return if (x + z) % 2 == 0 then 3 else 2
	end
	return 2
end

-- Lays a line of buildings, starting at a cell and going one way, until it runs into something or ends.
-- What uses each item: the machine, and what it makes, if it is always the same.
local USES: { [string]: { { machine: string, output: string? } } } = {}
for _, recipe in Content.recipes do
	local output = if recipe.outputs and #recipe.outputs == 1 then recipe.outputs[1].item else nil
	for _, input in recipe.inputs do
		USES[input.item] = USES[input.item] or {}
		table.insert(USES[input.item], { machine = recipe.machine, output = output })
	end
end

local function walk(run: Run, floor: number, x: number, z: number, dir: number, budget: number, carrying: string?)
	local rng = run.rng
	local steer = rng(1, 4) > 1
	for _ = 1, budget do
		if not Grid.inBounds(x, z) then
			return
		end
		if steer and rng(1, 6) > 1 then
			dir = towardCore(x, z)
		elseif rng(1, 8) == 1 then
			dir = (dir + if rng(1, 2) == 1 then 1 else 3) % 4
		end
		local roll = rng(1, 100)
		local floors = run.world:floors(PLOT)
		if roll <= 66 then
			-- A belt, or a whole drag of them in one request.
			if rng(1, 5) == 1 then
				local length = rng(2, 6)
				local list = {}
				for i = 0, length - 1 do
					table.insert(list, placeCommand("belt", floor, x + DX[dir + 1] * i, z + DZ[dir + 1] * i, dir))
				end
				if not request(run, list) then
					return
				end
				x += DX[dir + 1] * length
				z += DZ[dir + 1] * length
			else
				if not request(run, { placeCommand("belt", floor, x, z, dir) }) then
					-- Runs into another line and joins it, or goes round what is in the way, back one cell.
					if Placement.at(draftOf(run).view, floor, x, z) ~= nil then
						return
					end
					x -= DX[dir + 1]
					z -= DZ[dir + 1]
					dir = (dir + if rng(1, 2) == 1 then 1 else 3) % 4
					if not request(run, { placeCommand("belt", floor, x, z, dir) }) then
						return
					end
				end
				x += DX[dir + 1]
				z += DZ[dir + 1]
			end
		elseif roll <= 76 then
			local isSorter = roll > 72
			local config = 0
			if isSorter and rng(1, 4) > 1 then
				config = if rng(1, 5) == 1 then Catalog.ANY_VARIANT else rng(1, #Content.items)
			end
			if
				not request(
					run,
					{ placeCommand(if isSorter then "sorter" else "splitter", floor, x, z, dir, { config = config }) }
				)
			then
				return
			end
			-- Carries on out of one side, and maybe another line out of a second.
			local turns = { 0, 1, 3 }
			local out = (dir + rngPick(rng, turns)) % 4
			if rng(1, 3) == 1 then
				local side = (dir + rngPick(rng, turns)) % 4
				walk(run, floor, x + DX[side + 1], z + DZ[side + 1], side, budget // 3, carrying)
			end
			dir = out
			x += DX[dir + 1]
			z += DZ[dir + 1]
		elseif roll <= 80 then
			if not request(run, { placeCommand("bridge", floor, x, z, dir) }) then
				return
			end
			x += DX[dir + 1]
			z += DZ[dir + 1]
		elseif roll <= 84 then
			local up = rng(1, 2) == 1
			local to = if up then floor - 1 else floor + 1
			if to < 1 or to > floors then
				up = not up
				to = if up then floor - 1 else floor + 1
			end
			if to < 1 or to > floors then
				return
			end
			local config = if up then 1 else 0
			if not request(run, { placeCommand("lift", floor, x, z, dir, { config = config }) }) then
				return
			end
			floor = to
			x += DX[dir + 1]
			z += DZ[dir + 1]
		elseif roll <= 86 then
			local channel = rng(1, 8)
			if not request(run, { placeCommand("tube_in", floor, x, z, dir, { config = channel }) }) then
				return
			end
			floor = rng(1, floors)
			x, z, dir = rng(0, 23), rng(0, 21), rng(0, 3)
			if not request(run, { placeCommand("tube_out", floor, x, z, dir, { config = channel }) }) then
				return
			end
			x += DX[dir + 1]
			z += DZ[dir + 1]
		elseif roll <= 95 then
			-- A machine that the line runs into, facing any way.
			local typeId = rngPick(rng, MACHINES)
			local uses = carrying and USES[carrying]
			if uses and rng(1, 4) > 1 then
				local use = rngPick(rng, uses)
				typeId = use.machine
				carrying = use.output
			else
				carrying = nil
			end
			local def = run.world.catalog.byId[typeId]
			local rot = rng(0, 3)
			local width, depth = Grid.size(def.width, def.depth, rot)
			local ox, oz = x - rng(0, width - 1), z - rng(0, depth - 1)
			if not request(run, { placeCommand(typeId, floor, ox, oz, rot) }) then
				return
			end
			local outs = Placement.outputs(run.world.catalog.byId[typeId], ox, oz, rot)
			local cell = rngPick(rng, outs)
			dir = rot
			x, z = cell.x + DX[dir + 1], cell.z + DZ[dir + 1]
		elseif roll <= 97 then
			local typeId = if rng(1, 2) == 1 then "generator" else "cash_portal"
			request(run, { placeCommand(typeId, floor, x - rng(0, 1), z - rng(0, 1), rng(0, 3)) })
			return
		else
			return
		end
	end
end

-- A straight drag of belts from a cell to the Core: across, then down into its top edge. False if it doesn't fit.
local function lineToCore(run: Run, floor: number, x: number, z: number): boolean
	local goalX, goalZ = CORE_X + run.rng(0, Content.core.width - 1), CORE_Z - 1
	if z > goalZ then
		return false
	end
	local cells = {}
	while x ~= goalX do
		local dir = if x < goalX then 1 else 3
		table.insert(cells, { x = x, z = z, dir = dir })
		x += DX[dir + 1]
	end
	while true do
		table.insert(cells, { x = x, z = z, dir = 2 })
		if z == goalZ then
			break
		end
		z += 1
	end
	local list = {}
	for _, cell in cells do
		table.insert(list, placeCommand("belt", floor, cell.x, cell.z, cell.dir))
	end
	return request(run, list)
end

-- A Drill on a node, and a line from it.
local function newLine(run: Run)
	local rng = run.rng
	local floor = rng(1, run.world:floors(PLOT))
	if rng(1, 6) == 1 then
		walk(run, floor, rng(0, 23), rng(0, 21), rng(0, 3), rng(2, 10))
		return
	end
	local node = rngPick(rng, Content.floors[floor].nodes)
	local rot = rng(0, 3)
	if not request(run, { placeCommand("drill", floor, node.x, node.z, rot) }) then
		return
	end
	local outs = Placement.outputs(run.world.catalog.byId.drill, node.x, node.z, rot)
	local cell = rngPick(rng, outs)
	if rng(1, 3) == 1 and lineToCore(run, floor, cell.x + DX[rot + 1], cell.z + DZ[rot + 1]) then
		return
	end
	walk(run, floor, cell.x + DX[rot + 1], cell.z + DZ[rot + 1], rot, rng(4, 40), if node.cycle then nil else node.item)
end

-- A building on the plot, as a cell, or nil.
local function someBuilding(run: Run): (Ref?, any)
	local list: { any } = {}
	run.world:forEachBuilding(PLOT, function(building)
		table.insert(list, building)
	end)
	if #list == 0 then
		return nil, nil
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	local building = rngPick(run.rng, list)
	return { floor = building.floor, x = building.x, z = building.z }, building
end

-- One random thing for the player or the server to do.
local function randomAction(run: Run)
	local rng = run.rng
	local pick = rng(1, 100)
	local ref, building = someBuilding(run)
	-- A player claims a quest that is done, and a new one sells by hand until they can afford to build.
	local active = Progress.active(run.data.progress)
	if active and active.met and rng(1, 2) == 1 then
		act(run, { tick = 0, kind = if rng(1, 4) == 1 then "claimTwice" else "claim" })
		return
	elseif run.data.wallet.cash < 1000 and rng(1, 3) == 1 then
		local node = rngPick(rng, Content.floors[run.data.progress.deepest].nodes)
		act(run, { tick = 0, kind = "sell", item = node.item, count = rng(1, 40) })
		return
	end
	if pick <= 30 or ref == nil then
		newLine(run)
	elseif pick <= 33 then
		request(run, { { kind = "Remove", ref = ref } })
	elseif pick <= 36 then
		local floors = run.world:floors(PLOT)
		local floor = if rng(1, 4) == 1 then rng(1, floors) else building.floor
		request(run, {
			{
				kind = "Move",
				ref = ref,
				floor = floor,
				x = building.x + rng(-3, 3),
				z = building.z + rng(-3, 3),
				rot = rng(0, 3),
			},
		})
	elseif pick <= 38 then
		-- Turning it round where it stands.
		request(run, {
			{
				kind = "Move",
				ref = ref,
				floor = building.floor,
				x = building.x,
				z = building.z,
				rot = (building.rot + rng(1, 3)) % 4,
			},
		})
	elseif pick <= 45 then
		local tier = if rng(1, 5) == 1 then rng(0, 5) else building.tier + 1
		request(run, { { kind = "SetTier", ref = ref, tier = tier } })
	elseif pick <= 51 then
		request(run, { { kind = "Pause", ref = ref, paused = rng(1, 3) > 1 } })
	elseif pick <= 56 then
		request(run, { { kind = "ClearBelt", ref = ref, whole = rng(1, 2) == 1 } })
	elseif pick <= 59 then
		local config = rng(0, 9)
		if building.typeId == "sorter" then
			config = if rng(1, 6) == 1 then Catalog.ANY_VARIANT else rng(0, #Content.items + 1)
		end
		request(run, { { kind = "Configure", ref = ref, config = config } })
	elseif pick <= 61 then
		-- A copy of a building, paused or not, next to it.
		local floor = building.floor
		local copyOf =
			placeCommand(building.typeId, floor, building.x + rng(-4, 4), building.z + rng(-4, 4), building.rot, {
				config = building.config,
				paused = building.paused or rng(1, 2) == 1,
			})
		request(run, { copyOf })
	elseif pick <= 66 then
		local ids = {}
		for id in Tracks do
			table.insert(ids, id)
		end
		table.sort(ids)
		act(run, { tick = 0, kind = "buy", track = rngPick(rng, ids) })
	elseif pick <= 72 then
		act(run, { tick = 0, kind = if rng(1, 3) == 1 then "claimTwice" else "claim" })
	elseif pick <= 74 then
		act(run, { tick = 0, kind = "breakthrough" })
	elseif pick == 75 then
		act(run, { tick = 0, kind = "recore", seed = rng(0, 2 ^ 30) })
	elseif pick <= 79 then
		local layer = rng(1, run.data.progress.deepest)
		local node = rngPick(rng, Content.floors[layer].nodes)
		act(run, { tick = 0, kind = "sell", item = node.item, count = rng(1, 40) })
	elseif pick <= 85 then
		-- What other services ask for: luck, Hyper Veins, events.
		local choice = rng(1, 5)
		local command: any
		if choice == 1 then
			command = { kind = "SetNextVariant", drillRef = ref, variant = rngPick(rng, Content.variants).id }
		elseif choice == 2 then
			local _, other = someBuilding(run)
			command = {
				kind = "Boost",
				refs = { ref, { floor = other.floor, x = other.x, z = other.z } },
				permille = rng(1000, 4000),
				untilTick = run.world:tick(PLOT) + rng(1, 300),
			}
		elseif choice == 3 then
			command = { kind = "SetSpeed", permille = rngPick(rng, { 500, 1000, 1000, 2000, 3000 }) }
		elseif choice == 4 then
			local recipes = {}
			for _, recipe in Content.recipes do
				if recipe.boosted then
					table.insert(recipes, recipe.id)
				end
			end
			command = { kind = "UnlockRecipe", recipeId = rngPick(rng, recipes) }
		else
			command = { kind = "ClearItems" }
		end
		act(run, { tick = 0, kind = "issue", commands = { command } })
	elseif pick <= 92 then
		-- Things that must be refused.
		local choice = rng(1, 7)
		local commands: { any }
		if choice == 1 then
			commands = { placeCommand("belt", rng(0, 9), rng(-2, 25), rng(-2, 25), rng(0, 3)) }
		elseif choice == 2 then
			commands = { { kind = "Remove", ref = rngPick(rng, { NO_ID, -1, 0, -1000 }) } }
		elseif choice == 3 then
			commands = { { kind = "Move", ref = -1, floor = 1, x = 2, z = 2, rot = 0 } }
		elseif choice == 4 then
			commands = { placeCommand("drill", 1, rng(0, 22), rng(0, 22), rng(0, 3)) }
		elseif choice == 5 then
			commands = { placeCommand(rngPick(rng, { "belt", "forge", "drill" }), 1, 5, 5, rng(4, 9)) }
		elseif choice == 6 then
			act(run, { tick = 0, kind = "foreign", commands = { { kind = "Remove", ref = ref } } })
			return
		else
			act(run, {
				tick = 0,
				kind = "garbage",
				commands = {
					rngPick(
						rng,
						{
							{ kind = "Place", typeIndex = 200, floor = 1, x = 1, z = 1, rot = 0, tier = 1, config = 0 },
							{ kind = "UnlockFloor", floor = 6 },
							{ kind = "LoadLayout", buildings = {} },
							{ kind = "SetSpeed", permille = 99999 },
						} :: { any }
					),
				},
			})
			return
		end
		request(run, commands)
	else
		-- A building at a cell that is free, with nothing to do.
		local floor = rng(1, run.world:floors(PLOT))
		local typeId = rngPick(rng, { "forge", "cracker", "assembler", "generator", "cash_portal", "belt", "splitter" })
		request(run, { placeCommand(typeId, floor, rng(0, 22), rng(0, 21), rng(0, 3)) })
	end
end

-- Several requests that reach the server in one tick: what a player might do, with a turn and a clear after each, as
-- a client that wants to cost the server the most would send.
local function burst(run: Run)
	local rng = run.rng
	for _ = 1, rng(2, 6) do
		randomAction(run)
		local ref, building = someBuilding(run)
		local other = someBuilding(run)
		if ref then
			local rot = (building.rot + rng(1, 3)) % 4
			request(run, {
				{ kind = "Move", ref = ref, floor = building.floor, x = building.x, z = building.z, rot = rot },
				{ kind = "ClearBelt", ref = other, whole = rng(1, 3) > 1 },
			})
			request(run, { { kind = "ClearBelt", ref = ref, whole = true } })
		end
	end
end

-- Starting ----------------------------------------------------------------------------------------------------------

-- A player with everything unlocked and plenty of cash, on a random layer.
local function richData(rng: simkit.Rng): Data
	local progress = Progress.new()
	for _, def in Content.buildings do
		progress.buildings[def.id] = true
		progress.tiers[def.id] = #def.tiers
	end
	local deepest = rng(1, #Content.floors)
	progress.deepest = deepest
	progress.recores = if deepest >= 5 then 1 else rng(0, 1)
	for layer = 1, deepest - 1 do
		progress.layers[layer] = { quest = #Content.quests[layer] + 1, sold = 0 }
	end
	progress.layers[deepest] = { quest = rng(1, #Content.quests[deepest]), sold = 0 }
	progress.firstShiny = true
	for _, recipe in Content.recipes do
		if recipe.boosted and rng(1, 2) == 1 then
			progress.recipes[recipe.id] = true
		end
	end
	local wallet = Wallet.new()
	wallet.cash = 10 ^ rng(5, 10)
	wallet.lifetime = wallet.cash
	return { wallet = wallet, progress = progress, upgrades = Upgrades.new() }
end

local function newRun(seed: number, start: string): Run
	local rng = simkit.rng(seed * 7919 + 13)
	local content = Content
	local data: Data = if start == "fresh"
		then { wallet = Wallet.new(), progress = Progress.new(), upgrades = Upgrades.new() }
		else richData(rng)
	local plotSeed = rng(0, 2 ^ 30)
	local world, client = Sim.new(content), Sim.new(content)
	world:addPlot(PLOT, plotSeed)
	client:addPlot(PLOT, plotSeed)
	local run: Run = {
		seed = seed,
		rng = rng,
		world = world,
		client = client,
		copy = nil,
		wire = Wire.new(content),
		player = { UserId = 1, Name = "player" },
		stranger = { UserId = 2, Name = "stranger" },
		data = data,
		waiting = Waiting.new(),
		judged = {},
		wantPaused = {},
		draft = nil,
		ledger = { base = data.wallet.cash, earned = 0, given = 0, spent = 0, sparks = data.wallet.sparks },
		accepted = 0,
		refusedCount = 0,
		sold = 0,
		made = 0,
		crafts = 0,
		quest = nil,
		ready = {},
		paused = {},
		recorded = {},
		did = {},
		compareEvery = nil,
		tick = 0,
		acted = false,
	}
	return run
end

-- The first things the server does for a plot: its floors and recipes.
local function setUp(run: Run)
	local progress = run.data.progress
	if progress.deepest > 1 then
		issue(run, { kind = "UnlockFloor", floor = progress.deepest })
	end
	for _, command in Progress.recipeCommands(progress) do
		issue(run, command)
	end
end

-- Whether the layout gives the same hash when placed in another order. Crackers go first, in the same order, since
-- their rolls depend on their ids.
local function checkOrder(run: Run)
	local layout = run.world:layout(PLOT)
	local floors = run.world:floors(PLOT)
	local plot = run.world.plots[PLOT]
	local function build(entries: { Types.LayoutBuilding }): Sim.World
		local world = Sim.new(Content)
		world:addPlot(PLOT, plot.seed)
		if floors > 1 then
			world:apply(PLOT, { kind = "UnlockFloor", floor = floors })
		end
		for index, recipe in world.catalog.recipes do
			if plot.unlocked[index] then
				world:apply(PLOT, { kind = "UnlockRecipe", recipeId = recipe.id })
			end
		end
		for _, entry in entries do
			local command: any = table.clone(entry)
			command.kind = "Place"
			world:apply(PLOT, command)
		end
		for _ = 1, 200 do
			world:step()
		end
		return world
	end
	local crackers, rest = {}, {}
	for _, entry in layout do
		table.insert(if entry.typeId == "cracker" then crackers else rest, entry)
	end
	local shuffled = table.clone(rest)
	for i = #shuffled, 2, -1 do
		local j = run.rng(1, i)
		shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
	end
	local first = build(table.move(rest, 1, #rest, #crackers + 1, table.clone(crackers)))
	local second = build(table.move(shuffled, 1, #shuffled, #crackers + 1, table.clone(crackers)))
	check(first:hash(PLOT) == second:hash(PLOT), "order", function()
		return `{#layout} buildings: {first:hash(PLOT)} in the order placed, {second:hash(PLOT)} shuffled`
	end)
end

-- A building as one line, for comparing layouts.
local function describeEntry(entry: Types.LayoutBuilding, catalog: any): string
	local config = entry.config or 0
	if entry.filter then
		config = if entry.filter == Catalog.ANY_VARIANT_FILTER
			then Catalog.ANY_VARIANT
			else catalog.itemIndex[entry.filter]
	end
	return `{entry.typeId} {entry.floor} {entry.x},{entry.z} turned {entry.rot} Level {entry.tier or 1} set {config}`
		.. (if entry.paused then " paused" else "")
end

local function describeLayout(layout: { Types.LayoutBuilding }, catalog: any): { string }
	local lines = {}
	for _, entry in layout do
		table.insert(lines, describeEntry(entry, catalog))
	end
	table.sort(lines)
	return lines
end

-- The plot saved and loaded as FactoryService does on a rejoin: SavedLayout packs and unpacks it, and SimService.place
-- sends each building through the wire as a Place. It must come back as it was.
function factorykit.rejoin(world: Sim.World, plotId: any, wire: any): Sim.World
	local saved = SavedLayout.unpack(SavedLayout.pack(world:layout(plotId)))
	local plot = world.plots[plotId]
	local again = Sim.new(world.catalog.content)
	again:addPlot(plotId, plot.seed)
	if plot.floors > 1 then
		again:apply(plotId, { kind = "UnlockFloor", floor = plot.floors })
	end
	for _, entry in saved do
		local command: any = table.clone(entry)
		command.kind = "Place"
		local wired = wire:pack(command)
		local same = if wired then wire:unpack(wired) else nil
		if same then
			again:apply(plotId, same)
		end
	end
	again:step()
	return again
end

local function checkRejoin(run: Run)
	local again = factorykit.rejoin(run.world, PLOT, run.wire)
	local catalog = run.world.catalog
	local was = table.concat(describeLayout(run.world:layout(PLOT), catalog), "\n")
	local now = table.concat(describeLayout(again:layout(PLOT), catalog), "\n")
	if was ~= now then
		local before, after = string.split(was, "\n"), string.split(now, "\n")
		local first = 1
		while before[first] == after[first] do
			first += 1
		end
		fail("rejoin", `{#before} buildings before, {#after} after; first difference: {before[first]} / {after[first]}`)
	end
end

-- Running -----------------------------------------------------------------------------------------------------------

local function describeError(problem: any): (string, string)
	if type(problem) == "table" and problem[FAILURE] then
		return problem.rule, `{problem.rule}: {problem.detail}`
	end
	return "error", `error: {tostring(problem)}`
end

-- Runs one seed. Never raises an error: a failure is in the result.
function factorykit.run(seed: number, options: Options?): Result
	local opts: Options = options or {}
	local ticks = opts.ticks or 3000
	local start = opts.start or (if seed % 4 == 0 then "fresh" else "rich")
	local run = newRun(seed, start)
	run.compareEvery = opts.compareEvery
	local replay = opts.actions
	local snapshotAt = opts.snapshotAt or (ticks // 3 + seed % (ticks // 3 + 1))

	local before = BuildPolicy.get()
	BuildPolicy.set(policy :: any)
	current = run
	Model.addOutput = watchedAddOutput
	Links.rebuild = watchedRebuild
	local ok, problem = pcall(function()
		setUp(run)
		local nextAction = 1
		for t = 0, ticks - 1 do
			if replay then
				while nextAction <= #replay and replay[nextAction].tick <= t do
					local action = table.clone(replay[nextAction])
					table.insert(run.recorded, action)
					play(run, action)
					nextAction += 1
				end
			else
				-- Most of the building happens early on.
				local chance = if t < 200 then 3 elseif t < ticks // 2 then 12 else 30
				if run.rng(1, chance) == 1 then
					randomAction(run)
					if opts.bursts and run.rng(1, 3) == 1 then
						burst(run)
					end
				end
			end
			if t == snapshotAt and snapshotAt > 0 then
				local copy = Sim.new(Content)
				copy:restore(PLOT, run.world:snapshot(PLOT))
				run.copy = copy
				checkRejoin(run)
			end
			tick(run)
		end
		if opts.order then
			checkOrder(run)
		end
	end)
	Model.addOutput = originalAddOutput
	Links.rebuild = originalRebuild
	watching = nil
	current = nil
	BuildPolicy.set(before)

	local rule, message = nil, nil
	if not ok then
		rule, message = describeError(problem)
	end
	local count = 0
	run.world:forEachBuilding(PLOT, function()
		count += 1
	end)
	local hashOk, hash = pcall(function()
		return run.world:hash(PLOT)
	end)
	return {
		seed = seed,
		ok = ok,
		problem = message,
		rule = rule,
		tick = run.tick,
		actions = run.recorded,
		buildings = count,
		sold = run.sold,
		made = run.made,
		crafts = run.crafts,
		accepted = run.accepted,
		refusedCount = run.refusedCount,
		hash = if hashOk then hash else 0,
		did = run.did,
		layout = run.world:layout(PLOT),
	}
end

-- Runs a seed twice and compares. Returns the first result, failed if the two differ.
function factorykit.twice(seed: number, options: Options?): Result
	local first = factorykit.run(seed, options)
	if not first.ok then
		return first
	end
	local second = factorykit.run(seed, options)
	if second.hash ~= first.hash or second.sold ~= first.sold or #second.actions ~= #first.actions then
		first.ok = false
		first.rule = "twice"
		first.problem = `twice: hash {first.hash} then {second.hash}, sold {first.sold} then {second.sold}`
	end
	return first
end

-- Cuts a failing run down: drops actions, and ticks after the failure, while it still fails by the same rule. Returns
-- the smallest list of actions found and the result of playing it.
function factorykit.shrink(seed: number, failed: Result, options: Options?): ({ Action }, Result)
	local opts: Options = table.clone(options or {})
	local rule = failed.rule
	local ticks = failed.tick + 1
	opts.ticks = ticks
	local function fails(actions: { Action }): Result?
		opts.actions = actions
		local result = factorykit.run(seed, opts)
		return if not result.ok and result.rule == rule then result else nil
	end
	local actions = table.clone(failed.actions)
	local last = fails(actions)
	if last == nil then
		-- It only fails with what came before the snapshot, or the generator: keep it whole.
		return actions, failed
	end
	local chunk = #actions // 2
	while chunk >= 1 do
		local i = 1
		while i <= #actions do
			local trial = table.clone(actions)
			for _ = 1, math.min(chunk, #trial - i + 1) do
				table.remove(trial, i)
			end
			local result = fails(trial)
			if result then
				actions = trial
				last = result
			else
				i += chunk
			end
		end
		chunk //= 2
	end
	return actions, last :: Result
end

-- An action as one line of Luau, for a unit test.
function factorykit.format(action: Action): string
	local function value(v: any): string
		if type(v) == "string" then
			return string.format("%q", v)
		elseif type(v) ~= "table" then
			return tostring(v)
		end
		local keys = {}
		for key in v do
			table.insert(keys, key)
		end
		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)
		local parts = {}
		if #v > 0 or next(v) == nil then
			for _, entry in v do
				table.insert(parts, value(entry))
			end
		else
			for _, key in keys do
				table.insert(parts, `{key} = {value(v[key])}`)
			end
		end
		return "{ " .. table.concat(parts, ", ") .. " }"
	end
	return value(action)
end

return factorykit
