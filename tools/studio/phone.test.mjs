import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { describePhone, findPhoneFaults, lastingFaults, measureScript } from "./phone.mjs";

const box = (left, top, wide, tall) => ({ left, top, right: left + wide, bottom: top + tall });
const button = (path, drawn, touch) => ({ path, gui: "Hud", box: drawn, seen: drawn, touch });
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
