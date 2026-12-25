--!strict
-- How a step that needs a part in hand says to pick it: which line of Strings.tutorial goes round the step's own words,
-- the action whose key the line shows, and the button to point at. And the same for a step about a building that is
-- there already. No Roblox APIs, so the tests run it under Lune.
--   Pick.how("lift", { "drill", "belt" }, true, "mouse")
--     --> { line = "pick_step_more", action = "Slot3", anchor = "slot3" }

local Pick = {}

export type How = {
	line: string,
	action: string?,
	-- One of ui/Anchors.
	anchor: string?,
}

-- What the player has in hand.
export type Hand = {
	mode: string,
	isBuilding: boolean,
	-- The tool that is on: "place" for none.
	tool: string,
	part: string?,
	-- What is being moved.
	carry: string?,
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

-- How to put down the part in hand, for any step that asks for one: by the button that places it, after the step's own
-- words. A Belt is laid by dragging.
function Pick.place(part: string): How
	return { line = if part == "belt" then "place_step_belt" else "place_step", action = "Place", anchor = nil }
end

-- How to press a button on the HUD that has no button of its own on a gamepad, such as a layer's: Select puts the
-- selection on it, as the guide points there (input/Focus), and then it is A.
function Pick.press(anchor: string): How
	return { line = "press_step", action = "OpenMenu", anchor = anchor }
end

-- How to go to a layer, by its button. By touch and on a phone the layers aren't there in build mode, so first it is
-- Done that closes it, which on a touch screen is on the Build button.
function Pick.layer(anchor: string, hand: Hand, isCompact: boolean): How
	if hand.isBuilding and (isCompact or hand.mode == "touch") then
		return {
			line = "go_floor_building",
			action = "ToggleBuild",
			anchor = if hand.mode == "touch" then "build" else "done",
		}
	end
	return Pick.press(anchor)
end

-- How to set a paused machine going, with the button on its card. In build mode that card is only up for something
-- tapped with nothing in hand, so there it is mostly quicker to close Build first.
function Pick.resume(hand: Hand): How
	local isFree = hand.part == nil and hand.carry == nil and hand.tool == "place"
	if not hand.isBuilding or (hand.mode == "touch" and isFree) then
		return { line = "resume_part", action = "PauseHere", anchor = nil }
	end
	return {
		line = "resume_part_building",
		action = "ToggleBuild",
		-- By touch, Done is on the Build button.
		anchor = if hand.mode == "touch" then "build" else "done",
	}
end

-- How to turn a building round. With a key it turns where it stands, once there is nothing in hand: the Move tool sees to
-- that. By touch it can only be turned while it is being moved. `part` is the building: with another being moved, the Move
-- button or its key puts that one away first.
function Pick.turn(hand: Hand, part: string?): How
	local isTouch = hand.mode == "touch"
	if hand.carry and hand.carry ~= part then
		return {
			line = if isTouch then "turn_part_tool" else "turn_part",
			action = if isTouch then nil else "Move",
			anchor = "tool_Move",
		}
	elseif hand.carry then
		return { line = "turn_part_carry", action = "Rotate", anchor = if isTouch then "rotate" else nil }
	elseif not hand.isBuilding and hand.mode ~= "mouse" then
		return { line = "turn_part", action = "ToggleBuild", anchor = "build" }
	elseif isTouch and hand.tool ~= "move" then
		return { line = "turn_part_tool", action = nil, anchor = "tool_Move" }
	elseif not hand.isBuilding or hand.part then
		return { line = "turn_part", action = "Move", anchor = if hand.isBuilding then "tool_Move" else nil }
	end
	return { line = "turn_part_aim", action = "Rotate", anchor = nil }
end

-- How to build a floor again after a Recore: by the Rebuild button, which is only there in build mode.
function Pick.rebuild(hand: Hand): How
	if not hand.isBuilding then
		return { line = "rebuild_layer", action = "ToggleBuild", anchor = "build" }
	end
	-- A gamepad gets to it from Select, which goes to the button the guide points at.
	return { line = "rebuild_layer_building", action = "OpenMenu", anchor = "rebuild" }
end

-- How to clear a belt: with a key at once, pointing at it, or with the tool in Build mode.
function Pick.clear(hand: Hand): How
	if hand.isBuilding and hand.tool == "clear" then
		return { line = "clear_belt_aim", action = "Place", anchor = nil }
	elseif hand.mode == "mouse" then
		return { line = "clear_belt", action = "Clear", anchor = if hand.isBuilding then "tool_Clear" else nil }
	elseif not hand.isBuilding then
		return { line = "clear_belt_build", action = "ToggleBuild", anchor = "build" }
	end
	return { line = "clear_belt", action = "Clear", anchor = "tool_Clear" }
end

return Pick
