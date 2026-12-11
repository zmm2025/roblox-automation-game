--!strict
-- The interface icons under assets/source/icons, by name.

local IconAtlas = require(script.Parent.content.IconAtlas)

export type Icon = { Image: string, ImageRectOffset: Vector2, ImageRectSize: Vector2 }

local Icons = {}

function Icons.has(name: string): boolean
	return IconAtlas[name] ~= nil
end

--- Returns the properties to set on an ImageLabel or ImageButton.
function Icons.get(name: string): Icon
	local entry = IconAtlas[name]
	if not entry then
		error(`There is no icon called "{name}".`, 2)
	end
	return {
		Image = entry.image,
		ImageRectOffset = Vector2.new(entry.rectOffset.x, entry.rectOffset.y),
		ImageRectSize = Vector2.new(entry.rectSize.x, entry.rectSize.y),
	}
end

return Icons
