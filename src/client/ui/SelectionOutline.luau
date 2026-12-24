--!strict
-- How big the gold outline round whatever a gamepad has selected is. Selection draws it. Pure, so that it can be tested.

local SelectionOutline = {}

-- The gap between a button and its outline, then how thick the outline is and how far outside the button it reaches, in
-- pixels, before its scale.
SelectionOutline.GAP = 7
SelectionOutline.THICKNESS = 4
SelectionOutline.REACH = SelectionOutline.GAP + SelectionOutline.THICKNESS

-- How big it is drawn, for the scale its button is drawn at. It gets smaller with its button on a small screen, but on a
-- big one it stays the size it is: any bigger, and it would lie over the button beside.
function SelectionOutline.scale(button: number): number
	return math.min(button, 1)
end

return SelectionOutline
