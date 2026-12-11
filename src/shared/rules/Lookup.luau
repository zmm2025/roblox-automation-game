--!strict
-- The content lists, by id.

local Content = require("../content/Content")
local Types = require("../sim/Types")

local function byId<T>(list: { T }): { [string]: T }
	local index: { [string]: T } = {}
	for _, entry in list do
		index[(entry :: any).id] = entry
	end
	return index
end

local Lookup = {
	items = byId(Content.items :: { Types.ItemDef }),
	variants = byId(Content.variants :: { Types.VariantDef }),
	buildings = byId(Content.buildings :: { Types.BuildingDef }),
	recipes = byId(Content.recipes :: { Types.RecipeDef }),
}

-- The plain variant's id.
Lookup.PLAIN = Content.variants[1].id

return Lookup
