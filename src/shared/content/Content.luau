--!strict
-- All of the game's content. This is what Sim.new takes.

local Buildings = require("./Buildings")
local Events = require("./Events")
local Floors = require("./Floors")
local HandTools = require("./HandTools")
local Items = require("./Items")
local Quests = require("./Quests")
local Recipes = require("./Recipes")
local Tuning = require("./Tuning")
local Types = require("../sim/Types")
local Upgrades = require("./Upgrades")
local Validate = require("./Validate")
local Variants = require("./Variants")

local CORE: Types.Rect = { x = 10, z = 22, width = 4, depth = 2 }

local Content = {
	-- For the simulation.
	items = Items,
	variants = Variants,
	buildings = Buildings,
	recipes = Recipes,
	floors = Floors,
	core = CORE,
	nodeSize = 2,
	powerBoostMaxPermille = Tuning.powerBoostMaxPermille,
	fuels = Tuning.fuels,

	-- For the rest of the game.
	quests = Quests,
	upgrades = Upgrades,
	handTools = HandTools,
	events = Events,
	tuning = Tuning,

	-- Returns what is wrong with some content, as readable messages. Quests are only checked when given.
	validate = Validate,
}

return Content
