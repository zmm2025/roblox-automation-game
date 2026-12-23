import assert from "node:assert/strict";
import { test } from "node:test";

import { findBareScrollers } from "./ui-clips.mjs";

test("finds a bare ScrollingFrame however it is made", () => {
	const source = `New("ScrollingFrame")({
New "ScrollingFrame" {
local made = Instance.new('ScrollingFrame')
New(if long then "ScrollingFrame" else "Frame")({
Instance.new([[ScrollingFrame]])
Instance.new([=[ScrollingFrame]=])
Instance.new(\`ScrollingFrame\`)`;
	assert.deepEqual(
		findBareScrollers(source).map(({ line, reason }) => [line, reason]),
		[1, 2, 3, 4, 5, 6, 7].map((line) => [line, null]),
	);
});

test("leaves alone types, comments and asking what something is", () => {
	const source = `local grid: ScrollingFrame? = nil
-- A "ScrollingFrame" clips.
if at:IsA("ScrollingFrame") then
local list = root:FindFirstChildOfClass("ScrollingFrame")
if at.ClassName == "ScrollingFrame" then`;
	assert.deepEqual(findBareScrollers(source), []);
});

test("allows one that says why, on its line or the line above, but not an empty reason", () => {
	const source = `-- clip: nothing in it has an outline
New("ScrollingFrame")({
})
New("ScrollingFrame")({ -- clip: a map that fills the screen
-- clip:
New("ScrollingFrame")({`;
	assert.deepEqual(findBareScrollers(source), [
		{ line: 2, reason: "nothing in it has an outline" },
		{ line: 4, reason: "a map that fills the screen" },
		{ line: 6, reason: null },
	]);
});
