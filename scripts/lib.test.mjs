import assert from "node:assert/strict";
import test from "node:test";

import { download } from "./lib.mjs";

/** Something that fails so many times before it works, and what was waited for meanwhile. */
function flaky(failures) {
	const waited = [];
	let calls = 0;
	const attempt = () => {
		calls += 1;
		if (calls <= failures) throw new Error(`no connection (${calls}).`);
		return "done";
	};
	return { attempt, waited, calls: () => calls, options: { waits: [1, 2], wait: (seconds) => waited.push(seconds) } };
}

test("a download that works is done once", () => {
	const one = flaky(0);
	assert.equal(download("It", one.attempt, one.options), "done");
	assert.equal(one.calls(), 1);
	assert.deepEqual(one.waited, []);
});

test("a download that fails is tried again, after a longer wait each time", () => {
	const one = flaky(2);
	assert.equal(download("It", one.attempt, one.options), "done");
	assert.deepEqual(one.waited, [1, 2]);
});

test("a download that never works fails with its own error", () => {
	const one = flaky(9);
	assert.throws(() => download("It", one.attempt, one.options), /no connection \(3\)/);
	assert.equal(one.calls(), 3);
});
