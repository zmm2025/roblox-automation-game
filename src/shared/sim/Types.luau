--!strict
-- Types shared by the simulation, the content tables and their callers.

-- Content ---------------------------------------------------------------------------------------------------------

export type ItemDef = {
	id: string,
	layer: number,
	-- "fuel" is for burning, though it sells too.
	kind: "ore" | "part" | "product" | "fuel" | "geode" | "gem",
	-- Cash for one plain item.
	value: number,
	rarity: string?,
	tags: { string }?,
}

export type VariantDef = {
	id: string,
	multiplier: number,
	-- Mean time between two of these on one plot, before luck. The plain variant has none.
	meanSeconds: number?,
}

export type BuildingKind =
	"belt"
	| "splitter"
	| "sorter"
	| "bridge"
	| "lift"
	| "drill"
	| "seller"
	| "machine"
	| "generator"
	| "tube_in"
	| "tube_out"

export type TierDef = {
	-- Belts and other lanes: units per tick. Machines: multiplies the work done per tick.
	speed: number?,
	-- Drills: ticks per item.
	period: number?,
	-- Generators: what one adds to the plot's speed while it has fuel.
	boostPermille: number?,
}

export type BuildingDef = {
	id: string,
	kind: BuildingKind,
	-- Footprint at rot 0, where the front faces north. Drills and machines send items out along their whole front edge.
	width: number,
	depth: number,
	tiers: { TierDef },

	-- Not used by the simulation.
	-- The building whose tier unlocks also cover this one.
	tiersWith: string?,
	-- One price, or a price per layer that grows with each one owned on that layer.
	cost: number?,
	costByLayer: { number }?,
	-- A placeholder for a later layer.
	outline: boolean?,
}

export type RecipeDef = {
	id: string,
	machine: string,
	inputs: { { item: string, count: number } },
	-- Either fixed outputs, or a table that one output is picked from.
	outputs: { { item: string, count: number } }?,
	weighted: { { item: string, weight: number } }?,
	ticks: number,
	-- Off until the plot unlocks it. Once it is on, machines prefer it to their other recipes.
	boosted: boolean?,
}

-- A cell rectangle.
export type Rect = { x: number, z: number, width: number, depth: number }

export type NodeDef = {
	x: number,
	z: number,
	item: string,
	-- What a drill here makes instead, over and over. A mixed vein.
	cycle: { string }?,
	-- Drills here take half as long.
	rich: boolean?,
}

export type FloorDef = {
	nodes: { NodeDef },
	blocked: { Rect },
}

export type Content = {
	items: { ItemDef },
	-- The plain variant first, then by rising multiplier.
	variants: { VariantDef },
	buildings: { BuildingDef },
	recipes: { RecipeDef },
	floors: { FloorDef },
	-- The cells the Core covers on every floor.
	core: Rect,
	-- Width and depth of every ore node.
	nodeSize: number,
	-- The most that power can add to a plot's speed.
	powerBoostMaxPermille: number,
	-- What generators burn: item id to burn time in ticks.
	fuels: { [string]: number },
}

-- Commands --------------------------------------------------------------------------------------------------------

-- One building as saved. `filter` is a sorter's item id, or "any_variant". It overrides `config`.
export type LayoutBuilding = {
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	tier: number?,
	config: number?,
	filter: string?,
	-- A drill, machine or generator that is paused.
	paused: boolean?,
}

export type Command =
	{
		kind: "Place",
		typeId: string,
		floor: number,
		x: number,
		z: number,
		rot: number,
		tier: number?,
		config: number?,
		filter: string?,
		paused: boolean?,
	}
	| { kind: "Remove", id: number }
	| { kind: "Move", id: number, floor: number, x: number, z: number, rot: number }
	| { kind: "SetTier", id: number, tier: number }
	| { kind: "Configure", id: number, config: number?, filter: string? }
	| { kind: "UnlockFloor", floor: number }
	| { kind: "UnlockRecipe", recipeId: string }
	| { kind: "SetSpeed", permille: number }
	| { kind: "Boost", buildingIds: { number }, permille: number, untilTick: number }
	| { kind: "SetNextVariant", drillId: number, variant: string }
	| { kind: "ClearItems" }
	-- Empties a belt of its items: with `whole`, every belt joined to it in one run (see Model.run).
	| { kind: "ClearBelt", id: number, whole: boolean }
	-- A paused drill, machine or generator takes nothing in and starts nothing new.
	| { kind: "Pause", id: number, paused: boolean }
	| { kind: "LoadLayout", buildings: { LayoutBuilding } }

-- Results ---------------------------------------------------------------------------------------------------------

export type Event =
	{ kind: "Sold", seller: number, item: string, variant: string, value: number }
	| { kind: "Placed", id: number }
	| { kind: "Changed", id: number }
	| { kind: "Removed", id: number }
	| { kind: "Rejected", command: Command, reason: string }

export type Counts = { [string]: { [string]: number } }

-- Everything counted since the last drain. Counts are by item id, then variant id.
export type Stats = {
	soldCount: Counts,
	soldValue: number,
	produced: Counts,
	events: { Event },
}

export type Rate = {
	cashPerTick: number,
	soldPerTick: { [string]: number },
}

-- What a drill, machine or generator is doing. A machine or generator is `WrongItem` while it is idle and something it
-- has no use for is waiting to get in.
-- `Paused` is one the player paused, though it may still be finishing what it started.
export type Status = "None" | "Working" | "IdleNoInput" | "BlockedOutput" | "WrongItem" | "Paused"

-- A placed building. Read only.
export type BuildingInfo = {
	id: number,
	typeId: string,
	floor: number,
	x: number,
	z: number,
	rot: number,
	tier: number,
	config: number,
	paused: boolean,
}

-- Something waiting at the end of a belt or the like, by the building's id, that the machine there won't take. `full` when
-- the machine has a use for it, but has all that it holds of it and lacks something else. `behind` is where most of what
-- would come after it lies, by a building's id, when that is on another run of belts further back.
export type Jam = { id: number, item: string, full: boolean, behind: number? }

-- A track that items move along. Read only. The same track is always the same table, and its fields never change, so
-- it can be used as a key to cache its path.
export type LaneRef = {
	buildingId: number,
	typeId: string,
	-- 1, or 2 for the crossing lane of a bridge.
	slot: number,
	floor: number,
	x: number,
	z: number,
	-- The way items leave.
	dir: number,
	-- The floor items leave on. Only differs from `floor` for a lift.
	exitFloor: number,
	-- A Tube Launcher's is longer than its cell. Items past Grid.CELL_UNITS are inside the tube.
	length: number,
}

return nil
