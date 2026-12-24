import assert from "node:assert/strict";
import { test } from "node:test";

import { contrast, fromHex, judgeText } from "./contrast/colour.mjs";
import { drawArt, drawShapes, judgeIcon } from "./contrast/icons.mjs";
import { parse } from "./contrast/luau.mjs";
import { checkContrast } from "./ui-contrast.mjs";

const PANEL = [fromHex("5A35C8"), fromHex("331A80")];

// A small UI of its own: a label component, and one screen that uses it.
const check = (screen) => {
	const sources = new Map([
		[
			"src/client/ui/Theme.luau",
			`local function hex(code: string): Color3
	return Color3.fromHex(code)
end
return {
	colors = { white = hex("FFFFFF"), muted = hex("CFC2F2"), dim = hex("5A5173"), ink = hex("150A2B") },
	fills = { panel = { top = hex("5A35C8"), bottom = hex("331A80") }, gold = { top = hex("FFE95C"), bottom = hex("FFA51F") } },
}`,
		],
		[
			"src/client/ui/New.luau",
			"return function(class) return function(props) return props end end",
		],
		["src/client/ui/Shape.luau", "return { fill = function(fill) return nil end }"],
		[
			"src/client/ui/Screen.luau",
			`local New = require("./New")
local Shape = require("./Shape")
local Theme = require("./Theme")
${screen}`,
		],
	]);
	return checkContrast(sources).pairs;
};
const words = (color, more = "") =>
	`New("TextLabel")({ BackgroundTransparency = 1, Text = "Hello", TextSize = 18, TextColor3 = ${color}, ${more} })`;
const on = (fill, inside, more = "") => `return function()
	${more}
	return New("ScreenGui")({
		New("Frame")({
			BackgroundColor3 = Color3.new(1, 1, 1),
			Shape.fill(${fill}),
			${inside},
		}),
	})
end`;
const failing = (pairs) => pairs.filter((pair) => pair.ratio < pair.needed);

test("measures contrast as WCAG does", () => {
	assert.equal(contrast([0, 0, 0], [1, 1, 1]), 21);
	assert.equal(contrast(fromHex("777777"), [1, 1, 1]).toFixed(2), "4.48");
});

test("text needs 4.5 to 1, large or outlined text 3 to 1, and a thick outline is what it is seen against", () => {
	const gold = [fromHex("FFE95C"), fromHex("FFA51F")];
	const white = [1, 1, 1];
	assert.deepEqual(judgeText({ color: white, size: 18, behind: PANEL }).needed, 4.5);
	assert.deepEqual(judgeText({ color: white, size: 24, behind: PANEL }).needed, 3);
	assert.deepEqual(judgeText({ color: white, size: 18, stroke: 1.5, behind: PANEL }).needed, 3);
	assert.ok(judgeText({ color: white, size: 18, stroke: 1.5, behind: gold }).ratio < 3);
	assert.equal(judgeText({ color: white, size: 18, stroke: 2, behind: gold }).against, "outline");
	assert.equal(judgeText({ color: white, size: 18, behind: null }).against, "world");
});

test("works out what a label is on from the code, at both ends of the gradient", () => {
	assert.deepEqual(failing(check(on("Theme.fills.panel", words("Theme.colors.white")))), []);
	const [fault] = failing(check(on("Theme.fills.panel", words("Theme.colors.dim"))));
	assert.equal(fault.where, "src/client/ui/Screen.luau:10");
	assert.deepEqual(fault.against, PANEL[0]);
	assert.equal(failing(check(on("Theme.fills.gold", words("Theme.colors.white")))).length, 1);
});

test("a colour that goes with a fill is not measured on the other one", () => {
	const both = (color) => `return function(props)
	return New("ScreenGui")({
		New("Frame")({
			BackgroundColor3 = if props.owned() then Theme.colors.ink else Theme.colors.white,
			${words(color)},
		}),
	})
end`;
	assert.deepEqual(failing(check(both("if props.owned() then Theme.colors.white else Theme.colors.ink"))), []);
	assert.equal(failing(check(both("if props.owned() then Theme.colors.ink else Theme.colors.white"))).length, 2);
});

test("text straight over the world needs an outline", () => {
	const bare = (more) => `return function() return New("ScreenGui")({ ${words("Theme.colors.white", more)} }) end`;
	assert.equal(failing(check(bare(""))).length, 1);
	assert.deepEqual(failing(check(bare(`New("UIStroke")({ Thickness = 2, Color = Theme.colors.ink })`))), []);
});

test("a comment that says why lets a pair through, and keeps it on the list", () => {
	const why = words("\n-- contrast: shown for a moment\nTheme.colors.dim");
	const [fault] = failing(check(on("Theme.fills.panel", why)));
	assert.equal(fault.reason, "shown for a moment");
	assert.equal(failing(check(on("Theme.fills.panel", words("Theme.colors.dim"))))[0].reason, null);
});

test("an outline carries an icon's mark only where the outline itself is seen", () => {
	const mark = (color) => drawShapes([{ kind: "box", x: 50, y: 50, width: 40, height: 40, rotation: 0, corner: 0.5, color: fromHex(color) }], 2);
	// White on a bright green button, by its outline.
	assert.deepEqual(judgeIcon(mark("FFFFFF"), [fromHex("8BFF6E"), fromHex("1FC84E")]), []);
	// The list icon's slate dot on a purple panel: the outline is as dark as the panel.
	assert.equal(judgeIcon(mark("59608F"), PANEL).length, 1);
	assert.deepEqual(judgeIcon(mark("4DE8FF"), PANEL), []);
	// Over the world only an outline will do, and a thin one isn't enough.
	assert.deepEqual(judgeIcon(mark("FFFFFF"), null), []);
	assert.equal(judgeIcon({ ...mark("FFFFFF"), outline: 1 }, null).length, 1);
});

test("art with a dark outline right round passes on any panel, unless a tint drowns it", () => {
	assert.deepEqual(judgeIcon(drawArt("coin"), PANEL), []);
	assert.equal(judgeIcon(drawArt("coin", fromHex("0c0820")), [fromHex("2a2050")]).length, 1);
	assert.deepEqual(judgeIcon(drawArt("coin", fromHex("0c0820")), [fromHex("8F83BD")]), []);
});

test("reads the Luau the game is written in", () => {
	const source = "--!strict\nlocal a: { [string]: number }? = nil\nlocal b = `{if a then a.x else `{1}`} px`\nfor i, v in a do continue end\nreturn b :: any";
	assert.equal(parse(source, "a.luau").body.length, 4);
	assert.throws(() => parse("local = 3", "a.luau"));
});
