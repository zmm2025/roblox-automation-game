--!strict
-- What a tap on a layer's button does, and so what the button says and whether it can be pressed. Pure, so that it can
-- be tested. LayerButton does it.
--   LayerRule.tap(2, { current = 1, deepest = 3, away = false }) --> "go"

export type Where = {
	-- How deep the player is, wherever they are: 1 on the Top Level too.
	current: number,
	-- The deepest layer they have opened.
	deepest: number,
	-- Whether they are anywhere but their own mine: on the Top Level, a public ledge or someone else's plot.
	away: boolean,
	-- The layer they can break through to now, and the one that stays shut until they Recore.
	ready: number?,
	recore: number?,
}

-- "here" and "locked" do nothing.
export type Tap = "breakThrough" | "recore" | "locked" | "here" | "go"

local LayerRule = {}

function LayerRule.tap(number: number, where: Where): Tap
	if number == where.ready then
		return "breakThrough"
	elseif number == where.recore then
		return "recore"
	elseif number > where.deepest then
		return "locked"
	end
	-- Away from home every open layer is somewhere to go, also the one that is as deep as they are.
	return if number == where.current and not where.away then "here" else "go"
end

return LayerRule
