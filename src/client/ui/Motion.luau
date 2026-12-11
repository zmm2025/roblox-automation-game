--!strict
-- Animations. They run on TweenService, so nothing costs anything once it has stopped moving. All of them respect the
-- player's reduced motion setting.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require("./Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)

local Motion = {}

-- Moves properties to new values.
function Motion.tween(instance: Instance, info: TweenInfo, goal: { [string]: any })
	if GuiService.ReducedMotionEnabled then
		for property, value in goal do
			(instance :: any)[property] = value
		end
		return
	end
	TweenService:Create(instance, info, goal):Play()
end

-- A Vide action that keeps properties animated towards sources: Motion.animate({ Size = function() ... end }, info)
function Motion.animate(goals: { [string]: () -> any }, info: TweenInfo | () -> TweenInfo): any
	return Vide.action(function(instance)
		for property, goal in goals do
			local started = false
			Vide.effect(function()
				local value = goal()
				if started then
					Motion.tween(instance, if type(info) == "function" then info() else info, { [property] = value })
				else
					(instance :: any)[property] = value
					started = true
				end
			end)
		end
	end)
end

-- Bumps a UIScale up and lets it settle back to 1.
function Motion.pop(scale: UIScale, peak: number)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local grow = TweenService:Create(scale, Theme.motion.pop, { Scale = peak })
	grow.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			TweenService:Create(scale, Theme.motion.settle, { Scale = 1 }):Play()
		end
	end)
	grow:Play()
end

-- A Vide action that pops a UIScale whenever `trigger` changes.
function Motion.popWhen(trigger: () -> any, peak: number): any
	return Vide.action(function(instance)
		local last: any = nil
		local started = false
		Vide.effect(function()
			local value = trigger()
			if started and value ~= last then
				Motion.pop(instance :: UIScale, peak)
			end
			last = value
			started = true
		end)
	end)
end

-- A Vide action that swells a UIScale gently in and out while `active` is true.
function Motion.breathe(active: () -> boolean, size: number): any
	return Vide.action(function(instance)
		Vide.effect(function()
			if not active() or GuiService.ReducedMotionEnabled then
				return
			end
			local loop = TweenService:Create(instance, Theme.motion.breathe, { Scale = size })
			loop:Play()
			Vide.cleanup(function()
				loop:Cancel();
				(instance :: UIScale).Scale = 1
			end)
		end)
	end)
end

-- Follows `active`, but stays true for a while after it goes false. For hiding something once it has finished leaving.
function Motion.linger(active: () -> boolean, seconds: number): () -> boolean
	local shown = Vide.source(active())
	Vide.effect(function()
		if active() then
			shown(true)
			return
		end
		local waiting = true
		task.delay(seconds, function()
			if waiting then
				shown(false)
			end
		end)
		Vide.cleanup(function()
			waiting = false
		end)
	end)
	return shown
end

return Motion
