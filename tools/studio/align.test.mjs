import assert from "node:assert/strict";
import { test } from "node:test";

import { describe, findFaults } from "./align.mjs";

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
