--!strict
-- Works out every small button's touch area at once, and when each may change: TouchRule says how big one is.
--   - A button that is popping up has none until it is drawn at the size it will keep.
--   - While a finger is down on a button, its area stays as it is, there or not. One that came or went under the finger
--     would take the end of the press away from what had its beginning.
-- Pure, so that it can be tested. ui/components/TouchArea says what is on the screen, and draws what comes out.
--   if TouchLook.look(parts, false) then -- look again soon

local TouchRule = require("./TouchRule")

-- A place in its button, as shares of the button's size.
export type Area = {
	x: number,
	y: number,
	width: number,
	height: number,
	-- Under what is on the button, for one with another button on it.
	behind: boolean,
}

-- What is remembered of a button from one look to the next.
export type Track = {
	area: Area?,
	-- How tall it was at the last look, and how tall it came to rest at, once it has.
	tall: number?,
	settled: number?,
}

-- A button that can be seen, or was scrolled out of its list.
export type Part = {
	track: Track,
	-- What it is in: buttons of one ScreenGui always keep out of each other's way.
	root: any,
	box: TouchRule.Box,
	-- What cuts it off.
	inside: TouchRule.Box?,
	-- Whether it takes an area, rather than only being in the way of others'.
	takes: boolean,
	-- Whether something is pressing it.
	held: boolean,
}

local TouchLook = {}

-- How much a button's height can change, as a share of it, between one look and the next for it to count as still, and
-- from the height it came to rest at.
local STILL = 0.005
local BREATH = 0.06

-- Whether a button is drawn at the size it will keep. While it pops up, an area worked out from it would be far too big
-- by the time it is done. A slow breath, a little up and down, is no reason to wait.
local function isSettled(track: Track, tall: number): boolean
	local before = track.tall
	track.tall = tall
	if TouchRule.isSame(track.settled, tall, BREATH) then
		return true
	end
	track.settled = if TouchRule.isSame(before, tall, STILL) then tall else nil
	return track.settled ~= nil
end

-- Gives each part's track the area it has now, or none. `covered` is whether a screen is open over the rest, so that
-- what is behind it holds back nothing on it. `isOn` says whether a part is on another. Returns whether any is popping
-- up or held, and so has to be looked at again soon.
function TouchLook.look(parts: { Part }, covered: boolean, isOn: ((Part, Part) -> boolean)?): boolean
	local isSoon = false
	local settled: { [Part]: boolean } = {}
	local shown: { [Part]: TouchRule.Box } = {}
	for _, part in parts do
		settled[part] = isSettled(part.track, part.box.bottom - part.box.top)
		shown[part] = TouchRule.cut(part.box, part.inside) :: any
		if part.held or not settled[part] then
			isSoon = true
		end
	end
	for _, part in parts do
		if part.held then
			continue
		end
		part.track.area = nil
		local drawn = part.box
		if not part.takes or not settled[part] or not TouchRule.isSmall(drawn) then
			continue
		end
		local others: { TouchRule.Box } = {}
		local behind = false
		for _, other in parts do
			if other ~= part and shown[other] and (other.root == part.root or not covered) then
				table.insert(others, shown[other])
				behind = behind or (isOn ~= nil and isOn(other, part))
			end
		end
		local box = TouchRule.area(drawn, others, part.inside)
		if box then
			local wide, tall = drawn.right - drawn.left, drawn.bottom - drawn.top
			part.track.area = {
				x = (box.left - drawn.left) / wide,
				y = (box.top - drawn.top) / tall,
				width = (box.right - box.left) / wide,
				height = (box.bottom - box.top) / tall,
				behind = behind,
			}
		end
	end
	return isSoon
end

return TouchLook
