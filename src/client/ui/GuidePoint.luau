--!strict
-- The button on the HUD that the guide points at now, if it points at one. Its glow and arrow go there (hud/GuideView),
-- and so does a gamepad's selection first (input/Focus), so that the two never part.

local Anchors = require("./Anchors")
local Store = require("../state/Store")
local Travel = require(script.Parent.Parent.play.Travel)

local GuidePoint = {}

-- Its name in Anchors. Read inside a Vide effect or property, it follows the guide, but not a walk off the player's own
-- mine.
function GuidePoint.name(): string?
	local name = Store.guideAnchor()
	if name == nil or Store.cinematic() ~= nil or Store.reveal() ~= nil then
		return nil
	end
	if string.match(name, "^floor%d+$") and Anchors.get("layers") then
		-- On a phone the layers are behind one button. Away from their own mine the way back is Home, on the event chip.
		if Travel.isAway() then
			return nil
		end
		return if Store.layersOpen() then name else "layers"
	end
	return name
end

function GuidePoint.button(): GuiObject?
	local name = GuidePoint.name()
	return if name then Anchors.get(name) else nil
end

return GuidePoint
