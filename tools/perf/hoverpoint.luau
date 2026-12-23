-- Where to put the mouse so that it is on a machine, in a Studio playtest, for a capture of its hover card:
--   node tools/studio/cli.mjs exec --dm Client --file tools/perf/hoverpoint.luau
-- Prints "x y" in the pixels that cli's "mouse move" takes: the Forge or Crafter in view that is nearest the middle.

local GuiService = game:GetService("GuiService")

local camera = workspace.CurrentCamera
local middle = camera.ViewportSize / 2
local best, bestDistance: Vector2?, number = nil, math.huge
for _, model in workspace:GetDescendants() do
	if model:IsA("Model") and (model.Name == "forge" or model.Name == "assembler") then
		local seen, isInView = camera:WorldToViewportPoint(model:GetPivot().Position + Vector3.yAxis * 3)
		local distance = (Vector2.new(seen.X, seen.Y) - middle).Magnitude
		if isInView and seen.Z < 90 and distance > 60 and distance < bestDistance then
			best, bestDistance = Vector2.new(seen.X, seen.Y) - GuiService:GetGuiInset(), distance
		end
	end
end
assert(best, "no Forge or Crafter is in view")
return `{best.X // 1} {best.Y // 1}`
