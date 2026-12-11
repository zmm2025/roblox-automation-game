--!strict
-- The 3D models under assets/models, by name.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local models = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Models")

local Assets = {}

function Assets.has(name: string): boolean
	return models:FindFirstChild(name) ~= nil
end

--- Returns a new copy, with no parent.
function Assets.model(name: string): Model
	local model = models:FindFirstChild(name)
	if not model then
		error(`There is no model called "{name}".`, 2)
	end
	return model:Clone() :: Model
end

return Assets
