--!strict
-- Runs every plot's factory, takes build requests, and keeps clients' copies in step. A plot's id in the simulation
-- is its plot index.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Blueprints = require(ReplicatedStorage.Shared.rules.Blueprints)
local Content = require(ReplicatedStorage.Shared.content.Content)
local BuildPolicy = require(script.Parent.BuildPolicy)
local Draft = require(script.Parent.Draft)
local FrameProbe = require(script.Parent.FrameProbe)
local Fresh = require(script.Parent.Fresh)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Intake = require(script.Parent.Intake)
local Net = require(ServerScriptService.Net)
local Pacer = require(ReplicatedStorage.Shared.util.Pacer)
local PlotService = require(script.Parent.Parent.world.PlotService)
local Signal = require(ReplicatedStorage.Packages.Signal)
local Sim = require(ReplicatedStorage.Shared.sim.Sim)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local TokenBucket = require(script.Parent.TokenBucket)
local Waiting = require(script.Parent.Waiting)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Upgrades = require(ReplicatedStorage.Shared.rules.Upgrades)
local Wire = require(ReplicatedStorage.Shared.net.Wire)

type Event<T...> = {
	Fire: (self: any, T...) -> (),
	Connect: (self: any, handler: (T...) -> ()) -> { Disconnect: (self: any) -> () },
}

type Plot = {
	index: number,
	owner: Player,
	-- The commands for the next tick.
	waiting: Waiting.Waiting,
	-- Subscribers get a snapshot instead of these commands.
	isQuiet: boolean,
	-- Made when a request needs it, and good until the next commands run.
	draft: Draft.Draft?,
	subscribers: { [Player]: true },
	-- Something was built since the last layout went out.
	layoutChanged: boolean,
	layoutSentAt: number,
	hash: number,
	hashTick: number,
	-- The plot at the end of a tick, for everyone who asks for it before the next. Nil once it's out of date.
	snapshot: buffer?,
}

-- A player that messages go to.
type Viewer = {
	build: TokenBucket.TokenBucket,
	subscribe: TokenBucket.TokenBucket,
	resync: TokenBucket.TokenBucket,
	-- How many of their messages were refused, by reason.
	refused: { [string]: number },
}

export type BuildRequest = {
	requestId: number,
	plot: number,
	actions: { Wire.Command },
}

local TICK_SECONDS = 1 / Grid.TICKS_PER_SECOND
-- The most of a frame that working out a rebuild takes, give or take a step of it.
local REBUILD_SECONDS = 0.008

local SimService = {}

-- Fires with (plotIndex, stats) for every plot, every tick.
SimService.statsDrained = (Signal.new() :: any) :: Event<number, Types.Stats>
-- Fires with (plotIndex, owner) when a plot can be built on.
SimService.plotAdded = (Signal.new() :: any) :: Event<number, Player>
-- Fires with (plotIndex) when a plot has been emptied for a Recore, which sets its speed back to normal too.
SimService.plotReset = (Signal.new() :: any) :: Event<number>

local world = Sim.new(Content, true)
local wire = Wire.new(Content)
local plots: { [number]: Plot } = {}
local viewers: { [Player]: Viewer } = {}

local tick = 0
-- Seconds since the last tick was due, or nil before the first frame.
local behind: number? = nil
local skipped = 0
local refused: { [string]: number } = {}
local tickSeconds = 0
local slowestTickSeconds = 0

-- Sending -------------------------------------------------------------------------------------------------------------

local function subscribersOf(plot: Plot): { Player }
	local list = {}
	for player in plot.subscribers do
		table.insert(list, player)
	end
	return list
end

local function allViewers(): { Player }
	local list = {}
	for player in viewers do
		table.insert(list, player)
	end
	return list
end

local function stateOf(plotIndex: number, withLayout: boolean): any
	local plot = plots[plotIndex]
	return {
		plot = plotIndex,
		ownerUserId = if plot then plot.owner.UserId else nil,
		unlockedFloors = if plot then PlotService.getUnlocked(plotIndex) else 1,
		layout = if plot and withLayout then wire:packLayout(world:layout(plotIndex)) else nil,
	}
end

local function sendClock(list: { Player })
	Net.Clock.fireList(list, { tick = tick, serverTime = workspace:GetServerTimeNow() - (behind or 0) })
end

local function sendSnapshot(player: Player, plot: Plot)
	sendClock({ player })
	-- After a bad moment every player asks for every plot at once.
	local snapshot = plot.snapshot or world:snapshot(plot.index)
	plot.snapshot = snapshot
	Net.PlotSnapshot.fire(player, { plot = plot.index, tick = tick, snapshot = snapshot })
end

-- Sends what is built on a plot to the players who only see that much of it.
local function sendLayout(plot: Plot)
	plot.layoutChanged = false
	plot.layoutSentAt = os.clock()
	local list = {}
	for player in viewers do
		if not plot.subscribers[player] then
			table.insert(list, player)
		end
	end
	if #list > 0 then
		Net.PlotState.fireList(list, stateOf(plot.index, true))
	end
end

-- Plots ---------------------------------------------------------------------------------------------------------------

local function queue(plot: Plot, command: Types.Command, wired: Wire.Command)
	plot.waiting:add(command, wired)
end

local function draftOf(plot: Plot): Draft.Draft
	local known = plot.draft
	if known then
		return known
	end
	local draft = Draft.new(world, plot.index, Content.tuning.buildingsPerFloor)
	plot.draft = draft
	for _, command in (plot.waiting:list()) do
		draft:try(command)
	end
	return draft
end

local function addPlot(plotIndex: number, owner: Player)
	-- Every client gets the seed, so it is nothing to go by: it only makes plots differ on the same luck.
	world:addPlot(plotIndex, plotIndex)
	plots[plotIndex] = {
		index = plotIndex,
		owner = owner,
		waiting = Waiting.new(),
		isQuiet = false,
		draft = nil,
		subscribers = {},
		layoutChanged = false,
		layoutSentAt = 0,
		hash = 0,
		hashTick = 0,
		snapshot = nil,
	}
	local floors = PlotService.getUnlocked(plotIndex)
	if floors > 1 then
		SimService.issue(plotIndex, { kind = "UnlockFloor", floor = math.min(floors, #Content.floors) })
	end
	Net.PlotState.fireList(allViewers(), stateOf(plotIndex, false))
	SimService.plotAdded:Fire(plotIndex, owner)
end

local function removePlot(plot: Plot)
	plots[plot.index] = nil
	world:removePlot(plot.index)
	Net.PlotState.fireList(allViewers(), stateOf(plot.index, false))
end

local function setOwner(plotIndex: number, owner: Player?)
	local plot = plots[plotIndex]
	if plot and plot.owner ~= owner then
		removePlot(plot)
	end
	if owner and plots[plotIndex] == nil then
		addPlot(plotIndex, owner)
	end
end

local function floorUnlocked(plotIndex: number, floor: number)
	local plot = plots[plotIndex]
	if plot == nil then
		return
	end
	-- The shaft has more floors than there are layers to play on so far.
	if floor > 1 and floor <= #Content.floors then
		SimService.issue(plotIndex, { kind = "UnlockFloor", floor = floor })
	end
	Net.PlotState.fireList(allViewers(), stateOf(plotIndex, false))
end

-- Ticks ---------------------------------------------------------------------------------------------------------------

local function applyCommands(plot: Plot)
	if plot.waiting:count() == 0 then
		return
	end
	local commands, wired = plot.waiting:list()
	for _, command in commands do
		world:apply(plot.index, command)
	end
	local list = subscribersOf(plot)
	if #list > 0 and not plot.isQuiet then
		Net.PlotCommands.fireList(list, { plot = plot.index, tick = tick, commands = wired })
	end
	plot.waiting = Waiting.new()
	plot.draft = nil
end

local function drain(plot: Plot)
	local stats = world:drainStats(plot.index)
	for _, event in stats.events do
		if event.kind ~= "Sold" and event.kind ~= "Rejected" then
			plot.layoutChanged = true
		end
	end
	SimService.statsDrained:Fire(plot.index, stats)
end

local function sendHash(plot: Plot)
	local list = subscribersOf(plot)
	if #list > 0 then
		plot.hash = world:hash(plot.index)
		plot.hashTick = tick
		Net.PlotHash.fireList(list, { plot = plot.index, tick = tick, hash = plot.hash })
	end
end

-- Sends the luck of the tick that has just run to those with a copy of a plot that something was rolled on. Not before: a
-- client that knew it could time its crafts by it.
local function sendLuck(luck: number)
	local list: { Player } = {}
	local isListed: { [Player]: boolean } = {}
	for _, plot in plots do
		if world:hasRolled(plot.index) then
			for player in plot.subscribers do
				if not isListed[player] then
					isListed[player] = true
					table.insert(list, player)
				end
			end
		end
	end
	if #list > 0 then
		Net.TickLuck.fireList(list, { tick = tick, luck = luck })
	end
end

local function runTick()
	local probing = FrameProbe.isOn()
	local at = if probing then os.clock() else 0
	-- Adds the time since the last stage to this one, when measuring.
	local function lap(stage: string)
		if probing then
			local now = os.clock()
			FrameProbe.add(stage, now - at)
			at = now
		end
	end
	tick += 1
	for _, plot in plots do
		plot.snapshot = nil
		applyCommands(plot)
	end
	lap("tick.apply")
	local luck = Fresh.number()
	world:step(luck)
	sendLuck(luck)
	lap("tick.step")
	for _, plot in plots do
		drain(plot)
		lap("tick.drain")
		if plot.isQuiet then
			plot.isQuiet = false
			for player in plot.subscribers do
				sendSnapshot(player, plot)
			end
			lap("tick.snapshot")
		end
	end
	for _, plot in plots do
		-- On different ticks for each plot, because it isn't quick.
		if (tick + plot.index) % SyncConfig.HASH_TICKS == 0 then
			sendHash(plot)
			lap("tick.hash")
		end
		if plot.layoutChanged and os.clock() - plot.layoutSentAt >= SyncConfig.LAYOUT_SECONDS then
			sendLayout(plot)
			lap("tick.layout")
		end
	end
end

local function step(dt: number)
	-- The first frame comes after the wait for the server to start.
	local passed = if behind then behind + dt else 0
	local due = passed // TICK_SECONDS
	behind = passed - due * TICK_SECONDS
	local skips = math.max(due - SyncConfig.MAX_TICKS_PER_FRAME, 0)
	FrameProbe.frame(dt, due, skips)
	if skips > 0 then
		skipped += skips
		-- In a Studio playtest the client runs on this thread too, so a slow client frame shows up here: FrameProbe tells
		-- the two apart.
		local gap = string.format("%.2f", dt)
		warn(`[Deepbelt] the server fell behind and skipped {skips} ticks, after a frame {gap} s long`)
		due = SyncConfig.MAX_TICKS_PER_FRAME
	end
	local before = tick
	for _ = 1, due do
		local start = os.clock()
		runTick()
		local seconds = os.clock() - start
		tickSeconds += (seconds - tickSeconds) * 0.02
		slowestTickSeconds = math.max(slowestTickSeconds, seconds)
	end
	-- Clients go on by the clock alone, so they have to hear at once that ticks were skipped, or they run ahead of the
	-- server and what is built comes too late for them.
	if skips > 0 or tick // SyncConfig.CLOCK_TICKS ~= before // SyncConfig.CLOCK_TICKS then
		local start = os.clock()
		sendClock(allViewers())
		FrameProbe.add("tick.clock", os.clock() - start)
	end
end

-- Messages from clients -------------------------------------------------------------------------------------------------

local function refuse(viewer: Viewer, reason: string): string
	viewer.refused[reason] = (viewer.refused[reason] or 0) + 1
	refused[reason] = (refused[reason] or 0) + 1
	return reason
end

local function judge(player: Player, viewer: Viewer, request: BuildRequest): string
	if not viewer.build:take(os.clock()) then
		return Intake.Reason.RateLimited
	end
	local plot = plots[request.plot]
	if plot == nil or plot.owner ~= player then
		return Intake.Reason.NotYourPlot
	end
	local commands, wired = {}, {}
	for _, action in request.actions do
		local command = if Wire.isForPlayers(action.kind) then wire:unpack(action) else nil
		if command == nil then
			return Intake.Reason.BadRequest
		end
		if command.kind == "Place" then
			local tier = BuildPolicy.get().fixedTier(player, command.typeId)
			if tier and tier ~= command.tier then
				command.tier = tier
				action = wire:pack(command) :: Wire.Command
			end
		end
		table.insert(commands, command)
		table.insert(wired, action)
	end
	local reason = Intake.accept(player, draftOf(plot), commands)
	if reason == Intake.Reason.Ok then
		for i, command in commands do
			queue(plot, command, wired[i])
		end
	end
	return reason
end

-- Runs commands that the server worked out for a player, such as a blueprint's, as if they had asked for them: checked,
-- paid for and sent to everyone. All of them or none. Returns a reason from Intake.
function SimService.requestFor(player: Player, plotIndex: number, list: { Types.Command }): string
	local plot = plots[plotIndex]
	if plot == nil or plot.owner ~= player then
		return Intake.Reason.NotYourPlot
	end
	local commands, wired = {}, {}
	for _, command in list do
		local packed = wire:pack(command)
		local same = if packed then wire:unpack(packed) else nil
		if packed == nil or same == nil then
			return Intake.Reason.BadRequest
		end
		table.insert(commands, same)
		table.insert(wired, packed)
	end
	local reason = Intake.accept(player, draftOf(plot), commands)
	if reason == Intake.Reason.Ok then
		for i, command in commands do
			queue(plot, command, wired[i])
		end
	end
	return reason
end

-- Works out how to build a floor of a plot again from its blueprint, as it will be once what is waiting has been done.
-- May take a few frames, so the plot may have changed by the end. See Blueprints.rebuild.
function SimService.planRebuild(
	plotIndex: number,
	saved: Blueprints.Saved,
	floor: number,
	levels: Upgrades.Levels,
	recipes: { [string]: boolean },
	cash: number?
): Blueprints.Rebuild?
	local plot = plots[plotIndex]
	if plot == nil then
		return nil
	end
	local draft = draftOf(plot)
	local now = { view = draft.view, owned = draft.owned, levels = levels, recipes = recipes }
	return Blueprints.rebuild(now, saved, floor, cash, Pacer.new(REBUILD_SECONDS))
end

-- Empties a plot and seals every floor but the first, for a Recore. Its subscribers get the empty plot.
function SimService.resetPlot(plotIndex: number)
	local plot = plots[plotIndex]
	if plot == nil then
		return
	end
	PlotService.relock(plotIndex)
	world:removePlot(plotIndex)
	world:addPlot(plotIndex, plotIndex)
	plot.waiting = Waiting.new()
	plot.draft = nil
	plot.snapshot = nil
	plot.isQuiet = true
	plot.layoutChanged = true
	Net.PlotState.fireList(allViewers(), stateOf(plotIndex, false))
	SimService.plotReset:Fire(plotIndex)
end

-- Handles a build request as if it had come from the player's client, and answers it.
function SimService.request(player: Player, request: BuildRequest)
	local viewer = viewers[player]
	if viewer == nil then
		return
	end
	local reason = judge(player, viewer, request)
	local ok = reason == Intake.Reason.Ok
	if not ok then
		refuse(viewer, reason)
	end
	Net.BuildResult.fire(player, { requestId = request.requestId, ok = ok, reason = reason, tick = tick + 1 })
end

local function subscribe(player: Player, plotIndex: number)
	local viewer = viewers[player]
	if viewer == nil then
		return
	elseif not viewer.subscribe:take(os.clock()) then
		refuse(viewer, Intake.Reason.RateLimited)
		return
	end
	local plot = plots[plotIndex]
	-- Without one, its owner has just left.
	if plot then
		plot.subscribers[player] = true
		sendSnapshot(player, plot)
	end
end

local function unsubscribe(player: Player, plotIndex: number)
	local viewer = viewers[player]
	if viewer == nil then
		return
	elseif not viewer.subscribe:take(os.clock()) then
		refuse(viewer, Intake.Reason.RateLimited)
		return
	end
	local plot = plots[plotIndex]
	if plot and plot.subscribers[player] then
		plot.subscribers[player] = nil
		-- They may have missed what was built while this was on its way.
		Net.PlotState.fire(player, stateOf(plotIndex, true))
	end
end

local function resync(player: Player, plotIndex: number)
	local viewer = viewers[player]
	if viewer == nil then
		return
	elseif not viewer.resync:take(os.clock()) then
		refuse(viewer, Intake.Reason.RateLimited)
		return
	end
	local plot = plots[plotIndex]
	if plot and plot.subscribers[player] then
		sendSnapshot(player, plot)
	end
end

local function addViewer(player: Player)
	local now = os.clock()
	if viewers[player] then
		return
	end
	viewers[player] = {
		build = TokenBucket.new(SyncConfig.BUILD_LIMIT, now),
		subscribe = TokenBucket.new(SyncConfig.SUBSCRIBE_LIMIT, now),
		resync = TokenBucket.new(SyncConfig.RESYNC_LIMIT, now),
		refused = {},
	}
	for plotIndex in plots do
		Net.PlotState.fire(player, stateOf(plotIndex, true))
	end
end

local function removeViewer(player: Player)
	viewers[player] = nil
	for _, plot in plots do
		plot.subscribers[player] = nil
	end
end

-- For other services ----------------------------------------------------------------------------------------------------

-- Queues a command for the next tick, without checking whether the plot's owner may. False when it makes no sense.
-- A Boost's untilTick counts in the plot's own ticks: world():tick(plotIndex).
function SimService.issue(plotIndex: number, command: Types.Command): boolean
	local plot = plots[plotIndex]
	local wired = wire:pack(command)
	if plot == nil or wired == nil then
		return false
	end
	-- What clients will run, so the two can't differ.
	local same = wire:unpack(wired) :: Types.Command
	if plot.draft then
		plot.draft:try(same)
	end
	queue(plot, same, wired)
	return true
end

-- Opens a floor of a plot, along with any still sealed above it, in the world and in the simulation.
function SimService.unlockFloor(plotIndex: number, floor: number)
	PlotService.unlockFloor(plotIndex, floor)
end

-- Places buildings on a plot on the next tick, in order, without checking whether the plot's owner may. Players just see
-- them there, rather than being built. Returns the ones that don't fit.
function SimService.place(plotIndex: number, buildings: { Types.LayoutBuilding }): { Types.LayoutBuilding }
	local plot = plots[plotIndex]
	local left: { Types.LayoutBuilding } = {}
	for _, building in buildings do
		local command = table.clone(building) :: any
		command.kind = "Place"
		local wired = wire:pack(command)
		local same = if wired then wire:unpack(wired) else nil
		if plot and wired and same and draftOf(plot):try(same) then
			queue(plot, same, wired)
			plot.isQuiet = true
		else
			table.insert(left, building)
		end
	end
	return left
end

function SimService.hasPlot(plotIndex: number): boolean
	return plots[plotIndex] ~= nil
end

-- What is built on a plot, as the LoadLayout command takes it. What is about to be built has been paid for already, so
-- that counts too.
function SimService.layout(plotIndex: number): { Types.LayoutBuilding }
	local plot = plots[plotIndex]
	if plot == nil or plot.waiting:count() == 0 then
		return world:layout(plotIndex)
	end
	-- A copy of the plot, one tick ahead.
	local ahead = Sim.new(Content, true)
	ahead:addPlot(plotIndex, 0)
	ahead:restore(plotIndex, world:snapshot(plotIndex))
	for _, command in (plot.waiting:list()) do
		ahead:apply(plotIndex, command)
	end
	ahead:stepPlot(plotIndex)
	return ahead:layout(plotIndex)
end

-- The simulation, to look at but not to change.
function SimService.world(): Sim.World
	return world
end

-- How many ticks have run.
function SimService.tick(): number
	return tick
end

-- How many messages were refused, by reason. For one player, or for everyone since the server started.
function SimService.refusals(player: Player?): { [string]: number }
	if player then
		local viewer = viewers[player]
		return if viewer then table.clone(viewer.refused) else {}
	end
	return table.clone(refused)
end

-- For measuring. Asking starts the slowest tick again.
function SimService.stats(): {
	tick: number,
	skippedTicks: number,
	tickSeconds: number,
	slowestTickSeconds: number,
	hashes: { [number]: { tick: number, hash: number, subscribers: number } },
}
	local hashes = {}
	for plotIndex, plot in plots do
		hashes[plotIndex] = { tick = plot.hashTick, hash = plot.hash, subscribers = #subscribersOf(plot) }
	end
	local slowest = slowestTickSeconds
	slowestTickSeconds = 0
	return {
		tick = tick,
		skippedTicks = skipped,
		tickSeconds = tickSeconds,
		slowestTickSeconds = slowest,
		hashes = hashes,
	}
end

-- Call before PlotService starts giving out plots.
function SimService.init()
	PlotService.ownerChanged:Connect(setOwner)
	PlotService.floorUnlocked:Connect(floorUnlocked)
	Players.PlayerAdded:Connect(addViewer)
	Players.PlayerRemoving:Connect(removeViewer)
	for _, player in Players:GetPlayers() do
		addViewer(player)
	end
end

function SimService.start()
	Net.Subscribe.on(FrameProbe.wrap("net.subscribe", function(player, message)
		subscribe(player, message.plot)
	end))
	Net.Unsubscribe.on(FrameProbe.wrap("net.unsubscribe", function(player, message)
		unsubscribe(player, message.plot)
	end))
	Net.RequestResync.on(FrameProbe.wrap("net.resync", function(player, message)
		resync(player, message.plot)
	end))
	Net.BuildRequest.on(FrameProbe.wrap("net.build", function(player, message)
		SimService.request(player, message :: any)
	end))
	RunService.Heartbeat:Connect(step)
end

return SimService
