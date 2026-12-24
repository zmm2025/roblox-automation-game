--!strict
--# selene: allow(mixed_table)
-- The window every screen goes in: a title, a close button and a dimmed background. Clicking outside closes it. It sits
-- in the middle of the whole screen, Roblox's top bar included, and is drawn smaller when the screen is too short for
-- it, so that it always fits: see PanelFit.
-- Use it in a Vide switch, and return Modal.CLOSE_SECONDS too so it has time to leave:
--   shop = function(present) return Modal.View { present = present, ... }, Modal.CLOSE_SECONDS end

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icon = require("./Icon")
local IconButton = require("./IconButton")
local Label = require("./Label")
local Motion = require("../Motion")
local New = require("../New")
local Panel = require("./Panel")
local PanelFit = require("../PanelFit")
local Props = require("../Props")
local Shape = require("./Shape")
local Store = require("../../state/Store")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

export type Props = {
	title: string,
	icon: string,
	fill: Theme.Fill,
	onClose: () -> (),
	-- Whether it's open, rather than on its way out.
	present: () -> boolean,
	-- Nearly as big as the screen, for a screen with a lot in it.
	wide: boolean?,
	-- A little bigger on a phone, for a screen that needs the height.
	tall: boolean?,
	[any]: any,
}

-- The window's size, on phones and on bigger screens.
local SIZES = {
	normal = { compact = { width = 560, height = 272 }, regular = { width = 780, height = 520 } },
	tall = { compact = { width = 600, height = 324 }, regular = { width = 780, height = 520 } },
	wide = { compact = { width = 728, height = 290 }, regular = { width = 1060, height = 590 } },
}
-- The title's icon, as a share of the title bar's height, and the room left of it and between it and the title.
local TITLE_ICON = 0.9
local TITLE_INSET = 14
local TITLE_GAP = 10
-- Kept clear above and below the window: the close button stands a little above its top edge.
local MARGIN = { compact = 6, regular = 16 }

-- A Vide action for what a gamepad should select when the modal opens. Puts the selection back when it closes.
local function takeFocus(present: () -> boolean): any
	return Vide.action(function(instance)
		local previous: GuiObject? = nil
		local taken = false
		Vide.effect(function()
			if present() and not taken and Store.inputMode() == "gamepad" then
				taken = true
				previous = GuiService.SelectedObject
				task.defer(function()
					if taken then
						GuiService.SelectedObject = instance :: GuiObject
					end
				end)
			elseif not present() and taken then
				taken = false
				local restore = previous
				GuiService.SelectedObject = if restore and restore:IsDescendantOf(game) then restore else nil
			end
		end)
	end)
end

local Modal = {
	CLOSE_SECONDS = Theme.motion.panelOut.Time + 0.02,
}

function Modal.View(props: Props): any
	local compact = Vide.untrack(Viewport.compact)
	local titleHeight = if compact then 42 else 64
	local titleIcon = math.floor(titleHeight * TITLE_ICON + 0.5)
	local titleText = TITLE_INSET + titleIcon + TITLE_GAP
	local radius = if compact then 18 else 26
	-- The close button, on the window's top right corner.
	local closeSize = if compact then 48 else 62
	local closeAt = if compact then Vector2.new(-22, 20) else Vector2.new(-18, 18)
	local size = (if props.wide then SIZES.wide elseif props.tall then SIZES.tall else SIZES.normal)[if compact
		then "compact"
		else "regular"]
	local fit = Vide.derive(function(): PanelFit.Fit
		local screen = Viewport.size()
		return PanelFit.place({
			width = screen.X,
			height = screen.Y,
			strip = Viewport.strip(),
			panel = size,
			margin = if compact then MARGIN.compact else MARGIN.regular,
		})
	end)
	-- For the notices, which keep clear of the window.
	local mine = {}
	local function forget()
		local panel = Vide.untrack(Viewport.panel)
		if panel and panel.owner == mine then
			Viewport.panel(nil)
		end
	end
	Vide.effect(function()
		if props.present() then
			local now = fit()
			local reach = (closeSize / 2 + Theme.stroke.thick) * now.scale
			Viewport.panel({
				owner = mine,
				top = now.top - Theme.stroke.thick * now.scale,
				close = {
					left = Viewport.size().X / 2 + (size.width / 2 + closeAt.X) * now.scale - reach,
					top = now.top + closeAt.Y * now.scale - reach,
				},
			})
		else
			forget()
		end
	end)
	Vide.cleanup(forget)

	local modal: Frame = New("Frame")({
		Name = "Modal",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		-- Keeps a gamepad's selection inside.
		SelectionGroup = true,
		SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
		SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
		SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
		SelectionBehaviorRight = Enum.SelectionBehavior.Stop,

		New("TextButton")({
			Name = "Backdrop",
			-- Covers the edges outside the safe area too.
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(3, 3),
			BackgroundColor3 = Theme.colors.backdrop,
			Selectable = false,
			Activated = props.onClose,
			Motion.animate({
				BackgroundTransparency = function()
					return if props.present() then 0.4 else 1
				end,
			}, Theme.motion.fade),
		}),

		Panel({
			Name = "Window",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = function()
				return UDim2.new(0.5, 0, 0, fit().middle)
			end,
			Size = UDim2.fromOffset(size.width, size.height),
			ZIndex = 2,
			radius = radius,
			padding = 0,
			modifier = New("UIScale")({
				Motion.animate({
					Scale = function()
						return fit().scale * (if props.present() then 1 else 0.7)
					end,
				}, function()
					return if props.present() then Theme.motion.panelIn else Theme.motion.panelOut
				end),
			}),

			-- Takes every press on the window that nothing in it takes, which would close it otherwise: a press goes
			-- through a Frame to a button behind it, whatever the Frame's `Active` says, as that only keeps input from the
			-- 3D world. Under all there is in the window, so its buttons and lists work as they would without it.
			New("TextButton")({
				Name = "Stop",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Text = "",
				Selectable = false,
				ZIndex = 0,
			}),

			New("Frame")({
				Name = "TitleBar",
				BackgroundColor3 = Theme.colors.white,
				Size = UDim2.new(1, 0, 0, titleHeight),
				ZIndex = 2,
				Shape.corner(radius),
				Shape.fill(props.fill),
				Shape.gloss(radius),
				Shape.bevel(radius),
				Shape.outline(Theme.stroke.thick),
				-- The icon fits inside the bar, and it and the title are centred on the bar's middle line: Icon
				-- centres what the icon draws, and the display font draws its letters centred in their line.
				Icon({
					name = props.icon,
					size = titleIcon,
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, TITLE_INSET, 0.5, 0),
					ZIndex = 6,
				}),
				Label({
					Text = props.title,
					size = if compact then 28 else 38,
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, titleText, 0.5, 0),
					Size = UDim2.new(1, -(titleText + titleHeight * 1.4 - 26), 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 6,
				}),
				IconButton({
					Name = "Close",
					icon = "cross",
					size = closeSize,
					fill = Theme.fills.red,
					onActivated = props.onClose,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(1, closeAt.X, 0, closeAt.Y),
					ZIndex = 7,
					modifier = takeFocus(props.present),
				}),
			}),

			New("Frame")({
				Name = "Body",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, titleHeight),
				Size = UDim2.new(1, 0, 1, -titleHeight),
				Props.children(props),
			}),
		}),
	})
	-- Vide only takes a closed window out of the game. Its buttons and lists have listeners that refer to them and to the
	-- window, so unless it is destroyed it stays in memory for the rest of the session, and so does every other one that
	-- is opened. Deferred, as Vide takes it out after this.
	Vide.cleanup(function()
		task.defer(modal.Destroy, modal)
	end)
	return modal
end

return Modal
