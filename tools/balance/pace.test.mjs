// Tests for how the pacing check measures a report, on small made-up ones.
import assert from "node:assert/strict";
import test from "node:test";

import { firstGoalTimes, openingClaims, openingLongest } from "./pace.mjs";
import { coverage, unused } from "./report.mjs";

/** Layers 1 and 2, a Recore, layers 1 and 2 again, and layer 3, which is only ever reached in the second run. */
const twice = {
	layers: [
		{ layer: 1, run: 1, start: 0, finish: 10 },
		{ layer: 2, run: 1, start: 10, finish: 40 },
		{ layer: 1, run: 2, start: 40, finish: 45 },
		{ layer: 2, run: 2, start: 45, finish: 145 },
		{ layer: 3, run: 2, start: 145, finish: 745 },
	],
	quests: [
		{ layer: 1, run: 1, time: 10 },
		{ layer: 2, run: 1, time: 40 },
		{ layer: 1, run: 2, time: 45 },
		{ layer: 2, run: 2, time: 145 },
		{ layer: 3, run: 2, time: 245 },
		{ layer: 3, run: 2, time: 745 },
	],
};

test("a layer first reached after a Recore still counts, and one done again doesn't", () => {
	assert.deepEqual(firstGoalTimes(twice), [10, 30, 100, 500]);
	assert.deepEqual(firstGoalTimes(twice, 2), [30, 100, 500]);
});

/** Ten seconds: nothing affordable from the 3rd to the 7th, and a card that only counts from the 6th on. */
const start = {
	quests: [{ time: 5 }, { time: 10 }],
	opening: Array.from({ length: 10 }, (_, i) => ({ time: i + 1, canBuy: i + 1 < 3 || i + 1 > 7, onlyCounts: i + 1 >= 6 })),
};

test("each gap between claims says how much of it was empty", () => {
	const rows = openingClaims(start).map(({ seconds, broke, watching, both }) => [seconds, broke, watching, both]);
	assert.deepEqual(rows, [[5, 3, 0, 0], [5, 2, 5, 2]]);
});

test("the longest empty stretch may run over a claim", () => {
	assert.deepEqual(openingLongest(start), { broke: 5, watching: 5, both: 2 });
});

const use = (key, count, why) => ({ key, group: "recipes", count, why });
const players = [
	{ persona: "active", uses: [use("old", 2), use("skipped", 0, "it is only for show"), use("new", 0)] },
	{ persona: "active", uses: [use("old", 3), use("skipped", 0, "it is only for show"), use("new", 0)] },
	{ persona: "idle", uses: [use("old", 0), use("skipped", 0, "it is only for show"), use("new", 0)] },
];

test("what a player uses adds up over their games", () => {
	assert.deepEqual(coverage(players).rows[0], ["old", "recipes", 5, 0, 0, ""]);
	assert.equal(coverage(players).rows[2].at(-1), "NEVER");
});

test("something new that nobody uses comes first, with no reason", () => {
	const { rows } = unused(players);
	assert.deepEqual(rows.map(([key]) => key), ["new", "skipped"]);
	assert.match(rows[0].at(-1), /NO REASON/);
	assert.equal(rows[1].at(-1), "it is only for show");
});
