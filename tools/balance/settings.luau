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

	-- For the report.
	sampleSeconds = 5,
	incomeSeconds = 30,
	-- Waits shorter than this aren't listed.
	waitSeconds = 20,
	-- Gives up after this long.
	limitSeconds = 3 * 60 * 60,
}

return Settings
