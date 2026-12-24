--!strict
-- How a step that needs a part in hand says to pick it: which line of Strings.tutorial goes round the step's own words,
-- the action whose key the line shows, and the button to point at. No Roblox APIs, so the tests run it under Lune.
--   Pick.how("lift", { "drill", "belt" }, true, "mouse")
--     --> { line = "pick_step_more", action = "Slot3", anchor = "slot3" }

local Pick = {}

export type How = {
	line: string,
	action: string,
	-- One of ui/Anchors.
	anchor: string?,
}

-- `slots` is what the Build bar holds, slot by slot. The button after the last slot is More, which has everything else.
function Pick.how(part: string, slots: { string }, isBuilding: boolean, mode: string): How
	local index = table.find(slots, part)
	-- Until the bar has loaded, there is only the Build button.
	local slot = index or (if #slots > 0 then #slots + 1 else nil)
	if mode == "gamepad" then
		-- It has no key for each slot: one steps along the bar, and another goes to More.
		local inBuild = if index then "NextSlot" else "OpenMenu"
		return {
			line = if isBuilding then "pick_step_building" else "pick_step",
			action = if isBuilding and slot then inBuild else "ToggleBuild",
			anchor = if isBuilding and slot then `slot{slot}` else "build",
		}
	end
	return {
		line = if not isBuilding or slot == nil
			then "pick_step"
			elseif index then "pick_step_building"
			else "pick_step_more",
		-- Pressing the key gets it in hand, or opens More, at once, in build mode or not.
		action = if slot then `Slot{slot}` else "ToggleBuild",
		-- With a keyboard the words say which key, so nothing points at the Build button, which would be another key.
		anchor = if isBuilding and slot then `slot{slot}` elseif mode == "mouse" then nil else "build",
	}
end

return Pick
