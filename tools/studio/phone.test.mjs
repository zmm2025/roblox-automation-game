import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { describePhone, findPhoneFaults, lastingFaults, measureScript } from "./phone.mjs";

const box = (left, top, wide, tall) => ({ left, top, right: left + wide, bottom: top + tall });
const button = (path, drawn, touch, more) => ({ path, gui: "Hud", order: 1, box: drawn, seen: drawn, touch, ...more });
const measured = (parts) => ({ width: 667, height: 375, texts: [], buttons: [], objects: [], ...parts });
const kinds = (parts) => findPhoneFaults(measured(parts)).map((fault) => fault.kind);

test("counts the area round a small button, and not only what is drawn", () => {
	const go = box(300, 10, 40, 22);
	assert.deepEqual(kinds({ buttons: [button("Hud.Go", go)] }), ["SMALLBTN"]);
	assert.deepEqual(kinds({ buttons: [button("Hud.Go", go, box(298, 0, 44, 44))] }), []);
	assert.deepEqual(kinds({ buttons: [button("Hud.Go", go, box(298, 4, 44, 34))] }), ["SMALLBTN"]);
	// 49 design pixels at 0.9.
	assert.deepEqual(kinds({ buttons: [button("Hud.Gear", box(600, 10, 44.1, 43.9))] }), []);
});

test("finds an area reaching over another button, but not over the card it is in or the backdrop", () => {
	const pause = button("Hud.Card.Pause", box(300, 100, 80, 32), box(300, 94, 80, 44));
	const near = button("Hud.Card.Close", box(385, 100, 50, 50));
	const card = button("Hud.Card", box(280, 80, 200, 90));
	const backdrop = button("Hud.Backdrop", box(0, 0, 667, 375));
	assert.deepEqual(kinds({ buttons: [pause, near, card, backdrop] }), []);
	const over = button("Hud.Card.Up", box(300, 50, 80, 48));
	assert.deepEqual(kinds({ buttons: [pause, over] }), ["COVERS"]);
});

test("finds an area that is under another ScreenGui's button, or over one", () => {
	const go = button("Hud.Go", box(300, 10, 40, 22), box(298, 0, 44, 44));
	// All of it under a notice, and then only its edge.
	const notice = (drawn) => button("Overlay.Tip", drawn, undefined, { gui: "Overlay", order: 2 });
	assert.deepEqual(kinds({ buttons: [go, notice(box(200, 0, 200, 50))] }), ["UNDER"]);
	assert.deepEqual(kinds({ buttons: [go, notice(box(200, 36, 200, 50))] }), ["UNDER"]);
	assert.deepEqual(kinds({ buttons: [go, notice(box(200, 50, 200, 50))] }), []);
	const world = button("World.Sign", box(290, 36, 60, 60), undefined, { gui: "World", order: 0 });
	assert.deepEqual(kinds({ buttons: [go, world] }), ["COVERS"]);
	// A panel is open over the HUD: neither is in the other's way.
	const shop = button("Shop.Buy", box(300, 40, 60, 30), box(300, 30, 60, 44), { gui: "Shop", order: 3 });
	assert.deepEqual(kinds({ buttons: [go, shop] }), ["UNDER", "COVERS"]);
	assert.deepEqual(kinds({ buttons: [go, shop], backs: [{ gui: "Shop", order: 3 }] }), []);
});

test("finds two areas over each other, once", () => {
	const first = button("Hud.Move", box(100, 100, 30, 44), box(93, 100, 44, 44));
	const second = button("Hud.Undo", box(140, 100, 30, 44), box(133, 100, 44, 44));
	const faults = findPhoneFaults(measured({ buttons: [first, second] }));
	assert.deepEqual(faults, [{ kind: "SHARED", path: "Hud.Move", text: "shares 4.0x44.0 with Hud.Undo" }]);
	const clear = button("Hud.Undo", box(144, 100, 30, 44), box(137, 100, 44, 44));
	assert.deepEqual(kinds({ buttons: [first, clear] }), []);
});

test("finds an area past the end of its list, and one for a button that is scrolled out of it", () => {
	const clip = box(0, 60, 400, 250);
	const buy = (drawn, seen, touch) => button("Shop.List.Buy", drawn, touch, { clip, seen });
	// Whole, and its area runs past the end of the list: only 40 of its 44 points take touches.
	const last = buy(box(300, 270, 90, 38), box(300, 270, 90, 38), box(300, 270, 90, 44));
	assert.deepEqual(kinds({ buttons: [last] }), ["SMALLBTN", "PASTLIST"]);
	// Wholly below the end, with the area it had before that was put right.
	const hidden = buy(box(300, 311.2, 90, 38), box(300, 311.2, 90, -1.2), box(300, 305.2, 90, 44));
	assert.deepEqual(kinds({ buttons: [hidden] }), ["PASTLIST"]);
	// Two thirds of it in sight: its area ends with the list.
	const partly = buy(box(300, 285, 90, 38), box(300, 285, 90, 25), box(300, 282, 90, 28));
	assert.deepEqual(kinds({ buttons: [partly] }), []);
	// Mostly out of sight, with none.
	assert.deepEqual(kinds({ buttons: [buy(box(300, 300, 90, 38), box(300, 300, 90, 10))] }), []);
});

test("finds small and cut off words", () => {
	const text = (size, fits = true) => ({ path: "Shop.Label", text: "Next: 2 ore", size, fits });
	assert.deepEqual(kinds({ texts: [text(10.8), text(11), text(12.6), text(12.6, false)] }), ["SMALLTEXT", "CUT"]);
});

test("names only the outermost thing over an edge", () => {
	const object = (path, seen) => ({ path, seen });
	const objects = [
		object("Hud.Card", box(600, 10, 80, 20)),
		object("Hud.Card.Label", box(620, 10, 60, 20)),
		object("Hud.Other", box(10, 10, 60, 20)),
	];
	const faults = findPhoneFaults(measured({ objects }));
	assert.deepEqual(
		faults.map((fault) => fault.path),
		["Hud.Card"],
	);
	assert.match(describePhone(faults, measured({ objects })), /OFFEDGE 600,10 80x20 Hud\.Card\n1 fault, /);
});

test("leaves out what was only passing through", () => {
	const off = (text) => ({ kind: "OFFEDGE", path: "Hud.Coin", text });
	const small = { kind: "SMALLBTN", path: "Hud.Go", text: "40x22" };
	assert.deepEqual(lastingFaults([off("-15,300"), small], [off("-3,280"), { ...small, text: "40x23" }]), [
		{ ...small, text: "40x23" },
	]);
	assert.deepEqual(lastingFaults([off("-15,300")], [off("-15,300")]), [off("-15,300")]);
	assert.deepEqual(lastingFaults([], [small]), []);
});

test("the script Studio runs takes the size", () => {
	const script = readFileSync(new URL("./phone.luau", import.meta.url), "utf8");
	assert.match(measureScript(script, [780, 360]), /local WIDTH, HEIGHT = 780, 360/);
});
