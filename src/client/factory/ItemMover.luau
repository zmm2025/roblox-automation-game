--!strict
-- Moves a lot of parts at once. The one place to change to move them some other way.

export type ItemMover = {
	-- Moves each part to the frame at the same place in the other list.
	move: (parts: { BasePart }, frames: { CFrame }) -> (),
}

local ItemMover = {}

function ItemMover.bulk(): ItemMover
	return {
		move = function(parts, frames)
			workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end,
	}
end

return ItemMover
