// Starts and stops the Roblox Studio process, and watches it for hangs.
//
// A place is never closed from inside Studio: closing can bring up Studio's "Save changes?" prompt, and a close request
// that met that prompt has hung Studio and frozen the whole PC with it. To switch places or to end, Studio's process
// tree is killed and Studio is started again. The place files are built from source, so nothing is lost.
//
// Only a hidden Studio, one that tests started, is ever killed here. A Studio on the owner's screen is stopped by
// nothing but the owner's own button (scripts/dev-open.mjs --show).

import { execFile, spawnSync } from "node:child_process";
import { appendFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { StudioError, sleep } from "./client.mjs";
import { LeftAloneError, findStudios, leaveOwnersStudioAlone } from "./desktop.mjs";

const IMAGE = "RobloxStudioBeta.exe";
const WINDOW_SCRIPT = fileURLToPath(new URL("./window.ps1", import.meta.url));
const AUDIO_SCRIPT = fileURLToPath(new URL("./audio.ps1", import.meta.url));

/** The lock that shares Studio between sessions (see lock.mjs), and the record of hangs beside it. */
export const LOCK_DIR = path.join(os.tmpdir(), "deepbelt-studio.lock");
export const HANG_LOG = path.join(os.tmpdir(), "deepbelt-studio-hangs.log");
// A file whose time says when Studio was last told to do something that keeps it silent for a while: to start, or to
// start a playtest. Every watcher reads it, so the one in the hold process hears of it too.
const LOADING_MARK = path.join(os.tmpdir(), "deepbelt-studio.loading");

/** How long Studio may stay silent before it counts as hung. */
export const HANG_MS = 20000;
// On a PC whose processors are all busy, a healthy Studio waits its turn and can be silent for longer than HANG_MS.
// So while the processors are at least BUSY_LOAD busy, Studio gets this long instead.
export const BUSY_HANG_MS = 60000;
// Windows is asked too, from halfway through HANG_MS. If Studio's window still answers Windows, Studio is slow or
// waiting on something, not frozen, and gets this many times as long.
const ANSWERING_FACTOR = { quiet: 3, busy: 2 };
// On a PC short of processor time Windows calls a healthy Studio hung now and then. So that only counts when Windows
// says it twice in a row, at least this long apart. Said once, Studio is treated as if its window had answered.
const CONFIRM_MS = 5000;
const BUSY_LOAD = 0.85;
const POLL_MS = 4000;
// A ping normally comes back in a twentieth of a second. One still out after this long counts as silence.
const PING_GRACE_MS = 3000;
const PING_TIMEOUT_MS = 15000;
// Listing processes starts a Windows program, which is slow on a busy PC, so it is done as seldom as possible. These
// are the shortest times between two looks for a Studio nobody has seen start, and between two looks at the window of
// a Studio that cannot be pinged.
const LOOK_MS = 15000;
const WINDOW_MS = 12000;
// A Studio that has just started, or just been told to start a playtest, is busy loading and may answer nothing for a
// while, most of all on a busy PC. It is not watched until it has had this long.
const START_MS = 60000;

/** The process ids of every Studio running, whoever it belongs to. */
export function studioPids() {
	return new Promise((resolve) => {
		const args = ["/fo", "csv", "/nh", "/fi", `imagename eq ${IMAGE}`];
		execFile("tasklist", args, { windowsHide: true }, (error, stdout) => {
			resolve(error ? [] : [...stdout.matchAll(/^"[^"]*","(\d+)"/gm)].map((match) => Number(match[1])));
		});
	});
}

/**
 * Kills Studio with its whole process tree, and waits until it is gone. Returns how many there were. Whose each one is
 * gets asked here, right before the kill, and only those are killed:
 *
 *   "tests"       the hidden ones, or none at all if one is on the owner's screen: that throws LeftAloneError
 *   "hidden"      the hidden ones, also beside the owner's, to clear away what a test started
 *   "everyone's"  all of them. Only for the owner's own button, which has to work even when whose they are can't be told
 */
export async function killStudio({ whose = "tests" } = {}) {
	const found = whose === "everyone's" ? null : await (whose === "tests" ? leaveOwnersStudioAlone() : findStudios());
	const pids = found ? found.hidden.map((studio) => studio.pid) : await studioPids();
	if (pids.length === 0) return 0;
	for (const pid of pids) {
		// Asked for by name too: a Studio that has ended since may have left its process id to another program.
		const args = ["/fi", `PID eq ${pid}`, "/fi", `IMAGENAME eq ${IMAGE}`, "/t", "/f"];
		spawnSync("taskkill", args, { stdio: "ignore", windowsHide: true });
	}
	for (let i = 0; i < 40 && pids.some(pidAlive); i++) await sleep(250);
	if (pids.some(pidAlive)) throw new StudioError("Studio would not stop.");
	return pids.length;
}

// These take a second or two, but a busy PC can take many times as long to start PowerShell.
const ANSWER_MS = 60000;

function powershell(script, args, timeoutMs) {
	const result = spawnSync(
		"powershell.exe",
		["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", script, ...args],
		{ encoding: "utf8", windowsHide: true, timeout: timeoutMs },
	);
	return { ok: result.status === 0, status: result.status, text: `${result.stdout ?? ""}${result.stderr ?? ""}`.trim() };
}

/**
 * Places Studio's window, never taking focus. "park" gives a hidden Studio's window its size again. "rescue" is for
 * the owner: it maximises the window on the main screen if it does not fit on a screen. "status" only looks.
 */
export function moveWindow(action) {
	return powershell(WINDOW_SCRIPT, [action], ANSWER_MS).text;
}

/** Mutes Studio in the Windows mixer. Returns what audio.ps1 printed. */
export function mute() {
	return powershell(AUDIO_SCRIPT, ["mute"], ANSWER_MS).text;
}

/** Unmutes Studio in the Windows mixer, waiting a while for a Studio that has not made a sound yet to show up there. */
export async function unmute() {
	for (let tries = 0; tries < 10; tries++) {
		if (tries > 0) await sleep(1000);
		if (!/^no Roblox Studio/.test(powershell(AUDIO_SCRIPT, ["unmute"], ANSWER_MS).text)) return;
	}
}

/** Resolves to the ids of the Studios whose windows did not answer Windows twice in a row, CONFIRM_MS apart. */
export async function hungStudios() {
	const hungNow = async () => {
		const { hidden, owners } = await findStudios({ answers: true });
		return [...hidden, ...owners].filter((studio) => studio.answers === false).map((studio) => studio.pid);
	};
	const first = await hungNow();
	if (first.length === 0) return [];
	await sleep(CONFIRM_MS);
	const second = await hungNow();
	return first.filter((pid) => second.includes(pid));
}

/**
 * Starts Studio on a place file, muted and hidden: on a desktop of its own, so nothing it opens reaches the screen or
 * takes focus. With `show` it starts the ordinary way instead, on screen and with its sound left alone, for the owner
 * to use.
 */
export async function launchStudio(file, { show = false } = {}) {
	markLoading();
	const args = ["launch", "-Place", path.resolve(file), ...(show ? ["-Show"] : [])];
	const started = powershell(WINDOW_SCRIPT, args, 120000);
	if (!started.ok) {
		// A hidden Studio that did not start as asked is not left running. The owner may have opened Studio meanwhile,
		// which stops a hidden one, and then that is what went wrong.
		if (!show) {
			await killStudio({ whose: "hidden" });
			await leaveOwnersStudioAlone();
		}
		const stopped = show ? "" : ", so it was stopped";
		throw new StudioError(`Could not start Studio${stopped}: ${started.text || "the launcher ran out of time"}`);
	}
	if (!show) mute();
	return started.text;
}

/**
 * Writes down a hang, and frees the Studio lock whoever holds it: for when Studio had to be killed under its holder.
 * Pass free: false when this process did not do the killing. Whoever did has freed the lock already, unless it was
 * the holder restarting Studio, whose lock must stay.
 */
export function recordHang(what, { free = true } = {}) {
	const line = `${new Date().toISOString()} ${what}`;
	try {
		appendFileSync(HANG_LOG, line + "\n");
	} catch {}
	if (free) rmSync(LOCK_DIR, { recursive: true, force: true });
	return line;
}

/** By now a silent Studio has answered or been killed, even one that was told to load just before it went silent. */
export const LONGEST_SILENCE_MS = START_MS + BUSY_HANG_MS * ANSWERING_FACTOR.busy + 2 * WINDOW_MS;

/** Tells every watcher that Studio is about to be busy loading, so that it is left alone for START_MS. */
export function markLoading() {
	try {
		writeFileSync(LOADING_MARK, new Date().toISOString());
	} catch {}
}

function loadingMarkedAt() {
	try {
		return statSync(LOADING_MARK).mtimeMs;
	} catch {
		return 0;
	}
}

/** Whether a process is still running. Asks Windows directly, without starting a program. */
function pidAlive(pid) {
	try {
		process.kill(pid, 0);
		return true;
	} catch (error) {
		return error.code === "EPERM";
	}
}

function cpuTimes() {
	let idle = 0;
	let total = 0;
	for (const cpu of os.cpus()) {
		idle += cpu.times.idle;
		for (const time of Object.values(cpu.times)) total += time;
	}
	return { idle, total };
}

/** Starts measuring. Returns a function that gives the share of processor time used since then, from 0 to 1. */
export function cpuMeter() {
	const from = cpuTimes();
	return () => {
		const now = cpuTimes();
		const total = now.total - from.total;
		return total > 0 ? 1 - (now.idle - from.idle) / total : 0;
	};
}

/**
 * Asks Studio a trivial question through a client. Resolves to true when Studio answered: any answer, even an error,
 * shows that its main thread is alive. Resolves to false when Studio stayed silent, and to null when there was no
 * Studio to ask (no client, or no id).
 */
export async function pingStudio(client, studioId) {
	if (!client || !studioId) return null;
	try {
		await client.tool("get_studio_state", { studio_id: studioId }, PING_TIMEOUT_MS);
		return true;
	} catch (error) {
		return error.timedOut !== true;
	}
}

/**
 * Watches for a hung Studio, asking two witnesses. Studio's own answer to a ping is the first: a Studio that leaves
 * one unanswered is silent. Windows is the second: whether Studio's window answers it. A Studio frozen while idle can
 * look fine to Windows for a while, one waiting on a dialog always does, and a slow one goes silent without being
 * frozen, so neither is enough alone.
 *
 * How long a silent Studio gets, without a break in the silence:
 *
 *   its window does not answer Windows either   hangMs, or busyHangMs on a busy PC
 *   Windows can't say                           the same
 *   its window still answers Windows            ANSWERING_FACTOR times that
 *
 * A window counts as not answering once Windows has said so twice in a row, confirmMs or more apart. Until then it
 * counts as answering.
 *
 * The PC is busy when its processors were at least busyLoad busy over the silence. A Studio that cannot be pinged (none
 * is connected yet, or no ping was given) has only its window to go by, under the same rule and with the same times.
 *
 * Then this kills Studio, frees the lock and calls onHang with a description, once. Returns a function that stops
 * watching. The timer does not keep the process alive. A Studio that answers again in time is left alone. A Studio
 * that hung and then vanished was killed by another command: that ends this watch too, but leaves the lock alone,
 * because the other command may be the lock's holder starting Studio again.
 *
 * A Studio on the owner's screen is never killed, however long it is silent. onOwner, if given, is called once when
 * one shows up in the place of the Studio that was watched, and ends the watch; without it the watch goes on.
 *
 * A Studio that has just started is given START_MS to load before it is watched, and so is one that was just told to
 * start a playtest. Both are announced with markLoading, which every watcher hears of. A start is also seen as a
 * process id that was not there at the last look. Pass fresh: true when the Studio about to be watched is known to be
 * new.
 *
 * While Studio answers its pings, no program is started: a ping goes over the open connection, and whether the known
 * Studio is still running is asked of Windows directly. Processes are listed only on the first look, when a known
 * Studio has gone, and when a Studio shows up that was not known.
 *
 * ping resolves to true, false or null (see pingStudio), and find to what findStudios gives.
 */
export function watchForHang(
	onHang,
	{
		onOwner = null,
		ping = null,
		hangMs = HANG_MS,
		busyHangMs = BUSY_HANG_MS,
		busyLoad = BUSY_LOAD,
		pollMs = POLL_MS,
		graceMs = PING_GRACE_MS,
		startMs = START_MS,
		lookMs = LOOK_MS,
		windowMs = WINDOW_MS,
		confirmMs = CONFIRM_MS,
		fresh = false,
		find = () => findStudios({ answers: true }),
		allPids = studioPids,
		alive = pidAlive,
		markedAt = loadingMarkedAt,
		meter = cpuMeter,
		kill = killStudio,
		record = recordHang,
	} = {},
) {
	let hungSince = null;
	let load = null;
	let busy = false;
	let stopped = false;

	// The Studios seen at the last look, when that look was, and until when a new Studio is left to load.
	let known = null;
	let lookedAt = 0;
	let loadingUntil = fresh ? Date.now() + startMs : 0;
	const look = async () => {
		const running = await allPids();
		const isFirst = known === null;
		const isNew = !isFirst && running.some((pid) => !known.has(pid));
		if (isNew) loadingUntil = Date.now() + startMs;
		known = new Set(running);
		lookedAt = Date.now();
		// At the first look the owner's Studio may have taken the place of the one the command started with already.
		if ((isFirst || isNew) && onOwner) await askWindows();
	};

	// What Windows last said of the hidden Studios, and when: which ones it calls hung, how many times in a row it has
	// called any hung, and whether every one of them answers it.
	let frozen = [];
	let hungAnswers = 0;
	let answering = false;
	let askedAt = null;
	// Resolves to false if there is nothing here to watch: a Studio is the owner's, or whose it is can't be told.
	let saidOwner = false;
	const askWindows = async () => {
		const found = await find().catch(() => null);
		askedAt = Date.now();
		if (stopped) return false;
		frozen = (found?.hidden ?? []).filter((studio) => studio.answers === false).map((studio) => studio.pid);
		hungAnswers = frozen.length > 0 ? hungAnswers + 1 : 0;
		answering = found !== null && found.hidden.length > 0 && found.hidden.every((studio) => studio.answers === true);
		if (found !== null && found.owners.length === 0) {
			saidOwner = false;
			return true;
		}
		if (found !== null && onOwner) {
			stopped = true;
			clearInterval(timer);
			onOwner();
			return false;
		}
		if (hungSince !== null && !saidOwner) {
			const why = found === null ? "whose it is could not be told" : "it is on the owner's screen";
			record(`Studio did not answer, but ${why}: left alone.`, { free: false });
			saidOwner = true;
		}
		// Not looked at again until a Studio would have had time to load.
		loadingUntil = Date.now() + startMs;
		return false;
	};

	const forgetWindows = () => {
		askedAt = null;
		hungAnswers = 0;
	};
	const isTimeToAsk = () =>
		askedAt === null || Date.now() - askedAt >= (hungAnswers === 1 ? confirmMs : Math.max(windowMs, confirmMs));

	// What the last ping came to (null when there was no Studio to ask), and when the oldest ping still without an
	// answer was sent.
	let answer;
	let silentSince = null;
	let pinging = false;
	const sendPing = () => {
		if (!ping || pinging) return;
		pinging = true;
		silentSince ??= Date.now();
		Promise.resolve()
			.then(ping)
			.then(
				(answered) => {
					pinging = false;
					answer = answered ?? null;
					if (answered !== false) silentSince = null;
				},
				() => {
					pinging = false;
					answer = null;
					silentSince = null;
				},
			);
	};

	const end = (what, options) => {
		stopped = true;
		clearInterval(timer);
		onHang(record(what, options));
	};

	const timer = setInterval(async () => {
		if (busy || stopped) return;
		busy = true;
		try {
			sendPing();
			const silent = silentSince !== null && Date.now() - silentSince >= graceMs;

			// A Studio that answers or stays silent is running, so one that is not known has to be looked for.
			const unknown = known !== null && known.size === 0 && (silent || answer === true);
			if (known === null || [...known].some((pid) => !alive(pid))) await look();
			else if (unknown && Date.now() - lookedAt >= lookMs) await look();
			if (stopped) return;

			if (known.size === 0) {
				// Several commands can be watching at once. The one that loses the race to kill still has to end.
				if (hungSince !== null) end("Studio stopped responding and another command killed it.", { free: false });
				silentSince = null;
				return;
			}
			if (Date.now() < Math.max(loadingUntil, markedAt() + startMs)) {
				hungSince = null;
				// A ping still out is counted from the end of the loading time, not from when it was sent.
				silentSince = pinging ? Date.now() : null;
				forgetWindows();
				return;
			}

			let hung = silent;
			if (!hung && (!ping || answer === null)) {
				if (isTimeToAsk() && !(await askWindows())) return;
				hung = frozen.length > 0;
			} else if (!hung) {
				forgetWindows();
			}
			if (!hung) {
				hungSince = null;
				return;
			}

			if (hungSince === null) {
				hungSince = Date.now();
				load = meter();
				// What Windows said before the silence says nothing about it.
				if (silent) forgetWindows();
			}
			// Early enough for a second answer by hangMs. Asked again now and then after that, because a Studio that still
			// answered Windows can freeze later in the silence, and one that did not can come back.
			if (silent && Date.now() - hungSince >= hangMs / 2 && isTimeToAsk() && !(await askWindows())) return;
			if (Date.now() - hungSince < hangMs) return;

			const used = load();
			const isBusy = used >= busyLoad;
			const base = isBusy ? busyHangMs : hangMs;
			const factor = isBusy ? ANSWERING_FACTOR.busy : ANSWERING_FACTOR.quiet;
			if (Date.now() - hungSince < (answering || hungAnswers === 1 ? base * factor : base)) return;

			// A ping can come back while Windows is being asked.
			if (silent && silentSince === null) return;
			const seconds = Math.round((Date.now() - hungSince) / 1000);
			const who = frozen.length > 0 ? `Studio (pid ${frozen.join(", ")})` : "Studio";
			const how = silent ? "did not answer a ping" : "stopped responding";
			const windows = frozen.length > 0 ? "not responding" : answering ? "still responding" : "unknown";
			const during = `for ${seconds} s (its window: ${windows}; processors ${Math.round(used * 100)}% busy)`;
			let killed = 1;
			try {
				killed = await kill();
			} catch (error) {
				// Whose Studio it is could not be told after all, so nothing was killed.
				if (error instanceof LeftAloneError) return;
			}
			if (stopped) return;
			if (killed === 0) end(`${who} ${how} ${during} and another command killed it.`, { free: false });
			else end(`${who} ${how} ${during} and was killed.`);
		} finally {
			busy = false;
		}
	}, pollMs);
	timer.unref();
	return () => {
		stopped = true;
		clearInterval(timer);
	};
}
