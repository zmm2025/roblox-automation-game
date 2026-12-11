--!strict

local Types = require("../sim/Types")

-- The plain variant first, then by rising multiplier: an item made from several inputs takes the highest one.
local Variants: { Types.VariantDef } = {
	{ id = "none", multiplier = 1 },
	{ id = "shiny", multiplier = 10, meanSeconds = 90 },
	{ id = "golden", multiplier = 50, meanSeconds = 10 * 60 },
	{ id = "prismatic", multiplier = 500, meanSeconds = 100 * 60 },
	{ id = "voidheart", multiplier = 5_000, meanSeconds = 17 * 60 * 60 },
}

return Variants
