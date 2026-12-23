--!strict
-- Which presses end a camera push early (see LookAt): a click, a tap, Escape or Space, or a gamepad's confirm or cancel
-- button. Walking, turning the camera and the other keys never do, so a player who is moving when one starts sees it
-- through. Input is never locked either way. Pure, so the tests run it under Lune: it takes the names of an
-- InputObject's UserInputType and KeyCode.
--   SkipPress.onBegin("Keyboard", "Space") --> true
--   SkipPress.onBegin("Keyboard", "W") --> false
--   SkipPress.isTap(4, 0.12) --> true

local SkipPress = {}

-- A touch that moves further than this, in pixels, or stays down longer than this, in seconds, is a drag of the camera
-- or the thumbstick, not a tap.
SkipPress.TAP_PIXELS = 12
SkipPress.TAP_SECONDS = 0.35

local KEYS: { [string]: boolean } = { Escape = true, Space = true }
local BUTTONS: { [string]: boolean } = { ButtonA = true, ButtonB = true }

-- Whether a press, as it begins, ends the push. A touch is judged when it ends, by isTap.
function SkipPress.onBegin(inputType: string, keyCode: string): boolean
	if inputType == "MouseButton1" then
		return true
	elseif inputType == "Keyboard" then
		return KEYS[keyCode] == true
	elseif string.sub(inputType, 1, 7) == "Gamepad" then
		return BUTTONS[keyCode] == true
	end
	return false
end

-- Whether a touch that has ended, having moved `pixels` and been down `seconds`, was a tap.
function SkipPress.isTap(pixels: number, seconds: number): boolean
	return pixels <= SkipPress.TAP_PIXELS and seconds <= SkipPress.TAP_SECONDS
end

return SkipPress
