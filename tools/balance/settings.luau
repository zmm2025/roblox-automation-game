--!strict
-- How the simulated player behaves. Times are in seconds and distances in studs.

local Content = require("../../src/shared/content/Content")

export type Persona = {
	about: string,
	-- Mines by hand after the first drill is running.
	mines: boolean,
	-- Multiplies every time below.
	slowness: number,
}

local personas: { [string]: Persona } = {
	active = { about = "Builds, and mines by hand while saving up", mines = true, slowness = 1 },
	idle = { about = "Builds, and waits while saving up", mines = false, slowness = 1 },
	slow = { about = "Like active, but takes twice as long over everything", mines = true, slowness = 2 },
}

local Settings = {
	personas = personas,

	-- Roblox's default walking speed, a second.
	walkSpeed = 16,
	-- The pickaxe's own cooldown: the player holds the button down.
	swingSeconds = Content.handTools.pickaxe.cooldownSeconds,
	-- Choosing a building, aiming it and placing it. Also for an upgrade, or for clearing what is in the way.
	placeSeconds = 1.5,
	-- Drawing a line of belts: the same to start it, and then this much more for each cell.
	dragSeconds = 1.5,
	dragCellSeconds = 0.15,
	-- Reading what a quest just unlocked. Also getting one's bearings when the game starts.
	readSeconds = 4,
	-- The ride down to a new layer, from game-design.md.
	breakthroughSeconds = 3,
	-- The lift between floors is instant, so this is for stepping onto the pad and looking round.
	liftSeconds = 1,
	-- How far away something can be placed: about as far as the build camera sees well.
	buildReach = 32,
	-- How far from a node's edge the player stands to hit it. The server allows 10.
	mineReach = 4,
	-- How far inside the selling range the player walks to sell.
	sellMargin = 1,
	-- The player looks for something to do this often.
	thinkSeconds = 0.5,
	-- Mining for cash has to save more waiting than this to be worth it.
	mineSavesSeconds = 2,
	-- The player buys an upgrade before the next building if it pays for itself within this.
	paybackSeconds = 60,
	-- About how much of the time is spent mining, for how soon Pickaxe Power pays for itself.
	miningShare = 0.4,
	-- An upgrade that earns nothing is treated as if its payback were this many times as long as it takes to afford, or
	-- the second one for a bigger backpack that isn't needed yet.
	comfortFactor = 3,
	needlessFactor = 12,
	-- Building again after a Recore, what costs less than this much income comes first.
	cheapSeconds = 20,
	-- Even a player who doesn't mine does, when a quest gets nowhere for this long.
	stuckSeconds = 30,
	-- A backpack with room for fewer hits than this is too small.
	bagHits = 10,

	-- For the report.
	sampleSeconds = 5,
	incomeSeconds = 30,
	-- What a purchase's choices were, within this long at the income then.
	soonSeconds = 60,
	-- Waits shorter than this aren't listed.
	waitSeconds = 20,
	-- Gives up after this long.
	limitSeconds = 5 * 60 * 60,
}

return Settings
