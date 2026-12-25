--!strict
-- What the button that builds a floor again says.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NumberFormat = require(ReplicatedStorage.Shared.util.NumberFormat)
local Strings = require(ReplicatedStorage.Shared.content.Strings)
local Text = require(ReplicatedStorage.Shared.util.Text)

type Rebuild = { price: number, changes: number, left: number, next: number?, waitsFor: number? }

return function(rebuild: Rebuild): string
	local words = Strings.build.rebuild
	local cash, left = NumberFormat.cash(rebuild.price), NumberFormat.cash(rebuild.left)
	if rebuild.next then
		return Text.fill(words.next, { cash = NumberFormat.cash(rebuild.next) })
	elseif rebuild.waitsFor then
		return Text.fill(words.waitsFor, { floor = rebuild.waitsFor })
	elseif rebuild.price <= 0 then
		-- What was in the way may pay back more than what goes down costs.
		return if rebuild.left > 0 then Text.fill(words.partialFree, { left = left }) else words.free
	elseif rebuild.left > 0 then
		return Text.fill(words.partial, { cash = cash, left = left })
	end
	return Text.fill(words.price, { cash = cash })
end
