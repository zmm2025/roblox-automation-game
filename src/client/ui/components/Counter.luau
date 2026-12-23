--!strict
--# selene: allow(mixed_table)
-- A number that rolls to its new value, pops when it goes up and flashes when it jumps.
--   Counter { value = Store.cash, format = NumberFormat.cash, size = 52, Size = ... }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Comfort = require("../../state/Comfort")
local Label = require("./Label")
local Motion = require("../Motion")
local New = require("../New")
local Props = require("../Props")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)
local FrameProbe = require("../../FrameProbe")

export type Props = {
	value: () -> number,
	format: (number) -> string,
	size: number,
	color: Color3?,
	flashColor: Color3?,
	[any]: any,
}

-- An increase this big, as a share of the total, is a jump.
local JUMP = 0.08

return function(props: Props): any
	local color = props.color or Theme.colors.white
	local shown = props.value()

	local scale: UIScale = New("UIScale")({})
	local label: TextLabel = Label({
		size = props.size,
		color = color,
		Text = props.format(shown),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
		scale,
	})

	local function show(value: number)
		shown = value
		local text = props.format(value)
		if label.Text ~= text then
			label.Text = text
		end
	end

	local rolling: RBXScriptConnection? = nil
	local function stop()
		if rolling then
			rolling:Disconnect()
			rolling = nil
		end
	end

	local function rollTo(target: number)
		stop()
		if Comfort.still() then
			show(target)
			return
		end
		local from, start = shown, os.clock()
		rolling = RunService.PreRender:Connect(FrameProbe.wrap("ui.components.Counter", function()
			local t = math.min((os.clock() - start) / Theme.motion.roll, 1)
			show(if t >= 1 then target else from + (target - from) * (1 - (1 - t) ^ 2))
			if t >= 1 then
				stop()
			end
		end))
	end

	local last = shown
	Vide.effect(function()
		local value = props.value()
		if value == last then
			return
		end
		if value > last then
			local jumped = value - last > math.max(math.abs(last) * JUMP, 1)
			Motion.pop(scale, if jumped then 1.2 else 1.06)
			if jumped then
				label.TextColor3 = props.flashColor or Theme.colors.gold
				Motion.tween(label, Theme.motion.flash, { TextColor3 = color })
			end
		end
		last = value
		rollTo(value)
	end)
	Vide.cleanup(stop)

	return New("Frame")(Props.forward(props, {
		Name = "Counter",
		BackgroundTransparency = 1,
		label,
	}))
end
