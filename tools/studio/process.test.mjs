// Tests for the hang watchdog. Studio itself is stood in for, so these run anywhere. Time is Node's mock clock, so a
// busy computer can't make a poll late and change what the watchdog sees.

import assert from "node:assert/strict";
import { afterEach, beforeEach, mock, test } from "node:test";

import { LeftAloneError } from "./desktop.mjs";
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

/**
 * Starts a watch on a stand-in for Studio: one Studio (pid 1) running on a quiet PC, whose window is asked about on
 * every poll. hungPids says which hidden Studios do not answer Windows. seen counts what the watch did.
 */
function watch(hungPids, options = {}) {
	const seen = { kills: 0, records: [], freed: [], hangs: [], lists: 0, windows: 0 };
	const { allPids = async () => [1], ...rest } = options;
	const stop = watchForHang((what) => seen.hangs.push(what), {
		hangMs: 60,
		busyHangMs: 180,
		pollMs: 10,
		graceMs: 20,
		lookMs: 30,
		windowMs: 0,
		confirmMs: 10,
		find: async () => {
			seen.windows += 1;
			const hung = await hungPids();
			const hidden = hung.length > 0 ? hung.map((pid) => ({ pid, answers: false })) : [{ pid: 1, answers: true }];
			return { hidden, owners: [] };
		},
		allPids: () => {
			seen.lists += 1;
			return allPids();
		},
		alive: () => true,
		markedAt: () => -1e9,
		meter: () => () => 0,
		kill: () => (seen.kills += 1),
		record: (what, { free = true } = {}) => {
			seen.records.push(what);
			seen.freed.push(free);
			return what;
		},
		...rest,
	});
	return { seen, stop };
}

const never = () => new Promise(() => {});

/** What Windows says of one hidden Studio: true, false, or null for a Studio without a window. */
const hiddenStudio = (answers) => async () => ({ hidden: [{ pid: 1, answers }], owners: [] });
const ownersStudio = async () => ({ hidden: [], owners: [{ pid: 9, answers: false }] });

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

test("a Studio that hung and was killed by another command ends this watch too, without a second kill, and leaves the lock alone", async () => {
	// The other command may be the lock's holder starting Studio again, so the lock is not this watch's to free.
	let running = [7];
	const { seen, stop } = watch(async () => running, {
		allPids: async () => running,
		alive: (pid) => running.includes(pid),
	});
	await wait(30);
	running = [];
	await wait(100);
	stop();
	assert.equal(seen.kills, 0);
	assert.equal(seen.hangs.length, 1);
	assert.match(seen.hangs[0], /another command killed it/);
	assert.deepEqual(seen.freed, [false]);
});

test("a watch that finds Studio already gone when it goes to kill it leaves the lock alone", async () => {
	const { seen, stop } = watch(async () => [7], { kill: () => 0 });
	await wait(250);
	stop();
	assert.equal(seen.hangs.length, 1);
	assert.match(seen.hangs[0], /another command killed it/);
	assert.deepEqual(seen.freed, [false]);
});

test("a Studio that has just started is left to load, then watched like any other", async () => {
	// Studio 1 is replaced by Studio 2, and Studio 2 never answers.
	let running = [1];
	const { seen, stop } = watch(async () => (running[0] === 2 ? [2] : []), {
		startMs: 200,
		allPids: async () => running,
		alive: (pid) => running.includes(pid),
	});
	await wait(25);
	running = [2];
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

test("a Studio that was just told to start a playtest gets the same time, whichever watch hears of it", async () => {
	// The mark is a file every watcher reads, so the one that did not start the playtest leaves Studio alone too.
	let marked = -1e9;
	const { seen, stop } = watch(async () => [1], { ping: never, startMs: 200, markedAt: () => marked });
	await wait(40);
	marked = Date.now();
	await wait(190);
	assert.equal(seen.kills, 0);
	await wait(120);
	stop();
	assert.equal(seen.kills, 1);
});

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

test("while Studio answers its pings, processes are listed once and its window is never asked about", async () => {
	const { seen, stop } = watch(async () => [], { ping: async () => true });
	await wait(400);
	stop();
	assert.equal(seen.lists, 1);
	assert.equal(seen.windows, 0);
});

test("a silent Studio's window is not asked about before half the short time is up", async () => {
	const { seen, stop } = watch(async () => [1], { ping: never });
	await wait(50);
	assert.equal(seen.windows, 0);
	await wait(100);
	stop();
	assert.equal(seen.kills, 1);
	assert.equal(seen.lists, 1);
	assert.ok(seen.windows >= 2, "asked at least twice before the kill");
});

/** Watches a silent Studio with one set of answers from Windows. Resolves to how long after the start it was killed. */
async function killedAfter(find, options = {}) {
	const { seen, stop } = watch(null, { ping: never, find, ...options });
	const from = Date.now();
	while (seen.kills === 0 && Date.now() - from < 600) await wait(1);
	stop();
	return seen.kills === 0 ? null : Date.now() - from;
}
const BUSY = { meter: () => () => 0.97 };

test("a silent Studio that Windows calls hung twice gets the short time, and never less than the busy time on a busy PC", async () => {
	// It counts as silent about 30 after the start: the first poll at 10, and 20 of grace.
	const quiet = await killedAfter(hiddenStudio(false));
	const loaded = await killedAfter(hiddenStudio(false), BUSY);
	assert.ok(quiet >= 90 && quiet <= 110, `quiet: ${quiet}`);
	assert.ok(loaded >= 210 && loaded <= 230, `busy: ${loaded}`);
});

test("one hung answer from Windows proves nothing: only two in a row count", async () => {
	// Every second answer is hung, so there are never two in a row, and Studio gets as long as one that answers.
	for (const [options, least] of [[{}, 210], [BUSY, 390]]) {
		let asked = 0;
		const after = await killedAfter(() => hiddenStudio(asked++ % 2 === 1)(), options);
		assert.ok(after >= least && after <= least + 20, `killed after ${after}`);
	}
});

test("the two hung answers have to be far enough apart", async () => {
	const times = [];
	const find = () => {
		times.push(Date.now());
		return hiddenStudio(false)();
	};
	const after = await killedAfter(find, { confirmMs: 50 });
	assert.ok(times[1] - times[0] >= 50, `asked at ${times}`);
	assert.ok(after >= times[1]);
});

test("a Studio that has just started keeps its time to load, whatever Windows says", async () => {
	const after = await killedAfter(hiddenStudio(false), { fresh: true, startMs: 200 });
	assert.ok(after >= 260, `killed after ${after}`);
});

test("a silent Studio whose window still answers Windows gets three times as long, and longest on a busy PC", async () => {
	const quiet = watch(null, { ping: never, find: hiddenStudio(true) });
	const loaded = watch(null, { ping: never, find: hiddenStudio(true), meter: () => () => 0.97 });
	await wait(180);
	assert.equal(quiet.seen.kills, 0);
	await wait(60);
	assert.equal(quiet.seen.kills, 1);
	assert.match(quiet.seen.hangs[0], /its window: still responding/);
	await wait(130);
	assert.equal(loaded.seen.kills, 0);
	await wait(60);
	quiet.stop();
	loaded.stop();
	assert.equal(loaded.seen.kills, 1);
});

test("a silent Studio whose window freezes later is killed when Windows says so", async () => {
	let answers = true;
	const { seen, stop } = watch(null, { ping: never, find: () => hiddenStudio(answers)(), windowMs: 20 });
	await wait(110);
	assert.equal(seen.kills, 0);
	answers = false;
	await wait(40);
	stop();
	assert.equal(seen.kills, 1);
});

test("a Studio on the owner's screen is never killed, and the lock stays", async () => {
	for (const ping of [never, async () => null, null]) {
		const { seen, stop } = watch(null, { ping, find: ownersStudio, startMs: 50, markedAt: () => -1e9 });
		await wait(500);
		stop();
		assert.equal(seen.kills, 0);
		assert.deepEqual(seen.hangs, []);
		assert.ok(seen.records.length <= 1 && seen.freed.every((freed) => !freed), "said so once at most");
	}
});

test("a Studio is not killed either when whose it is can't be told", async () => {
	const cannotTell = async () => {
		throw new LeftAloneError("no answer");
	};
	const asking = watch(null, { ping: never, find: cannotTell });
	const killing = watch(async () => [1], { ping: never, kill: cannotTell });
	await wait(500);
	asking.stop();
	killing.stop();
	assert.equal(asking.seen.kills, 0);
	assert.deepEqual([...asking.seen.hangs, ...killing.seen.hangs], []);
	assert.ok([...asking.seen.freed, ...killing.seen.freed].every((freed) => !freed));
});

test("a command hears of it when the owner's Studio takes the place of the one it was using", async () => {
	let running = [1];
	let told = 0;
	const { seen, stop } = watch(null, {
		ping: never,
		find: ownersStudio,
		onOwner: () => (told += 1),
		allPids: async () => running,
		alive: (pid) => running.includes(pid),
	});
	await wait(30);
	running = [9];
	await wait(30);
	assert.equal(told, 1);
	await wait(300);
	stop();
	assert.equal(told, 1);
	assert.equal(seen.kills, 0);
	assert.deepEqual(seen.hangs, []);
});

test("a command hears of it too when the owner's Studio was there before the watch first looked", async () => {
	let told = 0;
	const { seen, stop } = watch(null, { ping: never, find: ownersStudio, onOwner: () => (told += 1), allPids: async () => [9] });
	await wait(30);
	stop();
	assert.equal(told, 1);
	assert.equal(seen.kills, 0);
});

test("with no Studio connected to ping, the window is what is watched", async () => {
	const { seen, stop } = watch(async () => [7], { ping: async () => null });
	await wait(250);
	stop();
	assert.equal(seen.kills, 1);
	assert.match(seen.hangs[0], /pid 7\) stopped responding/);
});

test("the window of a Studio that cannot be pinged is asked about only now and then", async () => {
	const { seen, stop } = watch(async () => [], { ping: async () => null, windowMs: 100 });
	await wait(350);
	stop();
	assert.ok(seen.windows >= 3 && seen.windows <= 4, `asked ${seen.windows} times`);
});

test("on a PC with its processors busy a silent Studio Windows can say nothing of gets longer, up to a limit", async () => {
	const quiet = watch(null, { ping: never, find: hiddenStudio(null) });
	const loaded = watch(null, { ping: never, find: hiddenStudio(null), meter: () => () => 0.97 });
	await wait(150);
	assert.equal(quiet.seen.kills, 1);
	assert.equal(loaded.seen.kills, 0);
	await wait(120);
	quiet.stop();
	loaded.stop();
	assert.equal(loaded.seen.kills, 1);
	assert.match(loaded.seen.hangs[0], /processors 97% busy/);
	assert.deepEqual(loaded.seen.freed, [true]);
});

test("a Studio on a busy PC that answers within the longer time is left alone", async () => {
	let silent = true;
	const { seen, stop } = watch(async () => [], {
		ping: () => (silent ? never() : Promise.resolve(true)),
		meter: () => () => 0.97,
	});
	await wait(150);
	// The ping that was out never comes back. The connection is still fine, so the next poll's ping is what answers.
	silent = false;
	stop();
	const again = watch(async () => [], { ping: async () => true, meter: () => () => 0.97 });
	await wait(300);
	again.stop();
	assert.equal(seen.kills, 0);
	assert.equal(again.seen.kills, 0);
});

test("a Studio nobody saw start is found once it answers, and is not given time to load when it hangs later", async () => {
	let running = [];
	let answers = true;
	const { seen, stop } = watch(async () => [], {
		startMs: 50,
		allPids: async () => running,
		alive: (pid) => running.includes(pid),
		ping: () => (running.length === 0 ? Promise.resolve(null) : answers ? Promise.resolve(true) : never()),
	});
	await wait(20);
	running = [5];
	await wait(150);
	assert.ok(seen.lists >= 2 && seen.lists <= 3, `listed ${seen.lists} times`);
	answers = false;
	await wait(70);
	assert.equal(seen.kills, 0);
	await wait(150);
	stop();
	assert.equal(seen.kills, 1);
});
