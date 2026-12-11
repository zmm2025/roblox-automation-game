--!strict
-- Points at something new for a while: a button, or a building on the hotbar.

local Spotlight = {}

local SECONDS = 7

local anchor: string? = nil
local part: string? = nil
local endsAt = 0

-- Points at a part of the HUD: one of ui/Anchors.
function Spotlight.show(name: string)
	anchor, part, endsAt = name, nil, os.clock() + SECONDS
end

-- Points at a building on the hotbar, or at the button that gets there.
function Spotlight.showPart(id: string)
	if part ~= nil and os.clock() < endsAt then
		-- The first of several.
		return
	end
	anchor, part, endsAt = nil, id, os.clock() + SECONDS
end

function Spotlight.stop()
	anchor, part = nil, nil
end

-- What is being pointed at: a part of the HUD, or else a building.
function Spotlight.current(): (string?, string?)
	if os.clock() > endsAt then
		Spotlight.stop()
	end
	return anchor, part
end

return Spotlight
