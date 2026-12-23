import assert from "node:assert/strict";
import { test } from "node:test";

import { findNudges } from "./ui-offsets.mjs";

test("finds an icon nudged off the line it is centred on", () => {
	const source = `Icon({
	name = "list",
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 14, 0.5, -4),
})`;
	assert.deepEqual(findNudges(source), [{ line: 4, component: "Icon", axis: "y", offset: "-4", reason: null }]);
});

test("allows a centred one, an edge one, and a nudge that says why", () => {
	const source = `Label({
	Text = "a",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	Badge({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, 4) }),
})
IconButton({
	AnchorPoint = Vector2.new(0.5, 0.5),
	-- offset: overhangs the corner on purpose
	Position = UDim2.new(0.5, 6, 0.5, 0),
})`;
	const nudges = findNudges(source);
	assert.equal(nudges.length, 1);
	assert.equal(nudges[0].reason, "overhangs the corner on purpose");
});

test("reads a position given by a function and an offset given by a sum", () => {
	const source = `KeyHint({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = function()
		return UDim2.new(0.5, size * 0.1, 0, 0)
	end,
	Size = UDim2.fromOffset(10, 10),
})`;
	assert.deepEqual(findNudges(source), [
		{ line: 4, component: "KeyHint", axis: "x", offset: "size * 0.1", reason: null },
	]);
});

test("finds a label put a little off the middle by its scale", () => {
	const source = `Label({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.45),
})`;
	assert.deepEqual(findNudges(source), [{ line: 3, component: "Label", axis: "y", offset: "scale 0.45", reason: null }]);
});
