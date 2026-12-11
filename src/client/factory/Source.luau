--!strict
-- Where the factory renderer gets its factories from: the parts of SimClient that it uses.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sim = require(ReplicatedStorage.Shared.sim.Sim)
local Types = require(ReplicatedStorage.Shared.sim.Types)

export type Event<T...> = {
	Connect: (self: any, handler: (T...) -> ()) -> { Disconnect: (self: any) -> () },
}

-- A plot's number in the world is its plot index, 1 to 6.
export type Source = {
	-- Has the plots that isSubscribed, and may be a different world from one call to the next.
	world: () -> Sim.World,
	-- Whether a plot is being simulated. If not, only what is built there is known.
	isSubscribed: (plotIndex: number) -> boolean,
	layout: (plotIndex: number) -> { Types.LayoutBuilding },
	-- nil when nobody owns the plot.
	plotInfo: (plotIndex: number) -> { unlockedFloors: number }?,
	-- How far a plot is from the last tick to the next one, from 0 to 1.
	renderAlpha: (plotIndex: number?) -> number,

	-- A plot got an owner, or lost them.
	plotAdded: Event<number>,
	plotRemoved: Event<number>,
	-- Everything on a subscribed plot may be different. Its items have new uids.
	snapshotLoaded: Event<number>,
	-- A subscribed plot ran a tick.
	ticked: Event<number, { Types.Event }>,
	-- What is built on a plot that isn't subscribed changed.
	layoutChanged: Event<number>,
}

return nil
