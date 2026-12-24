--!strict
-- A plot's commands that wait for the next tick, and the order they go in. Clears go ahead of everything else. The
-- simulation needs the plot's links to find a run of belts, and they are always up to date as a tick begins, but have to
-- be worked out again for a clear that comes after a layout change. With clears first, a tick works them out once at
-- most, however the requests mix the two.
--
-- So a clear empties the run as it was when the tick began, which is what the player saw. Nothing else depends on where a
-- clear comes: it changes only items, and no command asks about those.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.sim.Types)
local Wire = require(ReplicatedStorage.Shared.net.Wire)

type Commands = { Types.Command }
type Wired = { Wire.Command }

local Waiting = {}
Waiting.__index = Waiting

-- Two lists of each, as putting a clear in front of a long list would move all of it along. `wired` ones are the same
-- commands as clients get them.
export type Waiting = typeof(setmetatable(
	{} :: {
		clears: Commands,
		wiredClears: Wired,
		others: Commands,
		wiredOthers: Wired,
	},
	Waiting
))

function Waiting.new(): Waiting
	return setmetatable({ clears = {}, wiredClears = {}, others = {}, wiredOthers = {} }, Waiting) :: any
end

function Waiting.add(self: Waiting, command: Types.Command, wired: Wire.Command)
	local isClear = command.kind == "ClearBelt"
	table.insert(if isClear then self.clears else self.others, command)
	table.insert(if isClear then self.wiredClears else self.wiredOthers, wired)
end

function Waiting.count(self: Waiting): number
	return #self.clears + #self.others
end

-- The commands in the order they run, and the same ones as clients get them.
function Waiting.list(self: Waiting): (Commands, Wired)
	local commands, wired = table.clone(self.clears), table.clone(self.wiredClears)
	table.move(self.others, 1, #self.others, #commands + 1, commands)
	table.move(self.wiredOthers, 1, #self.wiredOthers, #wired + 1, wired)
	return commands, wired
end

return Waiting
