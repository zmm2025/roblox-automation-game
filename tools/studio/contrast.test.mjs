import assert from "node:assert/strict";
import { test } from "node:test";

import { describeFaint, findFaint } from "./contrast.mjs";

const SCREEN = [0, 0, 1000, 500];
const PANEL = [
	[0, "5a35c8", 1],
	[1, "331a80", 1],
];

const paint = (more) => ({ box: [100, 100, 400, 200], clip: SCREEN, color: "ffffff", opacity: 1, group: 0, ...more });
const label = (more) => ({
	kind: "text",
	path: "Hud.Root.Card.Label",
	text: "Hello",
	color: "ffffff",
	opacity: 1,
	box: [150, 150, 100, 20],
	clip: SCREEN,
	size: 18,
	stroke: 0,
	group: 0,
	after: 1,
	...more,
});
const measure = (paints, items, groups = []) =>
	findFaint({ surfaces: [{ name: "screen", size: [1000, 500], paints, items, groups }] });

test("measures text against the panel's gradient where the text is", () => {
	const panel = paint({ stops: PANEL, angle: 90 });
	assert.equal(measure([panel], [label()]).faults.length, 0);
	const [fault] = measure([panel], [label({ color: "8a81a3" })]).faults;
	assert.equal(fault.needed, 4.5);
	// A quarter of the way down the panel, so between its two ends and nearer the top.
	assert.ok(fault.ratio > 1.9 && fault.ratio < 3.2, `${fault.ratio}`);
});

test("counts what is drawn over the panel and under the text, such as a bar's fill", () => {
	const bar = paint({ box: [140, 140, 200, 40], color: "fff27a" });
	const [fault] = measure([paint({ color: "331a80" }), bar], [label({ after: 2 })]).faults;
	assert.equal(fault.against.map((part) => Math.round(part * 255)).join(), "255,242,122");
	// The same bar beside the text is no trouble, nor is one drawn after it that a list clips away.
	const beside = paint({ ...bar, box: [300, 140, 100, 40] });
	assert.equal(measure([paint({ color: "331a80" }), beside], [label({ after: 2 })]).faults.length, 0);
	const clipped = paint({ ...bar, clip: [0, 0, 1000, 120] });
	assert.equal(measure([paint({ color: "331a80" }), clipped], [label({ after: 2 })]).faults.length, 0);
});

test("text straight over the 3D world needs its outline, or a chip behind it", () => {
	const [fault] = measure([], [label({ after: 0 })]).faults;
	assert.equal(fault.against, null);
	assert.equal(measure([], [label({ after: 0, stroke: 2, strokeColor: "150a2b" })]).faults.length, 0);
	assert.equal(measure([paint({ color: "150a2b", opacity: 0.8 })], [label()]).faults.length, 0);
	// A chip this thin lets a bright sky through.
	assert.equal(measure([paint({ color: "150a2b", opacity: 0.3 })], [label()]).faults.length, 1);
});

test("a see-through group fades the text and its fill together", () => {
	const panel = paint({ color: "331a80" });
	const tile = paint({ color: "150a2b", group: 1, box: [140, 140, 200, 40] });
	const faded = label({ after: 2, group: 1, color: "9088b0" });
	assert.equal(measure([panel, tile], [faded], [[0, 1]]).faults.length, 0);
	const [fault] = measure([panel, tile], [faded], [[0, 0.3]]).faults;
	assert.ok(fault.ratio < 2.5, `${fault.ratio}`);
});

test("leaves out what an open window covers", () => {
	const backdrop = paint({ box: SCREEN, color: "12062b", opacity: 0.6 });
	const result = measure([paint({ color: "ffffff" }), backdrop], [label()]);
	assert.deepEqual([result.faults.length, result.measured, result.covered], [0, 0, 1]);
});

test("finds the list icon's slate dot on the quest panel, and passes a cyan one", () => {
	const dot = (color) => ({
		...label({ path: "Hud.Root.Quests.Icon" }),
		kind: "shapes",
		text: undefined,
		outline: 2,
		size: 30,
		box: [150, 150, 30, 30],
		shapes: [
			{ kind: "box", x: 20, y: 25, width: 16, height: 16, rotation: 0, corner: 0.5, color: "ffc931" },
			{ kind: "box", x: 20, y: 75, width: 16, height: 16, rotation: 0, corner: 0.5, color },
		],
	});
	const panel = paint({ stops: PANEL, angle: 90 });
	const { faults } = measure([panel], [dot("59608f")]);
	assert.equal(faults.length, 1);
	assert.match(describeFaint({ faults, measured: 1, covered: 0, unread: [] }), /Quests\.Icon: icon shapes, 30 px: #59608f on #/);
	assert.equal(measure([panel], [dot("4de8ff")]).faults.length, 0);
});

test("a dark shape is found on a dark tile, and seen on a light one", () => {
	const shape = { ...label({ path: "Codex.Card.Icon", box: [150, 150, 60, 60] }), kind: "art", text: undefined, name: "coin", tint: "0c0820", size: 60 };
	assert.equal(measure([paint({ color: "2a2050" })], [{ ...shape }]).faults.length, 1);
	assert.equal(measure([paint({ color: "8f83bd" })], [{ ...shape }]).faults.length, 0);
	assert.equal(measure([paint({ color: "2a2050" })], [{ ...shape, tint: "ffffff" }]).faults.length, 0);
});

test("says the same fault in several rows once", () => {
	const rows = [1, 2, 3].map((row) => label({ path: `Shop.Row${row}.Label`, color: "331a80" }));
	const lines = describeFaint(measure([paint({ color: "331a80" })], rows)).split("\n");
	assert.equal(lines.length, 2);
	assert.match(lines[0], /and 2 more like it/);
	assert.match(lines[1], /^3 hard to see, of 3 labels/);
});

test("measures what is under a window that is nearly see-through", () => {
	const window = (more) => paint({ box: SCREEN, color: "12062b", group: 1, ...more });
	const faint = label({ color: "8a81a3" });
	const at = (opacity) => measure([paint({ color: "ffffff" }), window()], [faint], [[0, opacity]]);
	assert.deepEqual([at(0.1).faults.length, at(0.1).covered], [1, 0]);
	assert.deepEqual([at(0.95).faults.length, at(0.95).covered], [0, 1]);
	// In a group with the text, it covers the text however see-through the group is.
	const both = measure([paint({ color: "ffffff" }), window()], [{ ...faint, group: 1 }], [[0, 0.1]]);
	assert.equal(both.covered, 1);
});

test("lists what a picture could be hiding, and words that are partly rich text", () => {
	const panel = paint({ color: "331a80" });
	const picture = (box) => paint({ box, color: "000000", picture: true });
	const under = measure([panel, picture([100, 100, 400, 200])], [label({ color: "331a80" })]);
	assert.deepEqual([under.faults.length, under.measured, under.unread.length], [0, 0, 1]);
	assert.match(describeFaint(under), /Hud\.Root\.Card\.Label: not measured, as it is under a picture/);
	// One over the end of it leaves the rest to be measured.
	assert.equal(measure([panel, picture([230, 100, 100, 100])], [label({ color: "331a80" })]).faults.length, 1);
	const rich = measure([panel], [label({ rich: true })]);
	assert.deepEqual([rich.measured, rich.unread.length], [1, 1]);
});

test("measures an outline by how much of it shows", () => {
	const gold = paint({ color: "ffc931" });
	const outlined = (strokeOpacity) => label({ stroke: 3, strokeColor: "150a2b", strokeOpacity });
	assert.equal(measure([gold], [outlined(1)]).faults.length, 0);
	assert.equal(measure([gold], [outlined(0.1)]).faults.length, 1);
});
