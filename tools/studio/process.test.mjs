// Tests for the hang watchdog. Studio itself is stood in for, so these run anywhere. Time is Node's mock clock, so a
// busy computer can't make a poll late and change what the watchdog sees.

import assert from "node:assert/strict";
import { afterEach, beforeEach, mock, test } from "node:test";

import { watchForHang } from "./process.mjs";

beforeEach(() => mock.timers.enable({ apis: ["setInterval", "setTimeout", "Date"], now: 0 }));
afterEach(() => mock.timers.reset());

/** A pause on the mock clock, for the stand-ins for Studio. */
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/** Moves the mock clock on a millisecond at a time, letting the watchdog's awaits finish after each step. */
async function wait(ms) {
	for (let passed = 0; passed < ms; passed++) {
		mock.timers.tick(1);
		await new Promise((resolve) => setImmediate(resolve));
	}
}

function watch(hungPids, options = {}) {
	const seen = { kills: 0, records: [], freed: [], hangs: [] };
	const stop = watchForHang((what) => seen.hangs.push(what), {
		hangMs: 60,
		pollMs: 10,
		graceMs: 20,
		hungPids,
		allPids: async () => [1],
		kill: () => (seen.kills += 1),
		record: (what, { free = true } = {}) => {
			seen.records.push(what);
			seen.freed.push(free);
			return what;
		},
		...options,
	});
	return { seen, stop };
}
test("a Studio that keeps answering is left alone", async () => {
	const { seen, stop } = watch(async () => []);
	await wait(150);
	stop();
	assert.equal(seen.kills, 0);
	assert.deepEqual(seen.hangs, []);
});

test("a Studio that stops answering for the whole time is killed once, and the hang is recorded", async () => {
	const { seen, stop } = watch(async () => [4242]);
	await wait(250);
	stop();
	assert.equal(seen.kills, 1);
	assert.equal(seen.hangs.length, 1);
	assert.match(seen.hangs[0], /pid 4242/);
	assert.deepEqual(seen.records, seen.hangs);
	assert.deepEqual(seen.freed, [true]);
});

test("a Studio that is only slow for a moment is not killed", async () => {
	let polls = 0;
	// Not answering for three polls out of every six: never for the whole time in a row.
	const { seen, stop } = watch(async () => (polls++ % 6 < 3 ? [7] : []));
	await wait(300);
	stop();
	assert.equal(seen.kills, 0);
});

test("stopping the watch before the time is up prevents the kill", async () => {
	const { seen, stop } = watch(async () => [7]);
	await wait(30);
	stop();
	await wait(150);
	assert.equal(seen.kills, 0);
});

test("a Studio that hung and was killed by another watcher still ends this one, without a second kill", async () => {
	let polls = 0;
	const { seen, stop } = watch(async () => (polls++ < 2 ? [7] : []), { allPids: async () => [] });
	await wait(150);
	stop();
	assert.equal(seen.kills, 0);
	assert.equal(seen.hangs.length, 1);
	assert.match(seen.hangs[0], /another command killed it/);
});

test("a kill by another command leaves the lock alone, because that command may be the holder restarting Studio", async () => {
	let polls = 0;
	const { seen, stop } = watch(async () => (polls++ < 2 ? [7] : []), { allPids: async () => [] });
	await wait(150);
	stop();
	assert.deepEqual(seen.freed, [false]);
});

test("a Studio that has just started is left to load, then watched like any other", async () => {
	// Studio 1 is replaced by Studio 2 on the third look, and Studio 2 never answers.
	let looks = 0;
	const { seen, stop } = watch(async () => [2], {
		startMs: 200,
		allPids: async () => (looks++ < 2 ? [1] : [2]),
		hungPids: async () => (looks > 2 ? [2] : []),
	});
	await wait(180);
	assert.equal(seen.kills, 0);
	await wait(200);
	stop();
	assert.equal(seen.kills, 1);
	assert.deepEqual(seen.freed, [true]);
});

test("a watch told its Studio is new gives it the same time to load", async () => {
	const { seen, stop } = watch(async () => [7], { startMs: 200, fresh: true });
	await wait(180);
	assert.equal(seen.kills, 0);
	await wait(200);
	stop();
	assert.equal(seen.kills, 1);
});

const never = () => new Promise(() => {});

test("a Studio whose window looks fine but that leaves pings unanswered is killed", async () => {
	const { seen, stop } = watch(async () => [], { ping: never });
	await wait(250);
	stop();
	assert.equal(seen.kills, 1);
	assert.match(seen.hangs[0], /did not answer a ping/);
});

test("a ping that times out counts as silence too, and pinging goes on", async () => {
	let pings = 0;
	const { seen, stop } = watch(async () => [], {
		ping: async () => {
			pings++;
			await sleep(15);
			return false;
		},
	});
	await wait(250);
	stop();
	assert.equal(seen.kills, 1);
	assert.ok(pings > 1);
});

test("a Studio that answers its pings is left alone, even when an answer is slow now and then", async () => {
	let pings = 0;
	const { seen, stop } = watch(async () => [], {
		ping: async () => {
			await sleep(pings++ % 3 === 0 ? 45 : 1);
			return true;
		},
	});
	await wait(400);
	stop();
	assert.equal(seen.kills, 0);
});
