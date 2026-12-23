--!strict
-- How big the gold outline round whatever a gamepad has selected is, in design pixels. Pressable draws it, and
-- everything that clips leaves room for it (ScrollFit), so its size is set here and nowhere else.

local SelectionOutline = {}

-- The gap between a button and its outline.
SelectionOutline.GAP = 7
SelectionOutline.THICKNESS = 4
-- How far outside the button it reaches.
SelectionOutline.REACH = SelectionOutline.GAP + SelectionOutline.THICKNESS

return SelectionOutline
