import assert from "node:assert/strict";
import { test } from "node:test";

import { contrast, fromHex, judgeText } from "./contrast/colour.mjs";
import { drawArt, drawShapes, judgeIcon } from "./contrast/icons.mjs";
import { parse } from "./contrast/luau.mjs";
import { checkContrast, compareUnread } from "./ui-contrast.mjs";

const PANEL = [fromHex("5A35C8"), fromHex("331A80")];

// A small UI of its own: a label component, and one screen that uses it.
const read = (screen) => {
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
		["src/client/ui/Motion.luau", "return {}"],
		[
			"src/client/ui/Screen.luau",
			`local Motion = require("./Motion")
local New = require("./New")
local Shape = require("./Shape")
local Theme = require("./Theme")
${screen}`,
		],
	]);
	return checkContrast(sources);
};
const check = (screen) => read(screen).pairs;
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

test("text needs 4.5 to 1, and large or outlined text 3 to 1", () => {
	const gold = [fromHex("FFE95C"), fromHex("FFA51F")];
	const white = [1, 1, 1];
	assert.deepEqual(judgeText({ color: white, size: 18, behind: PANEL }).needed, 4.5);
	assert.deepEqual(judgeText({ color: white, size: 24, behind: PANEL }).needed, 3);
	assert.deepEqual(judgeText({ color: white, size: 18, stroke: 1.5, behind: PANEL }).needed, 3);
	assert.ok(judgeText({ color: white, size: 18, stroke: 1.5, behind: gold }).ratio < 3);
	assert.equal(judgeText({ color: white, size: 18, behind: null }).against, null);
});

test("a thick outline carries words only where the words or the outline stand out from what is behind", () => {
	const gold = [fromHex("FFE95C"), fromHex("FFA51F")];
	const outlined = (color, behind) => judgeText({ color: fromHex(color), size: 26, stroke: 2.4, behind });
	const isSeen = ({ ratio, needed }) => ratio >= needed;
	assert.ok(isSeen(outlined("FFFFFF", gold)));
	assert.ok(isSeen(outlined("FFFFFF", null)));
	// Purple words and their dark outline are both lost on a purple panel.
	assert.ok(!isSeen(outlined("9B4DFF", PANEL)));
	assert.ok(isSeen(outlined("EBDBFF", PANEL)));
	// And words as dark as their outline are lost anywhere.
	assert.ok(!isSeen(outlined("241052", gold)));
});

test("works out what a label is on from the code, at both ends of the gradient", () => {
	assert.deepEqual(failing(check(on("Theme.fills.panel", words("Theme.colors.white")))), []);
	const [fault] = failing(check(on("Theme.fills.panel", words("Theme.colors.dim"))));
	assert.equal(fault.where, "src/client/ui/Screen.luau:11");
	assert.deepEqual(fault.against, PANEL[0]);
	assert.equal(failing(check(on("Theme.fills.gold", words("Theme.colors.white")))).length, 1);
});

test("measures every colour a loop makes from a list, and not only the first", () => {
	const list = `local children = {}
	for _, hex in { "FFFFFF", "CFC2F2", "5A5173" } do
		table.insert(children, ${words("Color3.fromHex(hex)")})
	end`;
	const faults = failing(check(on("Theme.fills.panel", "children", list)));
	assert.deepEqual(faults.map(({ colour }) => colour), [fromHex("5A5173")]);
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

const reasons = (screen) => read(screen).unread.map(({ why }) => why);
const seen = (screen) => assert.deepEqual({ failing: failing(check(screen)), unread: reasons(screen) }, { failing: [], unread: [] });

test("what the code can't show is listed with its line, not passed over", () => {
	const label = (props) => on("Theme.fills.panel", `New("TextLabel")({ BackgroundTransparency = 1, TextSize = 18, ${props} })`);
	const white = "TextColor3 = Theme.colors.white";
	seen(label(`Text = "Hello", ${white}`));
	// Words from the server are measured like any others.
	seen(label(`Text = workspace.Words.Value, ${white}`));
	assert.deepEqual(reasons(label(`Text = "Hello", TextColor3 = workspace.Paint.Value`)), ["its colour isn't in the code"]);
	assert.deepEqual(reasons(label(`Text = "Hello", RichText = true, ${white}`)), ["rich text can have colours of its own"]);
	assert.deepEqual(reasons(label(`Text = "Hello", ${white}, TextTransparency = workspace.Fade.Value`)), ["how see-through it is isn't in the code"]);
	assert.deepEqual(
		reasons(label(`Text = "Hello", ${white}, New("UIStroke")({ Thickness = 2, Color = workspace.Paint.Value })`)),
		["its outline isn't in the code"],
	);
	assert.deepEqual(reasons(on("workspace.Fill.Value", words("Theme.colors.white"))), ["what it is on isn't in the code"]);
	assert.deepEqual(reasons(`local label = Instance.new("TextLabel")\nreturn label`), ["made with Instance.new"]);
	assert.deepEqual(reasons(`${words("Theme.colors.white")}\nreturn 1`), ["the code doesn't show where on the screen it goes"]);
	const [place] = read(`local function newTag()\n\tlocal label = Instance.new("TextLabel")\n\treturn label\nend\nreturn newTag`).unread;
	assert.equal(`${place.file}:${place.line}: ${place.title}`, "src/client/ui/Screen.luau:6: newTag: TextLabel");
});

test("a place is let through by the list only once, and the list can't hold more than there is", () => {
	const place = (line) => ({ file: "a.luau", line, title: "tag: TextLabel", why: "" });
	const list = [{ file: "a.luau", places: ["tag: TextLabel"], why: "white on black" }];
	const { listed, missing, gone } = compareUnread([place(3), place(9)], list);
	assert.deepEqual([listed.length, missing.length, gone.length], [1, 1, 0]);
	assert.equal(listed[0].reason, "white on black");
	assert.equal(compareUnread([], list).gone.length, 1);
});

test("a loop over a list that the code doesn't show leaves what it colours unknown", () => {
	const chips = `for _, color in workspace:GetChildren() do table.insert(chips, ${words("color")}) end`;
	assert.deepEqual(reasons(on("Theme.fills.panel", "chips", `local chips = {}\n${chips}`)), ["its colour isn't in the code"]);
	const known = chips.replace("workspace:GetChildren()", "{ Theme.colors.white, Theme.colors.dim }");
	assert.equal(failing(check(on("Theme.fills.panel", "chips", `local chips = {}\n${known}`))).length, 1);
});

test("follows a colour that is moved from one to another", () => {
	const moved = (color) =>
		on("Theme.fills.panel", `New("TextLabel")({ BackgroundTransparency = 1, Text = "Hello", TextSize = 18, Motion.animate({ TextColor3 = function() return ${color} end }) })`);
	seen(moved("Theme.colors.white"));
	assert.equal(failing(check(moved("Theme.colors.dim"))).length, 1);
	const later = `return function()
	local label = ${words("Theme.colors.white")}
	label.TextColor3 = workspace.Paint.Value
	return New("ScreenGui")({ New("Frame")({ BackgroundColor3 = Theme.colors.ink, label }) })
end`;
	assert.deepEqual(reasons(later), ["later code gives it another colour"]);
});

test("see-through words and outlines are measured as what is left of them", () => {
	seen(on("Theme.fills.panel", words("Theme.colors.white", "TextTransparency = 0.2")));
	assert.equal(failing(check(on("Theme.fills.panel", words("Theme.colors.white", "TextTransparency = 0.8")))).length, 1);
	const outlined = (more) => on("Theme.fills.gold", words("Theme.colors.white", `New("UIStroke")({ Thickness = 3, Color = Theme.colors.ink, ${more} })`));
	seen(outlined(""));
	assert.equal(failing(check(outlined("Transparency = 0.8"))).length, 1);
	assert.equal(failing(check(outlined("Transparency = 1"))).length, 1);
});

test("words over a bar beside them are measured on the bar too, where they can be over it", () => {
	const bar = (more) => `New("Frame")({ BackgroundColor3 = Theme.colors.white, ${more} }), ${words("Theme.colors.white", "Size = UDim2.fromScale(1, 1)")}`;
	assert.equal(failing(check(on("Theme.fills.panel", bar("Size = UDim2.fromScale(0.5, 1)")))).length, 1);
	const fill = `Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, New("Frame")({ BackgroundColor3 = Theme.colors.white })`;
	assert.equal(failing(check(on("Theme.fills.panel", bar(fill)))).length, 1);
	// One whose colour the code doesn't show is listed.
	const unknown = bar("Size = UDim2.fromScale(0.5, 1)").replace("Theme.colors.white,", "workspace.Paint.Value,");
	assert.deepEqual(reasons(on("Theme.fills.panel", unknown)), ["what it is on isn't in the code"]);
	// Under the words' row, on top of them, or never there with them.
	seen(on("Theme.fills.panel", bar("Size = UDim2.new(1, 0, 0, 4), Position = UDim2.fromScale(0, 1)")));
	seen(on("Theme.fills.panel", bar("ZIndex = 2")));
	seen(on("Theme.fills.panel", `New("UIListLayout")({}), ${bar("Size = UDim2.fromScale(1, 1)")}`));
	const never = `New("Frame")({ BackgroundColor3 = Theme.colors.white, Visible = function() return not open() end }), ${words("Theme.colors.white", "Visible = open")}`;
	seen(on("Theme.fills.panel", never));
});

test("a question with parts that aren't known goes both ways", () => {
	const color = "if props.a and props.b and Theme.colors then Theme.colors.white else Theme.colors.dim";
	assert.equal(failing(check(on("Theme.fills.panel", words(color)).replace("function()", "function(props)"))).length, 1);
});

test("gives up on a colour with too many ways to it, and lists the place", () => {
	const names = Array.from({ length: 12 }, (_, i) => `v${i}`);
	const more = names.map((name, i) => `local ${name} = if props.q${i} then ${i} elseif props.r${i} then ${i + 20} else ${i + 40}`).join("\n");
	const screen = on("Theme.fills.panel", words(`Color3.fromRGB(${names.join(" + ")}, 0, 0)`), more).replace("function()", "function(props)");
	assert.deepEqual(reasons(screen), ["its colour isn't in the code"]);
});
