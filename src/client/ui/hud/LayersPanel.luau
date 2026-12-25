--!strict
--# selene: allow(mixed_table)
-- The layers on a phone, where a button for each down the right edge would be too small for a thumb. One button there,
-- LayersPanel.Button, shows the layer the player is on, and "!" while the next one is ready to break through to. It
-- opens LayersPanel.View beside it: the Top Level and every layer, as LayerButton has them. Going somewhere closes it, and
-- so do a tap anywhere else, which still does what it would have done, and a gamepad's B. HudLayout says where it goes.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Anchors = require("../Anchors")
local Badge = require("../components/Badge")
local HudLayout = require("../HudLayout")
local Icon = require("../components/Icon")
local Label = require("../components/Label")
local LayerButton = require("./LayerButton")
local Motion = require("../Motion")
local New = require("../New")
local Panel = require("../components/Panel")
local Placed = require("./Placed")
local Pressable = require("../components/Pressable")
local Props = require("../Props")
local Quests = require(script.Parent.Parent.Parent.play.Quests)
local Store = require("../../state/Store")
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Theme = require("../Theme")
local Tooltip = require("../components/Tooltip")
local Travel = require(script.Parent.Parent.Parent.play.Travel)
local Vide = require(ReplicatedStorage.Packages.Vide)

local LayersPanel = {}

local LOOK = HudLayout.COMPACT.layers
-- The button's words and pictures, in design pixels: 11.7 points or more on the smallest phone.
local TEXT = 13
local SIGN = 30
local RADIUS = 12
-- How long a layer that is locked says so.
local TELL_SECONDS = 2

local function ready(): boolean
	return Quests.readyLayer() ~= nil
end

-- Whether the player is up on the Top Level. Nothing says when they go there, so it looks again every second, with the
-- event's time (as EventChip does).
local function onRim(): boolean
	Store.event()
	Store.currentFloor()
	return Travel.onRim()
end

-- Whether they are anywhere but their own mine, where no layer in the panel is the one they are on.
local function isAway(): boolean
	Store.event()
	Store.currentFloor()
	return Travel.isAway()
end

local function here(): number
	return math.clamp(Store.currentFloor(), 1, HudLayout.LAYERS)
end

-- The button that opens it. `props.Size` and the rest are for the button itself.
function LayersPanel.Button(props: { [any]: any }): any
	return Pressable(Props.forward(props, {
		Name = "LayersButton",
		radius = RADIUS,
		lip = 3,
		stroke = Theme.stroke.medium,
		-- White, as the layer the player is on has: that is the one it shows. The guide's gold ring takes its place
		-- while the guide means it (see GuideView), with a dark edge as the ring has on any other layer.
		strokeColor = function()
			return if Placed.ringed() == "layers" then Theme.colors.ink else Theme.colors.white
		end,
		fill = function()
			return if onRim() then Theme.fills.blue else LayerButton.fillOf(here())
		end,
		breathe = function()
			return ready() and not Store.layersOpen()
		end,
		tooltip = Strings.hud.depthGauge.layersTip,
		modifier = Anchors.set("layers"),
		onActivated = function()
			Store.layersOpen(not Store.layersOpen())
		end,
		-- Its sign, with its number beside it, over the word.
		Icon({
			Name = "Sign",
			name = function()
				return if onRim() then "travel" else LayerButton.signOf(here())
			end,
			size = SIGN,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.04),
		}),
		Label({
			Name = "Number",
			Text = function()
				return if onRim() then "" else tostring(here())
			end,
			size = 15,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, 18),
			Size = UDim2.fromOffset(12, 15),
			TextXAlignment = Enum.TextXAlignment.Right,
			ZIndex = 2,
		}),
		Label({
			Name = "Word",
			Text = Strings.hud.depthGauge.layers,
			size = TEXT,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.new(1, 0, 0, TEXT + 4),
			ZIndex = 2,
		}),
		-- On its inside corner: there is no room for it at the screen's edge.
		Badge({ shown = ready, Position = UDim2.fromOffset(6, 6) }),
	}))
end

local function holds(object: GuiObject?, at: Vector3): boolean
	if object == nil then
		return false
	end
	local from = object.AbsolutePosition
	local to = from + object.AbsoluteSize
	return at.X >= from.X and at.X <= to.X and at.Y >= from.Y and at.Y <= to.Y
end

-- The panel, which `props.Position` and `props.Size` place while it's open.
function LayersPanel.View(props: { [any]: any }): any
	local panel: GuiObject
	local isOpen = Store.layersOpen

	local function after(button: GuiObject, went: boolean)
		if went then
			isOpen(false)
			return
		end
		-- By touch nothing else would say why nothing happened: it is locked, or the player is there already.
		local number = tonumber(string.match(button.Name, "^Layer(%d+)$"))
		Tooltip.tell(button, if number then LayerButton.tip(number) else Strings.travel.rimTip, TELL_SECONDS)
	end

	local layers = {}
	for number = 1, HudLayout.LAYERS do
		table.insert(
			layers,
			LayerButton.Layer(number, {
				-- The grid says how big it is.
				size = UDim2.fromScale(1, 1),
				radius = RADIUS,
				lip = 4,
				sign = 32,
				lock = 24,
				number = 15,
				isAway = isAway,
			}, after)
		)
	end

	-- Anything that takes the screen over closes it, and so does build mode, whose buttons are where it is.
	Vide.effect(function()
		if Store.screen() ~= nil or Store.buildActive() or Store.cinematic() ~= nil or Store.vault() ~= nil then
			Vide.untrack(function()
				isOpen(false)
			end)
		end
	end)
	-- As does going to another layer some other way.
	local floor = Vide.untrack(Store.currentFloor)
	Vide.effect(function()
		local now = Store.currentFloor()
		if now ~= floor then
			floor = now
			Vide.untrack(function()
				isOpen(false)
			end)
		end
	end)
	Vide.effect(function()
		if not isOpen() then
			return
		end
		-- A press anywhere but on it, or on the button that opens and closes it. The press goes on to whatever is there.
		local pressed = UserInputService.InputBegan:Connect(function(input)
			local kind = input.UserInputType
			if kind ~= Enum.UserInputType.Touch and kind ~= Enum.UserInputType.MouseButton1 then
				return
			end
			if not holds(panel, input.Position) and not holds(Anchors.get("layers"), input.Position) then
				isOpen(false)
			end
		end)
		local selecting: thread?
		-- A gamepad's selection goes to the layer the player is on, and back to the button as it closes.
		if Vide.untrack(Store.inputMode) == "gamepad" then
			-- Once the panel can be seen: until then it is hidden, and of no size.
			selecting = task.spawn(function()
				local first = Anchors.get(`floor{Vide.untrack(here)}`) :: GuiObject?
				repeat
					task.wait()
				until panel.Visible and panel.AbsoluteSize.Y > 1
				if first then
					GuiService.SelectedObject = first
				end
			end)
		end
		Vide.cleanup(function()
			pressed:Disconnect()
			if selecting and coroutine.status(selecting) == "suspended" then
				task.cancel(selecting)
			end
			local selected = GuiService.SelectedObject
			if selected and selected:IsDescendantOf(panel) then
				GuiService.SelectedObject = if Vide.untrack(Store.inputMode) == "gamepad"
					then Anchors.get("layers")
					else nil
			end
		end)
	end)
	Vide.cleanup(function()
		isOpen(false)
	end)

	local gap, pad = LOOK.gap, LOOK.pad
	panel = Panel(Props.forward(props, {
		Name = "LayersPanel",
		-- Over the quest cards.
		ZIndex = 5,
		-- It takes what is pressed between its buttons.
		Active = true,
		Visible = Motion.linger(isOpen, Theme.motion.panelOut.Time),
		-- Keeps a gamepad's selection inside.
		SelectionGroup = true,
		SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
		SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
		SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
		SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
		radius = RADIUS + pad,
		padding = pad,
		-- It grows out of the button.
		AnchorPoint = Vector2.new(1, 0),
		modifier = {
			Tooltip.goUnder(),
			New("UIScale")({
				Motion.animate({
					Scale = function()
						return if isOpen() then 1 else 0
					end,
				}, function()
					return if isOpen() then Theme.motion.panelIn else Theme.motion.panelOut
				end),
			}),
		},
		LayerButton.Rim({
			size = UDim2.new(0, LOOK.rim, 1, 0),
			radius = RADIUS,
			lip = 4,
			text = TEXT,
			onRim = onRim,
		}, after),
		New("Frame")({
			Name = "Layers",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(LOOK.rim + gap, 0),
			Size = UDim2.new(1, -LOOK.rim - gap, 1, 0),
			New("UIGridLayout")({
				CellSize = UDim2.fromOffset(LOOK.width, LOOK.height),
				CellPadding = UDim2.fromOffset(gap, gap),
				FillDirectionMaxCells = LOOK.columns,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			layers,
		}),
	}))
	-- Its buttons' listeners refer to the buttons, and would keep it for the rest of the session: see Modal.
	Vide.cleanup(function()
		task.defer(panel.Destroy, panel)
	end)
	return panel
end

return LayersPanel
