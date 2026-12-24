--!strict
--# selene: allow(mixed_table)
-- Store.stuck: a chip in the notices' lane, on the right edge, saying that a line on the floor in sight is stuck.
-- Pressing it points at where the line breaks. Lane places it with the notices around it, so it never covers them, the
-- quest card or the middle of the screen. It stays away in build mode, where the break's own marker says it, and before
-- the player's first line has reached the Core, when the tutorial says what to do.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("../components/Icon")
local Label = require("../components/Label")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Shape = require("../components/Shape")
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Stuck = require(script.Parent.Parent.Parent.play.Stuck)
local StuckLine = require(script.Parent.Parent.Parent.play.StuckLine)
local Theme = require("../Theme")
local TouchArea = require("../components/TouchArea")
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

export type Props = {
	height: number,
	-- How big the lane draws it. 1 if not given.
	scale: (() -> number)?,
	-- Whether it shows: the notices' place decides, as it shows one thing at a time (see hud/Lane). Its own rule if
	-- not given.
	shown: (() -> boolean)?,
	[any]: any,
}

local RED = Color3.fromHex(Visuals.lineBreak)
local INSTANT = TweenInfo.new(0)

local StuckChip = {}

function StuckChip.isShown(): boolean
	return Stuck.chipShown({
		stuck = Store.stuck() ~= nil,
		joined = Store.lineJoined(),
		building = Store.buildActive(),
		busy = Store.look() ~= nil or Store.cinematic() ~= nil or Store.reveal() ~= nil or Store.screen() ~= nil,
	})
end

function StuckChip.texts(): { string }
	local words = Strings.hud.stuckLine
	return { if Store.inputMode() == "touch" then words.touch else words.other }
end

local function keyOf(stuck: Store.Stuck?): string?
	return if stuck then `{stuck.floor} {stuck.x} {stuck.z}` else nil
end

function StuckChip.View(props: Props): any
	local height = props.height
	local isShown = props.shown or StuckChip.isShown
	-- The break that the chip has already come in for. Coming back for it, such as after build mode, it is just there.
	local entered: string? = nil
	local function info(): TweenInfo
		local key = keyOf(Store.stuck())
		if isShown() then
			if key == entered then
				return INSTANT
			end
			entered = key
			return Theme.motion.panelIn
		end
		-- Only gone for now: it goes at once, and comes back the same way.
		return if key ~= nil and key == entered then INSTANT else Theme.motion.panelOut
	end
	return New("TextButton")(Props.forward(props, {
		Name = "Stuck",
		Text = "",
		AutoButtonColor = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, height),
		BackgroundColor3 = Theme.colors.white,
		Visible = Motion.linger(isShown, Theme.motion.panelOut.Time),
		Activated = StuckLine.show,
		Shape.corner(Theme.radius.round),
		Shape.fill(Theme.fills.panel),
		New("UIStroke")({
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Thickness = math.max(height * 0.07, 2),
			Color = RED,
		}),
		New("UIScale")({
			Motion.animate({
				Scale = function()
					local scale = props.scale
					return if not isShown() then 0 elseif scale then scale() else 1
				end,
			}, info),
		}),
		TouchArea.attach({ onActivated = StuckLine.show }),
		-- In a frame of its own, so that the area that takes touches isn't laid out with it.
		New("Frame")({
			Name = "Inside",
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			New("UIPadding")({
				PaddingLeft = UDim.new(0, height * 0.22),
				PaddingRight = UDim.new(0, height * 0.42),
			}),
			New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, height * 0.18),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Icon({ name = "stuck", size = height * 0.82, LayoutOrder = 1 }),
			Label({
				Text = function()
					return StuckChip.texts()[1]
				end,
				size = height * 0.5,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
		}),
	}))
end

return StuckChip
