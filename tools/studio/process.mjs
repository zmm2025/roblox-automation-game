// Starts and stops the Roblox Studio process, and watches it for hangs.
//
// A place is never closed from inside Studio: closing can bring up Studio's "Save changes?" prompt, and a close request
// that met that prompt has hung Studio and frozen the whole PC with it. To switch places or to end, Studio's process
// tree is killed and Studio is started again. The place files are built from source, so nothing is lost.

import { execFile, spawnSync } from "node:child_process";
import { appendFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { StudioError, sleep } from "./client.mjs";

const IMAGE = "RobloxStudioBeta.exe";
const WINDOW_SCRIPT = fileURLToPath(new URL("./window.ps1", import.meta.url));
const AUDIO_SCRIPT = fileURLToPath(new URL("./audio.ps1", import.meta.url));
// What window.ps1 exits with when it would not start Studio because the owner has something full-screen up.
const OWNER_BUSY_EXIT_CODE = 4;

/** The lock that shares Studio between sessions (see lock.mjs), and the record of hangs beside it. */
export const LOCK_DIR = path.join(os.tmpdir(), "deepbelt-studio.lock");
export const HANG_LOG = path.join(os.tmpdir(), "deepbelt-studio-hangs.log");
// A file whose time says when Studio was last told to do something that keeps it silent for a while: to start, or to
// start a playtest. Every watcher reads it, so the one in the hold process hears of it too.
const LOADING_MARK = path.join(os.tmpdir(), "deepbelt-studio.loading");

/** How long Studio may stay silent before it counts as hung. */
export const HANG_MS = 20000;
// On a PC whose processors are all busy, a healthy Studio waits its turn and can be silent for longer than HANG_MS.
// So while the processors are at least BUSY_LOAD busy, Studio gets this long instead. It is also the upper limit: a
// Studio that is really frozen is killed by then however busy the PC is.
export const BUSY_HANG_MS = 60000;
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

function parsePids(output) {
	return [...output.matchAll(/^"[^"]*","(\d+)"/gm)].map((match) => Number(match[1]));
}

function tasklistArgs(onlyHung) {
	const args = ["/fo", "csv", "/nh", "/fi", `imagename eq ${IMAGE}`];
	if (onlyHung) args.push("/fi", "status eq not responding");
	return args;
}

/** The process ids of every Studio running. With onlyHung, only those whose window has stopped answering Windows. */
export function studioPids({ onlyHung = false } = {}) {
	const result = spawnSync("tasklist", tasklistArgs(onlyHung), { encoding: "utf8", windowsHide: true });
	return parsePids(result.stdout ?? "");
}

function studioPidsAsync(onlyHung) {
	return new Promise((resolve) => {
		execFile("tasklist", tasklistArgs(onlyHung), { windowsHide: true }, (error, stdout) => {
			resolve(error ? [] : parsePids(stdout));
		});
	});
}

export const isRunning = () => studioPids().length > 0;

/** Kills every Studio with its whole process tree, and waits until they are gone. Returns how many there were. */
export async function killStudio() {
	const before = studioPids();
	if (before.length === 0) return 0;
	spawnSync("taskkill", ["/im", IMAGE, "/t", "/f"], { stdio: "ignore", windowsHide: true });
	for (let i = 0; i < 40 && isRunning(); i++) await sleep(250);
	if (isRunning()) throw new StudioError("Studio would not stop.");
	return before.length;
}

function powershell(script, args, timeoutMs) {
	const result = spawnSync(
		"powershell.exe",
		["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", script, ...args],
		{ encoding: "utf8", windowsHide: true, timeout: timeoutMs },
	);
	return { ok: result.status === 0, status: result.status, text: `${result.stdout ?? ""}${result.stderr ?? ""}`.trim() };
}

/**
 * Moves Studio's window: "park" puts it off every screen and "show" puts it on the main one, neither taking focus.
 * "rescue" is for the owner: it maximises the window on the main screen if it does not fit on a screen.
 */
export function moveWindow(action) {
	return powershell(WINDOW_SCRIPT, [action], 20000).text;
}

/** Mutes Studio in the Windows mixer. Returns what audio.ps1 printed. */
export function mute() {
	return powershell(AUDIO_SCRIPT, ["mute"], 20000).text;
}

/** Unmutes Studio in the Windows mixer. Returns what audio.ps1 printed. */
export function unmute() {
	return powershell(AUDIO_SCRIPT, ["unmute"], 20000).text;
}

/**
 * Starts Studio on a place file, muted, with its window parked off every screen and without taking focus. With `show`
 * it starts the ordinary way instead, on screen and with its sound left alone, for the owner to use.
 */
export function launchStudio(file, { show = false } = {}) {
	markLoading();
	const args = ["launch", "-Place", path.resolve(file), ...(show ? ["-Show"] : [])];
	const started = powershell(WINDOW_SCRIPT, args, 120000);
	// Nothing was started: the owner has something full-screen up, and a window must not land on it.
	if (started.status === OWNER_BUSY_EXIT_CODE) throw new StudioError(started.text);
	if (!started.ok) {
		// A Studio that could not be put off screen is not left on the owner's screen.
		spawnSync("taskkill", ["/im", IMAGE, "/t", "/f"], { stdio: "ignore", windowsHide: true });
		throw new StudioError(`Could not start Studio, so it was stopped: ${started.text || "the launcher ran out of time"}`);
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
 * Watches for a hung Studio. Studio counts as hung while it leaves a ping unanswered. A Studio frozen while idle still
 * looks fine to Windows, and one waiting on a dialog still answers Windows, so the ping is the check that catches
 * those. A Studio that cannot be pinged (none is connected yet, or no ping was given) counts as hung while its window
 * does not answer Windows.
 *
 * After HANG_MS of that without a break, kills Studio, frees the lock and calls onHang with a description, once. On a
 * PC whose processors were at least BUSY_LOAD busy over that time, Studio gets BUSY_HANG_MS instead, because it is
 * probably only waiting for its turn. Returns a function that stops watching. The timer does not keep the process
 * alive. A Studio that answers again in time is left alone: it is slow, not hung. A Studio that hung and then
 * vanished was killed by another command: that ends this watch too, but leaves the lock alone, because the other
 * command may be the lock's holder starting Studio again.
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
 * ping resolves to true, false or null (see pingStudio).
 */
export function watchForHang(
	onHang,
	{
		ping = null,
		hangMs = HANG_MS,
		busyHangMs = BUSY_HANG_MS,
		busyLoad = BUSY_LOAD,
		pollMs = POLL_MS,
		graceMs = PING_GRACE_MS,
		startMs = START_MS,
		lookMs = LOOK_MS,
		windowMs = WINDOW_MS,
		fresh = false,
		hungPids = () => studioPidsAsync(true),
		allPids = () => studioPidsAsync(false),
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
		if (known !== null && running.some((pid) => !known.has(pid))) loadingUntil = Date.now() + startMs;
		known = new Set(running);
		lookedAt = Date.now();
	};

	// The window of a Studio that cannot be pinged: which Studios did not answer Windows, and when that was asked.
	let frozen = [];
	let windowAt = null;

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
				windowAt = null;
				return;
			}

			let hung = silent;
			if (!hung && (!ping || answer === null)) {
				if (windowAt === null || Date.now() - windowAt >= windowMs) {
					frozen = await hungPids();
					windowAt = Date.now();
					if (stopped) return;
				}
				hung = frozen.length > 0;
			} else {
				frozen = [];
				windowAt = null;
			}
			if (!hung) {
				hungSince = null;
				return;
			}

			if (hungSince === null) {
				hungSince = Date.now();
				load = meter();
			}
			const used = load();
			if (Date.now() - hungSince < (used >= busyLoad ? busyHangMs : hangMs)) return;
			stopped = true;
			clearInterval(timer);
			const seconds = Math.round((Date.now() - hungSince) / 1000);
			const who = frozen.length > 0 ? `Studio (pid ${frozen.join(", ")})` : "Studio";
			const how = frozen.length > 0 ? "stopped responding" : "did not answer a ping";
			const during = `for ${seconds} s, with the processors ${Math.round(used * 100)}% busy,`;
			const killed = await Promise.resolve(kill()).catch(() => 1);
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
