import assert from "node:assert/strict";
import { test } from "node:test";

import { findClips } from "./ui-clips.mjs";

test("finds a bare ScrollingFrame however it is made", () => {
	const source = `New("ScrollingFrame")({
New "ScrollingFrame" {
local made = Instance.new('ScrollingFrame')
New(if long then "ScrollingFrame" else "Frame")({
Instance.new([[ScrollingFrame]])
Instance.new([=[ScrollingFrame]=])
Instance.new(\`ScrollingFrame\`)`;
	assert.deepEqual(
		findClips(source).map(({ line, what, reason }) => [line, what, reason]),
		[1, 2, 3, 4, 5, 6, 7].map((line) => [line, "ScrollingFrame", null]),
	);
});

test("leaves alone types, comments and asking what something is", () => {
	const source = `local grid: ScrollingFrame? = nil
-- A "ScrollingFrame" clips.
if at:IsA("ScrollingFrame") then
local list = root:FindFirstChildOfClass("ScrollingFrame")
if at.ClassName == "ScrollingFrame" then`;
	assert.deepEqual(findClips(source), []);
});

test("finds a CanvasGroup and anything set to clip", () => {
	const source = `New("CanvasGroup")({
local group = Instance.new('CanvasGroup')
return New(if locked then "CanvasGroup" else "Frame")({
gui.ClipsDescendants = true
	ClipsDescendants = true,
New("Frame")({ ClipsDescendants = true })
	ClipsDescendants = props.clips,
	ClipsDescendants = function()
	["ClipsDescendants"] = true,
button.ClipsDescendants=true`;
	const group = "CanvasGroup";
	const clips = "ClipsDescendants";
	assert.deepEqual(
		findClips(source).map(({ what, reason }) => [what, reason]),
		[group, group, group, clips, clips, clips, clips, clips, clips, clips].map((what) => [what, null]),
	);
});

test("leaves alone clipping that is off, read or compared, and a CanvasGroup's type", () => {
	const source = `gui.ClipsDescendants = false
	ClipsDescendants = false,
New("Frame")({ ClipsDescendants = false })
if at ~= object and at.ClipsDescendants then
local same = at.ClipsDescendants == true
local content: CanvasGroup? = nil
if at:IsA("CanvasGroup") then
-- gui.ClipsDescendants = true`;
	assert.deepEqual(findClips(source), []);
});

test("allows a CanvasGroup or a clipping frame that says why", () => {
	const source = `-- clip: as big as the screen
New("CanvasGroup")({
	ClipsDescendants = true, -- clip: a picture, with no outline in it`;
	assert.deepEqual(findClips(source), [
		{ line: 2, what: "CanvasGroup", reason: "as big as the screen" },
		{ line: 3, what: "ClipsDescendants", reason: "a picture, with no outline in it" },
	]);
});

test("allows one that says why, on its line or the line above, but not an empty reason", () => {
	const source = `-- clip: nothing in it has an outline
New("ScrollingFrame")({
})
New("ScrollingFrame")({ -- clip: a map that fills the screen
-- clip:
New("ScrollingFrame")({`;
	assert.deepEqual(findClips(source), [
		{ line: 2, what: "ScrollingFrame", reason: "nothing in it has an outline" },
		{ line: 4, what: "ScrollingFrame", reason: "a map that fills the screen" },
		{ line: 6, what: "ScrollingFrame", reason: null },
	]);
});
