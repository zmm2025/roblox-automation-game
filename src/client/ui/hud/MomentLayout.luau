--!strict
-- How tall the unlock card's plate is and where its words go, in design pixels: worked out from what is on it, so that
-- the name always ends above the reward pill that hangs over the plate's bottom edge, tails of letters such as the "g"
-- of "Forge" and the pill's dark outline counted. Pure, so the tests run it under Lune.

local MomentLayout = {}

-- The words, from the top: under the pictures, which stand over the plate's top edge.
MomentLayout.TOP = 28
MomentLayout.TITLE = { size = 28, height = 32 }
-- Its line is taller than its letters, so its tails and its outline stay inside it.
MomentLayout.NAME = { size = 42, height = 50, width = 400 }
-- The pill with what else came: how tall it is, how far below the plate's edge its middle is, and its outline.
MomentLayout.NOTE = { height = 40, below = 8, outline = 4 }
-- Between the name's line and the pill.
MomentLayout.GAP = 2

-- How much of the pill is over the plate, outline and all.
local NOTE = MomentLayout.NOTE
MomentLayout.NOTE_OVER = NOTE.height / 2 - NOTE.below + NOTE.outline

MomentLayout.PLATE = MomentLayout.TOP
	+ MomentLayout.TITLE.height
	+ MomentLayout.NAME.height
	+ MomentLayout.GAP
	+ MomentLayout.NOTE_OVER

-- How far the pictures stand over the plate, and how tall the card is with them. Their middle is ICONS_AT down it.
MomentLayout.ABOVE = 92
MomentLayout.ICONS_AT = 50
MomentLayout.CARD = MomentLayout.ABOVE + MomentLayout.PLATE

-- How far the pill hangs under the plate.
MomentLayout.NOTE_UNDER = NOTE.height / 2 + NOTE.below

return MomentLayout
