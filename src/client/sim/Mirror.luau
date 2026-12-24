--!strict
-- The local copy of one plot. Starts from a snapshot and then runs the same commands as the server on the same ticks.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sim = require(ReplicatedStorage.Shared.sim.Sim)
local SyncConfig = require(ReplicatedStorage.Shared.net.SyncConfig)
local Types = require(ReplicatedStorage.Shared.sim.Types)

local STEPS = SyncConfig.STEPS
-- Further behind than this many ticks is far behind.
local FAR = 6
-- How many ticks to remember that commands ran on. A hash that matches says the same of every tick before it, and there
-- is one for each half of these.
local KEEP_TICKS = 2 * SyncConfig.HASH_TICKS

local Mirror = {}
Mirror.__index = Mirror

export type Listener = {
	-- A tick has run. The events are what happened on it.
	ticked: (events: { Types.Event }) -> (),
	-- The whole plot was replaced by a snapshot.
	loaded: () -> (),
}

export type Mirror = typeof(setmetatable(
	{} :: {
		plotIndex: number,
		world: Sim.World,
		listener: Listener,
		-- The last tick to run, or nil before the first snapshot.
		tick: number?,
		-- The tick that its last snapshot was of.
		loadedAt: number,
		-- Everything the server did up to this tick is in here: a snapshot brought it, or a hash matched. And the ticks
		-- since then that ran with their commands.
		rightAt: number,
		ran: { [number]: boolean },
		-- What to run on ticks to come, and what the server's hashes were.
		commands: { [number]: { Types.Command } },
		hashes: { [number]: number },
		-- What the server rolled with on ticks to come.
		lucks: { [number]: number },
		-- The latest tick that commands, luck or a snapshot came for. They come in order.
		heard: number,
		-- The tick after which it was last found to need the next one's luck.
		waitsAfter: number?,
		-- A snapshot to switch to when its tick comes.
		fresh: { tick: number, data: buffer }?,
		-- Just loaded, so it may run many ticks at once.
		fastForward: boolean,
		-- Known to differ from the server's, so it needs a snapshot.
		outOfStep: boolean,
		matches: number,
		mismatches: number,
		lastCheck: { tick: number, server: number, mine: number }?,
	},
	Mirror
))

function Mirror.new(world: Sim.World, plotIndex: number, listener: Listener): Mirror
	return setmetatable({
		plotIndex = plotIndex,
		world = world,
		listener = listener,
		tick = nil :: number?,
		loadedAt = 0,
		rightAt = 0,
		ran = {},
		commands = {},
		hashes = {},
		lucks = {},
		heard = 0,
		waitsAfter = nil :: number?,
		fresh = nil :: any,
		fastForward = false,
		outOfStep = false,
		matches = 0,
		mismatches = 0,
		lastCheck = nil :: any,
	}, Mirror)
end

local function forget(list: { [number]: any }, upTo: number)
	for tick in list do
		if tick <= upTo then
			list[tick] = nil
		end
	end
end

local function load(self: Mirror, tick: number, data: buffer)
	self.world:restore(self.plotIndex, data)
	self.tick = tick
	self.loadedAt = tick
	self.rightAt = tick
	table.clear(self.ran)
	self.waitsAfter = nil
	self.fresh = nil
	self.fastForward = true
	self.outOfStep = false
	forget(self.commands, tick)
	forget(self.hashes, tick)
	forget(self.lucks, tick)
	self.listener.loaded()
end

local function check(self: Mirror, tick: number, hash: number)
	if self.world:firstOpen(self.plotIndex) then
		-- Whatever was rolled is in the server's hash, and isn't known here yet.
		return
	end
	local mine = self.world:hash(self.plotIndex)
	self.lastCheck = { tick = tick, server = hash, mine = mine }
	if mine == hash then
		self.matches += 1
		self.rightAt = tick
		forget(self.ran, tick)
	elseif not self.outOfStep then
		self.mismatches += 1
		self.outOfStep = true
	end
end

-- Takes the plot's state at the end of a tick.
function Mirror.hearSnapshot(self: Mirror, tick: number, data: buffer)
	-- The luck of every tick before it was sent first.
	self.heard = math.max(self.heard, tick)
	local ahead = tick - (self.tick or tick)
	-- Further on than any delay, and this copy has fallen behind.
	if ahead <= 0 or ahead > SyncConfig.DELAY.slowest then
		load(self, tick, data)
	else
		-- What is on screen will get there in a moment, and switching then doesn't show.
		self.fresh = { tick = tick, data = data }
	end
end

-- Takes the commands for a tick.
function Mirror.hearCommands(self: Mirror, tick: number, commands: { Types.Command })
	self.heard = math.max(self.heard, tick)
	if self.tick == nil then
		-- They are from before this plot was subscribed to: the snapshot has them.
		return
	elseif tick <= self.tick then
		-- Too late to run them.
		self.outOfStep = true
	else
		self.commands[tick] = commands
	end
end

-- Takes what the server rolled with on a tick. It may come after the tick was run here, as long as nothing that was
-- rolled has been made yet.
function Mirror.hearLuck(self: Mirror, tick: number, luck: number)
	self.heard = math.max(self.heard, tick)
	if self.tick == nil then
		return
	elseif tick > self.tick then
		self.lucks[tick] = luck
	else
		-- The plot counts its own ticks.
		self.world:settle(self.plotIndex, self.world:tick(self.plotIndex) - (self.tick - tick), luck)
	end
end

-- Takes the server's hash at the end of a tick.
function Mirror.hearHash(self: Mirror, tick: number, hash: number)
	if self.tick == nil or tick < self.tick then
		return
	elseif tick == self.tick then
		check(self, tick, hash)
	else
		self.hashes[tick] = hash
	end
end

local function runTick(self: Mirror, tick: number)
	local world, plotIndex = self.world, self.plotIndex
	local commands = self.commands[tick]
	if commands then
		self.commands[tick] = nil
		for _, command in commands do
			world:apply(plotIndex, command)
		end
		self.ran[tick] = true
		forget(self.ran, tick - KEEP_TICKS)
	end
	world:stepPlot(plotIndex, self.lucks[tick])
	self.lucks[tick] = nil
	self.tick = tick
	if world:hasGuessed(plotIndex) then
		self.outOfStep = true
	end
	local hash = self.hashes[tick]
	self.hashes[tick] = nil
	local fresh = self.fresh
	local isSwitching = fresh ~= nil and tick >= fresh.tick
	if hash and not isSwitching then
		check(self, tick, hash)
	end
	self.listener.ticked(world:drainStats(plotIndex).events)
	if fresh and isSwitching then
		-- The copy that goes now was never told what the snapshot brings, so the hash is for the one that replaces it.
		load(self, fresh.tick, fresh.data)
		if hash and fresh.tick == tick then
			check(self, tick, hash)
		end
	end
end

-- Whether the next tick has to wait for luck that is late: that of an earlier one, or its own. A plot that stands still
-- for a moment shows less than one that is fetched again.
local function isWaiting(self: Mirror, tick: number, target: number): boolean
	local world, plotIndex = self.world, self.plotIndex
	if self.outOfStep or target - tick > SyncConfig.LUCK_TICKS then
		return false
	elseif world:needsLuck(plotIndex) then
		local open = tick - (world:tick(plotIndex) - (world:firstOpen(plotIndex) :: number))
		-- Otherwise the server has gone past that tick without a word of it: it rolled nothing then, so this copy is wrong.
		return self.heard <= open
	end
	if self.heard > tick then
		-- Its luck is here if anything was rolled on it, or it has commands, which may have stopped that.
		return false
	elseif self.waitsAfter ~= tick and world:needsNextLuck(plotIndex) then
		-- Found out once, and not on every frame that it waits.
		self.waitsAfter = tick
	end
	return self.waitsAfter == tick
end

-- Whether this copy has what the server did on a tick. It may have run the tick before its commands came, and then it
-- doesn't until a snapshot brings it. Nor does it while the tick waits for luck: it runs, commands and all, only then.
function Mirror.hasRun(self: Mirror, tick: number): boolean
	return self.tick ~= nil and not self.outOfStep and (tick <= self.rightAt or self.ran[tick] == true)
end

-- Runs towards a tick, for one frame.
function Mirror.advance(self: Mirror, target: number)
	local tick = self.tick
	if tick == nil then
		return
	end
	local due = target - tick
	-- Unless it was only loaded that far ahead, and waits: with a long delay a snapshot is much newer than what is played.
	if due <= -SyncConfig.AHEAD_TICKS and tick > self.loadedAt then
		self.outOfStep = true
	end
	local most = STEPS.normal
	if self.fastForward then
		most = STEPS.fastForward
	elseif due > FAR then
		most = STEPS.catchUp
	end
	for _ = 1, math.min(due, most) do
		if isWaiting(self, tick, target) then
			break
		end
		tick += 1
		runTick(self, tick)
	end
	if due <= most then
		self.fastForward = false
	end
	if due > SyncConfig.LOST_TICKS then
		self.outOfStep = true
	end
end

return Mirror
