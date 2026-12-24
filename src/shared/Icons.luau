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

--- How far the middle of what the icon draws is from the middle of its square, as a share of the square: positive is
--- right and down. Move the picture back by this to centre what is drawn.
function Icons.offCentre(name: string): Vector2
	local entry = IconAtlas[name]
	if not entry then
		error(`There is no icon called "{name}".`, 2)
	end
	local content, size = entry.content, entry.rectSize
	return Vector2.new((content.x + content.width / 2) / size.x - 0.5, (content.y + content.height / 2) / size.y - 0.5)
end

--- Where to put a picture of the icon in a square, so that what it draws is centred there: the Position for an
--- ImageLabel anchored at its middle and `share` of the square big.
function Icons.centred(name: string, share: number): UDim2
	local off = Icons.offCentre(name) * share
	return UDim2.fromScale(0.5 - off.X, 0.5 - off.Y)
end

return Icons
