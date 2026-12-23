--!strict
--# selene: allow(mixed_table)
-- Studio's developer panel: buttons for the testing shortcuts in server/play/PlayDebug, so they need no typing. Only
-- made in a Studio playtest, never in a live game. A "Dev" tab in the top bar (see DevLayout) and the K key open and
-- close it; "Hide tab" takes the tab away until the next playtest, and so does setting workspace's DevPanelHidden
-- attribute, for clean screenshots. The buttons are in DevButtons; the server checks each request against
-- shared/dev/DevCommands before it runs it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Button = require("../components/Button")
local DevButtons = require("./DevButtons")
local DevCommands = require(ReplicatedStorage.Shared.dev.DevCommands)
local DevLayout = require("./DevLayout")
local IconButton = require("../components/IconButton")
local Input = require("../../input/Input")
local KeyHint = require("../components/KeyHint")
local Label = require("../components/Label")
local New = require("../New")
local Panel = require("../components/Panel")
local ScalingRoot = require("../components/ScalingRoot")
local Store = require("../../state/Store")
local Text = require(ReplicatedStorage.Shared.util.Text)
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Viewport = require("../Viewport")

local TEXT = DevButtons.TEXT

-- How long a button that needs a second press waits for it.
local CONFIRM_SECONDS = 4
-- How long to wait for the server to make its remote.
local REMOTE_WAIT_SECONDS = 30

local DevPanel = {}

local open = Vide.source(false)
local tabHidden = Vide.source(false)
local markedHidden = Vide.source(false)
local factories = Vide.source({} :: { string })
local status = Vide.source(TEXT.ready)
-- The label of the button waiting for its second press.
local armed = Vide.source(nil :: string?)

local function sizes()
	return if Viewport.compact() then DevLayout.SIZES.compact else DevLayout.SIZES.regular
end

local function placed(): DevLayout.Placed
	local size = Viewport.size()
	return DevLayout.place(Viewport.compact(), size.X, size.Y, Viewport.strip())
end

local function at(rect: DevLayout.Rect): (UDim2, UDim2)
	return UDim2.fromOffset(rect.left, rect.top), UDim2.fromOffset(rect.right - rect.left, rect.bottom - rect.top)
end

local function run(button: DevButtons.Button)
	if button.confirm and armed() ~= button.label then
		armed(button.label)
		status(Text.fill(TEXT.confirm, { label = button.label }))
		task.delay(CONFIRM_SECONDS, function()
			if armed() == button.label then
				armed(nil)
				status(TEXT.ready)
			end
		end)
		return
	end
	armed(nil)
	local remote = ReplicatedStorage:FindFirstChild(DevCommands.REMOTE)
	if remote == nil or not remote:IsA("RemoteFunction") then
		status(DevButtons.describe(button, false, TEXT.noRemote))
		return
	end
	status(Text.fill(TEXT.working, { label = button.label }))
	task.spawn(function()
		local called, ok, reason = pcall(function()
			return (remote :: RemoteFunction):InvokeServer(button.command, button.args)
		end)
		if called then
			status(DevButtons.describe(button, ok == true, if type(reason) == "string" then reason else nil))
		else
			status(DevButtons.describe(button, false, tostring(ok)))
		end
	end)
end

local function ShortcutButton(button: DevButtons.Button, index: () -> number): any
	local compact = Viewport.compact()
	return Button({
		Name = button.command,
		label = button.label,
		kind = if button.confirm then "danger" else "secondary",
		textSize = if compact then 13 else 16,
		LayoutOrder = index,
		breathe = function()
			return armed() == button.label
		end,
		onActivated = function()
			run(button)
		end,
	})
end

local function Group(name: string, order: number): any
	local compact = Viewport.compact()
	local buttonHeight = if compact then 32 else 40
	local gap = if compact then 6 else 8
	local buttons = Vide.derive(function()
		local list = {}
		for _, button in DevButtons.list({ floors = Store.deepestFloor(), factories = factories() }) do
			if button.group == name then
				table.insert(list, button)
			end
		end
		return list
	end)
	return New("Frame")({
		Name = name,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		New("UIListLayout")({
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, gap / 2),
		}),
		Label({
			Name = "Title",
			Text = name,
			size = if compact then 15 else 19,
			color = Theme.colors.gold,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, if compact then 18 else 22),
			LayoutOrder = 1,
		}),
		New("Frame")({
			Name = "Buttons",
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.fromScale(1, 0),
			New("UIGridLayout")({
				SortOrder = Enum.SortOrder.LayoutOrder,
				CellSize = UDim2.new(0.5, -gap / 2, 0, buttonHeight),
				CellPadding = UDim2.fromOffset(gap, gap),
			}),
			Vide.values(buttons, ShortcutButton),
		}),
	})
end

local function Window(): any
	local compact = Viewport.compact()
	local header = if compact then 32 else 40
	local statusHeight = if compact then 30 else 40
	local groups = {}
	for order, name in DevButtons.GROUPS do
		table.insert(groups, Group(name, order))
	end
	return Panel({
		Name = "DevPanel",
		fill = Theme.fills.panelDeep,
		padding = if compact then 8 else 12,
		radius = Theme.radius.medium,
		Visible = open,
		Position = function()
			return (at(placed().panel))
		end,
		Size = function()
			local _, size = at(placed().panel)
			return size
		end,

		Label({
			Name = "Title",
			Text = TEXT.title,
			size = if compact then 20 else 26,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, header),
		}),
		Button({
			Name = "HideTab",
			label = TEXT.hideTab,
			kind = "secondary",
			textSize = if compact then 13 else 16,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -header - 8, 0, 0),
			Size = UDim2.fromOffset(if compact then 84 else 104, header),
			onActivated = function()
				tabHidden(true)
			end,
		}),
		IconButton({
			Name = "Close",
			icon = "cross",
			size = header,
			fill = Theme.fills.red,
			tooltip = TEXT.close,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			onActivated = function()
				open(false)
			end,
		}),
		New("ScrollingFrame")({
			Name = "Shortcuts",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, header + 8),
			Size = UDim2.new(1, 0, 1, -header - statusHeight - 16),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ScrollBarThickness = 6,
			ScrollBarImageColor3 = Theme.colors.muted,
			New("UIPadding")({
				PaddingLeft = UDim.new(0, 4),
				PaddingRight = UDim.new(0, 12),
				PaddingTop = UDim.new(0, 4),
				PaddingBottom = UDim.new(0, 8),
			}),
			New("UIListLayout")({
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, if compact then 8 else 12),
			}),
			groups,
		}),
		Label({
			Name = "Status",
			Text = status,
			size = if compact then 13 else 16,
			font = "body",
			color = Theme.colors.muted,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, statusHeight),
		}),
	})
end

local function Tab(): any
	local size = sizes()
	return Button({
		Name = "DevTab",
		label = TEXT.tab,
		kind = "secondary",
		textSize = size.tabText,
		Visible = function()
			return not tabHidden() and not markedHidden() and Store.cinematic() == nil
		end,
		Position = function()
			return (at(placed().tab))
		end,
		Size = function()
			local _, tabSize = at(placed().tab)
			return tabSize
		end,
		onActivated = function()
			open(not open())
		end,
		KeyHint({
			action = "ToggleDevPanel",
			size = size.key,
			LayoutOrder = 2,
			Visible = function()
				return Store.inputMode() == "mouse"
			end,
		}),
	})
end

local function View(): any
	-- The HUD keeps clear of the tab in the top bar, as of Roblox's own buttons.
	Vide.effect(function()
		local tab = placed().tab
		local shown = not tabHidden() and not markedHidden() and tab.bottom <= Viewport.strip().height
		Viewport.devTab(if shown then tab else nil)
	end)
	return ScalingRoot({
		name = "Dev",
		zIndex = Theme.zIndex.dev,
		Vide.switch(Viewport.compact)({
			[true] = function()
				return { Tab(), Window() }
			end,
			[false] = function()
				return { Tab(), Window() }
			end,
		}),
	})
end

-- Call once, after the HUD has started. Does nothing outside Studio.
function DevPanel.start()
	if not DevCommands.enabled(RunService) then
		return
	end
	markedHidden(workspace:GetAttribute(DevCommands.HIDDEN) == true)
	workspace:GetAttributeChangedSignal(DevCommands.HIDDEN):Connect(function()
		markedHidden(workspace:GetAttribute(DevCommands.HIDDEN) == true)
	end)
	Input.onPressed("ToggleDevPanel", function()
		open(not open())
	end)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(DevCommands.REMOTE, REMOTE_WAIT_SECONDS)
		if remote then
			factories(DevButtons.factories(remote:GetAttribute(DevCommands.FACTORIES)))
		end
	end)
	Vide.mount(View, Players.LocalPlayer:WaitForChild("PlayerGui"))
end

return DevPanel
