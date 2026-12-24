--!strict
-- How the simulated player behaves. Times are in seconds and distances in studs.
--
-- The times for each action come from recorded playthroughs of the opening, in which placing a building, drawing a
-- belt or buying in the Shop took a real player several seconds each, not one. With them, the active persona reaches
-- layer 2 of that version's content within 20% of the real scripted runs, which got there in 7:22 to 8:11. The casual
-- persona is a new player who doesn't know the game yet, and the pacing check holds it to its own targets.

local Content = require("../../src/shared/content/Content")

export type Persona = {
	about: string,
	-- Mines by hand after the first drill is running.
	mines: boolean,
	-- Raises buildings a Level whenever it pays. A player who doesn't still raises what a quest asks for, and raises
	-- Levels when nothing else is left to buy.
	upgrades: boolean,
	-- Multiplies every time below.
	slowness: number,
	-- Builds no more than one forge for this many drills on a floor, until a goal has taken longer than that.
	drillsPerForge: number?,
	stalledSeconds: number?,
	-- Doesn't keep at it: mines for a while and then not for a while, and after buying a number of things, buys nothing
	-- for a while.
	habit: { mineSeconds: number, restSeconds: number, spree: number, breakSeconds: number }?,
	-- The share of Hyper Veins it goes and hits. The rest run out.
	veinShare: number,
	-- The share of Rush Quests it pushes for, by mining what one asks for when that is an ore. 0 for none at all: a
	-- player who never looks at one. Any that the factory finishes by itself pay out all the same.
	rushShare: number,
	-- The share of events whose meteors it goes to mine, and whether it goes up to the Top Level for the Giant Geode.
	strikeShare: number,
	geode: boolean,
	-- Is about for the server's events at all, and so gets Gold Rush's luck and Overdrive's speed.
	events: boolean,
	-- After a Recore, finishes building a floor again before anything else when the quest's line needs it. Nothing in the
	-- game says to, so only a player who knows the game does.
	finishesFloors: boolean,
	-- How long after a Core Quest's target is met the player claims it, and after a layer is ready they break through,
	-- when busy with something else. Not multiplied by `slowness`: this is noticing the card. A player looking for what
	-- to do next presses it straight away (`pressSeconds`).
	claimSeconds: number,
}

local personas: { [string]: Persona } = {
	active = {
		about = "Builds, and mines by hand while saving up. Goes for Hyper Veins, Rush Quests and events",
		mines = true,
		upgrades = true,
		slowness = 1,
		veinShare = 1,
		rushShare = 1,
		strikeShare = 1,
		geode = true,
		events = true,
		finishesFloors = true,
		claimSeconds = 3,
	},
	casual = {
		about = "Plays like a typical new player: slower, with too few Forges, and not always buying or mining",
		mines = true,
		upgrades = true,
		slowness = 1.4,
		drillsPerForge = 2.5,
		stalledSeconds = 75,
		habit = { mineSeconds = 20, restSeconds = 30, spree = 4, breakSeconds = 20 },
		veinShare = 0.5,
		rushShare = 0.5,
		strikeShare = 0.5,
		-- Doesn't leave the factory for it.
		geode = false,
		events = true,
		finishesFloors = false,
		-- Is often looking at the factory rather than the card.
		claimSeconds = 6,
	},
	idle = {
		about = "Never mines by hand and builds new lines. Raises a building's Level only when nothing else is left to buy or a quest asks, and has nothing to do with Hyper Veins, Rush Quests or events",
		mines = false,
		upgrades = false,
		slowness = 1,
		veinShare = 0,
		rushShare = 0,
		strikeShare = 0,
		geode = false,
		events = false,
		finishesFloors = false,
		-- Watches the card while it waits.
		claimSeconds = 3,
	},
}

local Settings = {
	personas = personas,

	-- Roblox's default walking speed, a second.
	walkSpeed = 16,
	-- The pickaxe's own cooldown, as the player holds the button down, and a little for the frames in between.
	swingSeconds = Content.handTools.pickaxe.cooldownSeconds + 0.05,
	-- Turning to face somewhere else, before setting off to mine or to sell.
	turnSeconds = 1,
	-- Opening build mode, or closing it.
	buildModeSeconds = 1,
	-- Choosing a building, aiming it and placing it.
	placeSeconds = 4,
	-- Finding a building to upgrade, or clearing what is in the way.
	tierSeconds = 3,
	clearSeconds = 1,
	-- Deciding what to put where, before a step that places something.
	decideSeconds = 5,
	-- Opening the Shop and buying something there, and each more level bought before closing it. The button stays under
	-- the pointer, so that is one more press.
	shopSeconds = 4,
	shopAgainSeconds = 0.5,
	-- Drawing a line of belts: the same to start it, and then this much more for each cell.
	dragSeconds = 6,
	dragCellSeconds = 0.25,
	-- Reading what a quest just unlocked. Also getting one's bearings when the game starts.
	readSeconds = 5,
	-- Pressing a Core Quest's Claim or Break through button, once seen.
	pressSeconds = 1,
	-- How long the player takes to claim a Core Quest when the guide points at the Claim button, at most, and for how many
	-- of layer 1's first quests it does. The guide no longer points at a Claim: the card says it. The persona's own
	-- `claimSeconds` is for every claim.
	pointedClaimSeconds = 3,
	pointedClaims = 0,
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
	-- A goal of ore that the pickaxe can fill within this long is mined at once, before building anything more: a few
	-- swings with what the player has by then.
	handGoalSeconds = 10,
	-- The player looks for something to do this often.
	thinkSeconds = 0.5,
	-- Mining for cash has to save more waiting than this to be worth it.
	mineSavesSeconds = 2,
	-- The player buys an upgrade before the next building if it pays for itself within this.
	paybackSeconds = 180,
	-- About how much of the time is spent mining, for how soon Pickaxe Power pays for itself.
	miningShare = 0.4,
	-- An upgrade that earns nothing is treated as if its payback were this many times as long as it takes to afford, or
	-- the second one for a bigger backpack that isn't needed yet.
	comfortFactor = 3,
	needlessFactor = 12,
	-- While saving up, the player still buys what costs less than this much income.
	bargainSeconds = 6,
	-- Building again after a Recore, what costs less than this much income comes first.
	cheapSeconds = 20,
	-- How much further along than the others the deepest floor may get, as a share of each floor, while building again.
	rebuildLead = 0.3,
	-- Even a player who doesn't mine does, when a quest gets nowhere for this long.
	stuckSeconds = 30,
	-- A backpack with room for fewer hits than this is too small.
	bagHits = 10,
	-- Up the lifts to the Top Level and across to the Giant Geode, and the same back.
	rimTripSeconds = 25,

	-- For the report.
	-- How much of the opening is looked at closely: see `opening` in the report.
	openingSeconds = 15 * 60,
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
