--!strict
-- Mirrors the factories on the player's plot and any they are near, so there is something to draw. Nothing here decides
-- anything: the server has the real ones.
--
-- A plot near the player is subscribed to, and its simulation runs here a few ticks behind the server's. For the others,
-- all there is to know is who owns them and what is built there.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Content = require(ReplicatedStorage.Shared.content.Content)
local DelayControl = require(script.Parent.DelayControl)
local Mirror = require(script.Parent.Mirror)
local Net = require(ReplicatedStorage.Net)
local PlotRange = require(script.Parent.PlotRange)
local ServerClock = require(script.Parent.ServerClock)
local Signal = require(ReplicatedStorage.Packages.Signal)
local Sim = require(ReplicatedStorage.Shared.sim.Sim)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local Types = require(ReplicatedStorage.Shared.sim.Types)
local Wire = require(ReplicatedStorage.Shared.net.Wire)
local FrameProbe = require("../FrameProbe")

type Event<T...> = {
	Fire: (self: any, T...) -> (),
	Connect: (self: any, handler: (T...) -> ()) -> { Disconnect: (self: any) -> () },
}

-- A plot somebody owns.
export type PlotInfo = {
	ownerUserId: number,
	unlockedFloors: number,
}

type Plot = PlotInfo & {
	-- The last thing heard about what is built there. Out of date while subscribed.
	layout: { Types.LayoutBuilding },
	mirror: Mirror.Mirror?,
	-- When the server was last asked for a snapshot, and how many times that was to resync.
	askedAt: number,
	resyncs: number,
	-- When the camera got too far away.
	leftAt: number?,
}

local RANGE_CHECK_SECONDS = 0.5
-- How long to wait for a first snapshot before asking again.
local SNAPSHOT_SECONDS = 5
-- How long after joining not to judge how quick messages are. They wait for the game to load.
local SETTLE_SECONDS = 5

local localPlayer = Players.LocalPlayer

local SimClient = {}

-- Fires with (plotIndex) when a plot gets an owner, and when it loses them. Everything on it goes too.
SimClient.plotAdded = (Signal.new() :: any) :: Event<number>
SimClient.plotRemoved = (Signal.new() :: any) :: Event<number>
-- Fires with (plotIndex) when a plot starts over with nothing on it, as after a Recore: its layers are shut again.
SimClient.plotReset = (Signal.new() :: any) :: Event<number>
-- Fires with (plotIndex, events) each time a subscribed plot's simulation runs a tick.
SimClient.ticked = (Signal.new() :: any) :: Event<number, { Types.Event }>
-- Fires with (plotIndex) when a plot is now subscribed, and when its simulation is replaced to resync it. Everything on
-- it may be different.
SimClient.snapshotLoaded = (Signal.new() :: any) :: Event<number>
-- Fires with (plotIndex) when what is built on a plot that isn't subscribed or how many floors are open there has
-- changed, or it has just stopped being subscribed. See SimClient.layout.
SimClient.layoutChanged = (Signal.new() :: any) :: Event<number>

local world = Sim.new(Content, true)
local wire = Wire.new(Content)
local clock = ServerClock.new()
local delay = DelayControl.new(SyncConfig.DELAY, SyncConfig.RESYNCS_PER_MINUTE, os.clock())
local plots: { [number]: Plot } = {}

-- The tick being shown, with a fraction for the way to the next.
local playhead: number? = nil
local startedAt = 0
-- When the server last sent something about a tick, on os.clock().
local heardAt = 0
local rangeCheckedAt = 0
local resyncs = 0

local function isMine(plot: Plot): boolean
	return plot.ownerUserId == localPlayer.UserId
end

-- How late the server's news of a tick is, in ticks.
local function noteAge(tick: number)
	heardAt = os.clock()
	local estimate = clock:estimate(workspace:GetServerTimeNow())
	if estimate and os.clock() >= startedAt + SETTLE_SECONDS then
		delay:observe(estimate - tick)
	end
end

-- Subscribing ----------------------------------------------------------------------------------------------------------

local function subscribe(plotIndex: number, plot: Plot)
	plot.leftAt = nil
	plot.askedAt = os.clock()
	plot.mirror = Mirror.new(world, plotIndex, {
		ticked = function(events)
			SimClient.ticked:Fire(plotIndex, events)
		end,
		loaded = function()
			SimClient.snapshotLoaded:Fire(plotIndex)
		end,
	})
	Net.Subscribe.fire({ plot = plotIndex })
end

-- Stops mirroring a plot.
local function drop(plotIndex: number, plot: Plot)
	local mirror = plot.mirror
	plot.mirror = nil
	if mirror and mirror.tick then
		plot.layout = world:layout(plotIndex)
		world:removePlot(plotIndex)
	end
end

local function unsubscribe(plotIndex: number, plot: Plot)
	Net.Unsubscribe.fire({ plot = plotIndex })
	drop(plotIndex, plot)
	SimClient.layoutChanged:Fire(plotIndex)
end

local function checkRange()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local now = os.clock()
	local position = camera.CFrame.Position
	for plotIndex, plot in plots do
		local mirror = plot.mirror
		local wanted = true
		if not isMine(plot) then
			local distance = PlotRange.distance(plotIndex, position, plot.unlockedFloors)
			wanted, plot.leftAt = PlotRange.wants(mirror ~= nil, distance, plot.leftAt, now)
		end
		if wanted and mirror == nil then
			subscribe(plotIndex, plot)
		elseif mirror and not wanted then
			unsubscribe(plotIndex, plot)
		end
	end
end

-- Asks for whatever snapshot a plot needs, unless one may be on its way.
local function askAgain(plotIndex: number, plot: Plot, mirror: Mirror.Mirror)
	local now = os.clock()
	if mirror.tick == nil then
		if now - plot.askedAt >= SNAPSHOT_SECONDS then
			plot.askedAt = now
			Net.Subscribe.fire({ plot = plotIndex })
		end
	elseif mirror.outOfStep and mirror.fresh == nil and now - plot.askedAt >= SyncConfig.RESYNC_SECONDS then
		plot.askedAt = now
		plot.resyncs += 1
		resyncs += 1
		delay:resynced(now)
		Net.RequestResync.fire({ plot = plotIndex })
	end
end

-- Frames ---------------------------------------------------------------------------------------------------------------

local function step(dt: number)
	local now = os.clock()
	if now - rangeCheckedAt >= RANGE_CHECK_SECONDS then
		rangeCheckedAt = now
		checkRange()
	end
	local estimate = clock:estimate(workspace:GetServerTimeNow())
	if estimate == nil then
		return
	end
	delay:update(now)
	local position = ServerClock.advance(playhead, estimate - delay.ticks, dt)
	playhead = position
	for plotIndex, plot in plots do
		local mirror = plot.mirror
		if mirror then
			mirror:advance(position // 1)
			askAgain(plotIndex, plot, mirror)
		end
	end
end

-- Messages from the server ----------------------------------------------------------------------------------------------

local function remove(plotIndex: number)
	local plot = plots[plotIndex]
	if plot then
		drop(plotIndex, plot)
		plots[plotIndex] = nil
		SimClient.plotRemoved:Fire(plotIndex)
	end
end

local function hearState(plotIndex: number, ownerUserId: number?, unlockedFloors: number, layout: buffer?)
	local known = plots[plotIndex]
	if known and known.ownerUserId ~= ownerUserId then
		remove(plotIndex)
	end
	if ownerUserId == nil then
		return
	end
	local plot = plots[plotIndex]
	if plot then
		-- A layout only comes once something is built, so a floor that opens has to count as a change by itself.
		local isDifferent = plot.unlockedFloors ~= unlockedFloors
		local isReset = unlockedFloors < plot.unlockedFloors
		plot.unlockedFloors = unlockedFloors
		if isReset then
			SimClient.plotReset:Fire(plotIndex)
		end
		if plot.mirror == nil and (layout or isDifferent) then
			if layout then
				plot.layout = wire:unpackLayout(layout)
			end
			SimClient.layoutChanged:Fire(plotIndex)
		end
		return
	end
	plots[plotIndex] = {
		ownerUserId = ownerUserId,
		unlockedFloors = unlockedFloors,
		layout = if layout then wire:unpackLayout(layout) else {},
		mirror = nil,
		askedAt = 0,
		resyncs = 0,
		leftAt = nil,
	}
	SimClient.plotAdded:Fire(plotIndex)
	checkRange()
end

local function hearSnapshot(plotIndex: number, tick: number, snapshot: buffer)
	local plot = plots[plotIndex]
	local mirror = plot and plot.mirror
	if mirror then
		mirror:hearSnapshot(tick, snapshot)
	elseif plot then
		-- Asked for when the plot was somebody else's, and not wanted now. The server has to know, because it doesn't
		-- send a plot's layout to anyone who is subscribed to it.
		Net.Unsubscribe.fire({ plot = plotIndex })
	end
end

local function hearCommands(plotIndex: number, tick: number, wired: { Wire.Command })
	noteAge(tick)
	local plot = plots[plotIndex]
	local mirror = plot and plot.mirror
	if mirror == nil then
		return
	end
	local commands = {}
	for _, command in wired do
		local unpacked = wire:unpack(command)
		if unpacked then
			table.insert(commands, unpacked)
		end
	end
	mirror:hearCommands(tick, commands)
end

-- For other modules -----------------------------------------------------------------------------------------------------

-- The simulation, to look at but not to change. Only has the plots that isSubscribed.
function SimClient.world(): Sim.World
	return world
end

-- Whether a plot's simulation is running here.
function SimClient.isSubscribed(plotIndex: number): boolean
	local plot = plots[plotIndex]
	return plot ~= nil and plot.mirror ~= nil and plot.mirror.tick ~= nil
end

-- The player's own plot, once they have one.
function SimClient.localPlot(): number?
	for plotIndex, plot in plots do
		if isMine(plot) then
			return plotIndex
		end
	end
	return nil
end

-- Who owns a plot and how deep it goes, or nil when it's free.
function SimClient.plotInfo(plotIndex: number): PlotInfo?
	return plots[plotIndex]
end

-- What is built on a plot. For a plot that isSubscribed, world() says more.
function SimClient.layout(plotIndex: number): { Types.LayoutBuilding }
	if SimClient.isSubscribed(plotIndex) then
		return world:layout(plotIndex)
	end
	local plot = plots[plotIndex]
	return if plot then plot.layout else {}
end

-- How far a plot is from the last tick to the next one, from 0 to 1. Draw things this far from where they were a tick
-- ago to where they are now. Defaults to the player's own plot.
function SimClient.renderAlpha(plotIndex: number?): number
	local index = plotIndex or SimClient.localPlot()
	local plot = index and plots[index]
	local mirror = plot and plot.mirror
	local tick = mirror and mirror.tick
	return if tick and playhead then math.clamp(playhead - tick, 0, 1) else 0
end

-- Whether a plot's simulation has run a tick of the server's, and is right about what happened.
function SimClient.hasRun(plotIndex: number, tick: number): boolean
	local plot = plots[plotIndex]
	local mirror = plot and plot.mirror
	return mirror ~= nil and mirror.tick ~= nil and mirror.tick >= tick and not mirror.outOfStep
end

-- How long ago the server last sent something. It sends its clock every second.
function SimClient.silence(): number
	return os.clock() - heardAt
end

-- For the debug overlay and tests.
function SimClient.stats(): {
	-- The tick the server is on, and the one being shown.
	serverTick: number?,
	tick: number?,
	delay: number,
	resyncs: number,
	plots: {
		[number]: {
			tick: number?,
			resyncs: number,
			matches: number,
			mismatches: number,
			lastCheck: { tick: number, server: number, mine: number }?,
		},
	},
}
	local list = {}
	for plotIndex, plot in plots do
		local mirror = plot.mirror
		if mirror then
			list[plotIndex] = {
				tick = mirror.tick,
				resyncs = plot.resyncs,
				matches = mirror.matches,
				mismatches = mirror.mismatches,
				lastCheck = mirror.lastCheck,
			}
		end
	end
	return {
		serverTick = clock:estimate(workspace:GetServerTimeNow()),
		tick = playhead,
		delay = delay.ticks,
		resyncs = resyncs,
		plots = list,
	}
end

-- Fetches a plot again, as if it had gone wrong.
function SimClient.resync(plotIndex: number)
	local plot = plots[plotIndex]
	local mirror = plot and plot.mirror
	if mirror then
		mirror.outOfStep = true
	end
end

function SimClient.init() end

-- Call once everything is listening to the signals above.
function SimClient.start()
	startedAt = os.clock()
	Net.Clock.on(function(message)
		clock:observe(message.tick, message.serverTime)
		noteAge(message.tick)
	end)
	Net.PlotState.on(function(message)
		hearState(message.plot, message.ownerUserId, message.unlockedFloors, message.layout)
	end)
	Net.PlotSnapshot.on(function(message)
		hearSnapshot(message.plot, message.tick, message.snapshot)
	end)
	Net.PlotCommands.on(function(message)
		hearCommands(message.plot, message.tick, message.commands :: any)
	end)
	Net.TickLuck.on(function(message)
		-- Nothing is late yet when this is, so it has no say in the delay: a craft takes a while, and waits for it.
		heardAt = os.clock()
		for _, plot in plots do
			if plot.mirror then
				plot.mirror:hearLuck(message.tick, message.luck)
			end
		end
	end)
	Net.PlotHash.on(function(message)
		noteAge(message.tick)
		local plot = plots[message.plot]
		if plot and plot.mirror then
			plot.mirror:hearHash(message.tick, message.hash)
		end
	end)
	RunService.Heartbeat:Connect(FrameProbe.wrap("sim.SimClient", step))
end

return SimClient
