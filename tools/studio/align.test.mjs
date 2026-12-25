import assert from "node:assert/strict";
import { test } from "node:test";

import {
	describe,
	describeBuried,
	describeCrowded,
	describeCovered,
	describeCuts,
	describeSpills,
	findBuried,
	findCrowded,
	findCovered,
	findCuts,
	findFaults,
	findSpills,
	lastingSpills,
	read,
} from "./align.mjs";

const box = (x, y, w, h) => ({ x, y, w, h });

// The Core Quests title bar as it was: a bar 64 high, the icon 77 high and 4 px above the middle, the title's box
// 2 px short at the bottom.
const titleBar = (iconTop, iconSize, labelHeight) => ({
	items: 2,
	containers: [
		{
			path: "Modal.Window.TitleBar",
			box: box(0, 0, 780, 64),
			items: [
				{
					kind: "icon",
					path: "Modal.Window.TitleBar.Icon",
					anchor: { x: 0, y: 0.5 },
					box: box(14, iconTop, iconSize, iconSize),
					drawn: box(14, iconTop + iconSize * 0.06, iconSize * 0.9, iconSize * 0.88),
				},
				{
					kind: "text",
					path: "Modal.Window.TitleBar.Label",
					alignX: "Left",
					alignY: "Center",
					box: box(100, 0, 500, labelHeight),
					drawn: box(100, (labelHeight - 46) / 2, 200, 46),
				},
			],
		},
	],
});

test("reads what was measured, giving each item its whole path, and says so when Studio cut it off", () => {
	const text = JSON.stringify({
		containers: [{ path: "Reward.Head", items: [{ name: "Icon" }], lines: [{ name: "Lines" }] }, { path: "Hud", items: [] }],
	});
	const [head] = read(text).containers;
	assert.equal(head.items[0].path, "Reward.Head.Icon");
	assert.equal(head.lines[0].path, "Reward.Head.Lines");
	assert.throws(() => read(`{"containers":["${"x".repeat(100000)}`), /too much on the screen/);
	assert.throws(() => read("attempt to index nil"), SyntaxError);
});

test("finds the title bar's icon above the bar's middle line, and beside its title", () => {
	const result = findFaults(titleBar(32 - 38.4 - 4, 76.8, 62));
	const whys = result.faults.map((fault) => `${fault.path.split(".").at(-1)} ${fault.why}`);
	assert.deepEqual(whys.sort(), ["Icon beside TitleBar.Label", "Icon nudged in Modal.Window.TitleBar"]);
	assert.match(describe(result), /2 faults in \d+ pairs measured, 2 icons and labels in 1 containers\./);
});

test("passes the title bar with its icon and title centred", () => {
	const result = findFaults(titleBar(32 - 28.8, 57.6, 64));
	assert.deepEqual(result.faults, []);
	assert.ok(result.pairs >= 3);
});

test("leaves alone coins that fly past each other", () => {
	const coin = (x, y) => ({ kind: "icon", path: "Overlay.Root.Coins.Icon", box: box(x, y, 36, 36), drawn: box(x, y, 36, 36) });
	const flying = (path) => ({
		items: 2,
		containers: [{ path, box: box(0, 0, 1280, 720), items: [coin(100, 100), coin(150, 113)] }],
	});
	assert.equal(findFaults(flying("Overlay.Root.Coins")).faults.length, 0);
	assert.equal(findFaults(flying("Hud.Root.CoinsUnder")).faults.length, 0);
	assert.ok(findFaults(flying("Hud.Root.Row")).faults.length > 0);
});

test("leaves alone an icon over a caption, and left-aligned text across", () => {
	const measured = {
		items: 2,
		containers: [
			{
				path: "Hud.Button",
				box: box(0, 0, 72, 72),
				items: [
					{ kind: "icon", path: "Hud.Button.Icon", box: box(13, 8, 46, 46), drawn: box(13, 8, 46, 46) },
					{
						kind: "text",
						path: "Hud.Button.Label",
						alignX: "Left",
						alignY: "Center",
						box: box(0, 54, 72, 18),
						drawn: box(0, 56, 40, 14),
					},
				],
			},
		],
	};
	assert.deepEqual(findFaults(measured).faults, []);
});

// A rail button: the icon raised over its caption, whose box reaches 3 px into the icon's; a layer number in a
// corner; and a tool button whose icon is raised for a caption it doesn't have.
const button = (items) => ({ items: items.length, containers: [{ path: "Hud.Button", box: box(0, 0, 84, 76), items }] });

test("leaves alone an icon raised over its caption, and a number in a corner", () => {
	const rail = button([
		{ kind: "icon", path: "Hud.Button.Icon", anchor: { x: 0.5, y: 0.5 }, box: box(15, 6, 53, 53), drawn: box(14, 7, 54, 51) },
		{
			kind: "text",
			path: "Hud.Button.Label",
			anchor: { x: 0.5, y: 1 },
			alignX: "Center",
			alignY: "Center",
			box: box(-6, 56, 95, 23),
			drawn: box(18, 56, 47, 23),
		},
	]);
	assert.deepEqual(findFaults(rail).faults, []);
	const corner = button([
		{
			kind: "text",
			path: "Hud.Button.Number",
			anchor: { x: 1, y: 1 },
			alignX: "Right",
			alignY: "Center",
			box: box(60, 40, 40, 40),
			drawn: box(90, 40, 6, 40),
		},
	]);
	assert.deepEqual(findFaults(corner).faults, []);
});

test("finds a lone icon raised for a caption it doesn't have", () => {
	const tool = button([
		{ kind: "icon", path: "Hud.Button.Icon", anchor: { x: 0.5, y: 0.5 }, box: box(19, 30, 46, 40), drawn: box(19, 30, 46, 40) },
	]);
	tool.containers[0].items[0].box = box(19, 12, 46, 46);
	tool.containers[0].items[0].drawn = box(19, 12, 46, 46);
	const faults = findFaults(tool).faults;
	assert.equal(faults.length, 1);
	assert.equal(faults[0].axis, "y");
	assert.match(faults[0].why, /^nudged/);
});

// The Upgrade button: an arrow beside a title over what it gives.
const twoLines = (arrowTop) => {
	const line = (name, y, h) => ({
		kind: "text",
		path: `Card.Upgrade.${name}`,
		anchor: { x: 0, y: 0 },
		alignX: "Left",
		alignY: "Center",
		box: box(60, y, 180, h),
		drawn: box(60, y, 90, h),
	});
	return button([
		{ kind: "icon", path: "Card.Upgrade.Icon", anchor: { x: 0, y: 0 }, box: box(20, arrowTop, 34, 34), drawn: box(20, arrowTop, 34, 34) },
		line("Title", 10, 28),
		line("Gives", 40, 22),
	]);
};

test("takes two lines beside an icon as one block, and finds an icon off its middle", () => {
	assert.deepEqual(findFaults(twoLines(36 - 17)).faults, []);
	const high = findFaults(twoLines(34 - 17)).faults;
	assert.deepEqual(
		high.map(({ off, why }) => [off, why]),
		[[-2, "beside Upgrade.Title and Upgrade.Gives"]],
	);
	// Level with neither line, nor with the two of them.
	const higher = findFaults(twoLines(31 - 17)).faults;
	assert.deepEqual(
		higher.map(({ off, why }) => [off, why]),
		[[7, "beside Upgrade.Title"]],
	);
});

// The finale's reward: a star beside a title and what it pays, which are in a frame of their own.
const finale = (off, alignY = "Center") => {
	const measured = button([
		{ kind: "icon", path: "Reward.Head.Icon", anchor: { x: 0, y: 0 }, box: box(0, 8 + off, 60, 60), drawn: box(2, 10 + off, 56, 56) },
	]);
	measured.containers[0].path = "Reward.Head";
	measured.containers[0].lines = [
		{ kind: "lines", path: "Reward.Head.Lines", alignX: "Left", alignY, box: box(72, 0, 300, 76), drawn: box(72, 1, 180, 75) },
	];
	return measured;
};

test("finds an icon off the middle of lines that are in a frame of their own", () => {
	const passed = findFaults(finale(0));
	assert.deepEqual(passed.faults, []);
	assert.ok(passed.pairs > 0);
	for (const off of [3, 8, 17]) {
		assert.deepEqual(
			findFaults(finale(off)).faults.map((fault) => [fault.axis, fault.off, fault.why]),
			[["y", off - 0.5, "beside Head.Lines"]],
		);
	}
	// Lines that start at the top were never meant to be level with it.
	assert.equal(findFaults(finale(8, "Top")).pairs, 0);
});

test("lists the fades painted over an outline", () => {
	const measured = {
		outlines: {
			fades: 4,
			covered: [
				{ path: "Window.QuestsBox.FadeBottom", over: "Window", past: 3.04 },
				{ path: "Window.QuestsBox.FadeTop", over: "Window.Back", past: 0.3 },
			],
		},
	};
	const covered = findCovered(measured);
	assert.deepEqual(covered, [{ path: "Window.QuestsBox.FadeBottom", over: "Window", past: 3 }]);
	assert.equal(
		describeCovered(covered, measured.outlines),
		"Window.QuestsBox.FadeBottom: painted over the outline of Window, by 3 px\n1 of 4 fades painted over an outline.",
	);
});

test("lists the badges and keycaps that something is painted over", () => {
	const measured = {
		badges: {
			measured: 3,
			buried: [
				{ path: "Rail.shop.Badge", over: "Rail.codex.Face", past: 5.27 },
				{ path: "Rail.codex.Badge", over: "Rail.recore.Face", past: 0.4 },
			],
		},
	};
	const buried = findBuried(measured);
	assert.deepEqual(buried, [{ path: "Rail.shop.Badge", over: "Rail.codex.Face", past: 5.3 }]);
	assert.equal(
		describeBuried(buried, measured.badges),
		"Rail.shop.Badge: under Rail.codex.Face, by 5.3 px\n1 of 3 badges and keycaps partly hidden.",
	);
});

test("lists the outlines each edge cuts off, and lets a hair's breadth go", () => {
	const list = "Screens.Shop.Upgrades";
	const measured = {
		outlines: {
			measured: 40,
			lists: 1,
			cuts: [
				{ path: `${list}.pickaxe_power`, clip: list, edge: "left", past: 3.75 },
				{ path: `${list}.bigger_bag`, clip: list, edge: "left", past: 3.7 },
				{ path: `${list}.core_boost`, clip: list, edge: "right", past: 0.2 },
			],
		},
	};
	const cuts = findCuts(measured);
	assert.deepEqual(cuts, [
		{ clip: list, edge: "left", past: 3.8, paths: [`${list}.pickaxe_power`, `${list}.bigger_bag`] },
	]);
	assert.match(
		describeCuts(cuts, measured.outlines),
		/^Screens\.Shop\.Upgrades: cuts off 2 outlines at its left edge, by up to 3\.8 px: pickaxe_power, bigger_bag\nOutlines cut off at 1 edge, of 40 /,
	);
	assert.match(describeCuts([], measured.outlines), /^Outlines cut off at 0 edges/);
});

// The button under the layers as it was with a Recore due: a 22 high icon and two lines of words in 50, so the icon was
// pushed up over its top edge.
const foot = "Hud.DepthGauge.Charge";
const recoreDue = {
	spills: {
		measured: 31,
		found: [
			{ path: `${foot}.Words.Icon`, on: foot, ink: box(1834, 623, 34, 29), box: box(1802, 625.4, 82, 70) },
			{ path: `${foot}.Words.Label`, on: foot, ink: box(1810, 655, 66, 41.1), box: box(1802, 625.4, 82, 70) },
		],
	},
};

test("lists a word or an icon that draws past the edge of what it is on, and lets a pixel go", () => {
	const spills = findSpills(recoreDue);
	assert.deepEqual(spills, [{ path: `${foot}.Words.Icon`, on: foot, edge: "top", past: 2.4 }]);
	assert.equal(
		describeSpills(spills, recoreDue.spills),
		`${foot}.Words.Icon: 2.4 px past the top edge of ${foot}\n1 past the edge of what they are on, of 31 words and icons on something.`,
	);
	assert.match(describeSpills([], { measured: 31 }), /^0 past the edge/);
});

test("lists each edge that something is past", () => {
	const wide = { spills: { measured: 1, found: [{ path: "A.B", on: "A", ink: box(0, 10, 100, 20), box: box(5, 0, 80, 40) }] } };
	assert.deepEqual(
		findSpills(wide).map(({ edge, past }) => [edge, past]),
		[
			["left", 5],
			["right", 15],
		],
	);
});

test("lets go what is past an edge only while it pops up", () => {
	const first = findSpills(recoreDue);
	assert.deepEqual(lastingSpills(first, []), []);
	const settled = [{ ...first[0], past: 1.8 }, { path: "Coin", on: foot, edge: "top", past: 9 }];
	assert.deepEqual(lastingSpills(first, settled), [settled[0]]);
});

test("expects no centre lines among icons marked as a heap, and still lists one past an edge", () => {
	// Two of the Offline Vault's coins, one over the other.
	const coin = (x, y) => ({ kind: "icon", path: "Vault.Pile.Icon", box: box(x, y, 30, 30), drawn: box(x, y, 30, 30) });
	const pile = (heap) => ({
		items: 2,
		containers: [{ path: "Vault.Pile", box: box(0, 0, 100, 100), items: [coin(20, 52), coin(30, 20)], heap }],
	});
	assert.deepEqual(
		findFaults(pile(undefined)).faults.map((fault) => fault.axis),
		["x"],
	);
	assert.deepEqual(findFaults(pile(true)).faults, []);
	const spills = {
		measured: 1,
		found: [{ path: "Vault.Pile.Icon", on: "Vault", ink: box(-6, 20, 30, 30), box: box(0, 0, 100, 100) }],
	};
	assert.equal(findSpills({ ...pile(true), spills }).length, 1);
});

test("finds two buttons whose outlines touch, and passes two that stand apart", () => {
	const measured = {
		buttons: {
			measured: 4,
			crowded: [
				{ path: "Shop.Row.Buy", beside: "Shop.Row.BuyMax", apart: 0 },
				{ path: "Bar.Move", beside: "Bar.Clear", apart: -2.04 },
				{ path: "Settings.On", beside: "Settings.Off", apart: 2 },
			],
		},
	};
	const crowded = findCrowded(measured);
	assert.equal(
		describeCrowded(crowded, measured.buttons),
		["Shop.Row.Buy: 0 px from Shop.Row.BuyMax", "Bar.Move: runs 2 px into Bar.Clear", "2 pairs of buttons touching, of 4 buttons."].join("\n"),
	);
});
