// Starts and stops the Roblox Studio process, and watches it for hangs.
//
// A place is never closed from inside Studio: closing can bring up Studio's "Save changes?" prompt, and a close request
// that met that prompt has hung Studio and frozen the whole PC with it. To switch places or to end, Studio's process
// tree is killed and Studio is started again. The place files are built from source, so nothing is lost.

import { execFile, spawnSync } from "node:child_process";
import { appendFileSync, rmSync } from "node:fs";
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

/** How long Studio may go without answering Windows before it counts as hung. */
export const HANG_MS = 20000;
const POLL_MS = 4000;
// A ping normally comes back in a twentieth of a second. One still out after this long counts as silence.
const PING_GRACE_MS = 3000;
const PING_TIMEOUT_MS = 8000;
// A Studio that has just started is busy loading its place and may answer nothing for a while, most of all on a busy
// PC. It is not watched until it has had this long.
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

/**
 * Asks Studio a trivial question through a client. Resolves to false only when Studio stayed silent: any answer, even
 * an error, shows that its main thread is alive. Pass the id of the Studio to ask, or nothing to skip the question.
 */
export async function pingStudio(client, studioId) {
	if (!client || !studioId) return true;
	try {
		await client.tool("get_studio_state", { studio_id: studioId }, PING_TIMEOUT_MS);
		return true;
	} catch (error) {
		return error.timedOut !== true;
	}
}

/**
 * Watches for a hung Studio. Studio counts as hung while its window does not answer Windows, or while it leaves a ping
 * unanswered. A Studio frozen while idle still looks fine to Windows, and one waiting on a dialog still answers
 * Windows, so the ping is the check that catches those. After HANG_MS of that without a break, kills Studio, frees the
 * lock and calls onHang with a description, once. Returns a function that stops watching. The timer does not keep the
 * process alive. A Studio that answers again before HANG_MS is up is left alone: it is slow, not hung. A Studio that
 * hung and then vanished was killed by another command: that ends this watch too, but leaves the lock alone, because
 * the other command may be the lock's holder starting Studio again.
 *
 * A Studio that has just started is given START_MS to load before it is watched. A start is seen as a process id that
 * was not there at the last look. Pass fresh: true when the Studio about to be watched is known to be new.
 *
 * ping resolves to false when Studio stayed silent (see pingStudio). Without one, only the window is watched.
 */
export function watchForHang(
	onHang,
	{
		ping = null,
		hangMs = HANG_MS,
		pollMs = POLL_MS,
		graceMs = PING_GRACE_MS,
		startMs = START_MS,
		fresh = false,
		hungPids = () => studioPidsAsync(true),
		allPids = () => studioPidsAsync(false),
		kill = killStudio,
		record = recordHang,
	} = {},
) {
	let hungSince = null;
	let busy = false;
	let stopped = false;

	// The Studios seen at the last look, and until when a new one is left to load.
	let known = null;
	let loadingUntil = fresh ? Date.now() + startMs : 0;

	// When the oldest ping still without an answer was sent.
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
					if (answered) silentSince = null;
				},
				() => {
					pinging = false;
					silentSince = null;
				},
			);
	};

	const timer = setInterval(async () => {
		if (busy || stopped) return;
		busy = true;
		try {
			const running = await allPids();
			if (stopped) return;
			if (known !== null && running.some((pid) => !known.has(pid))) loadingUntil = Date.now() + startMs;
			known = new Set(running);
			if (Date.now() < loadingUntil && running.length > 0) {
				hungSince = null;
				silentSince = null;
				return;
			}

			sendPing();
			const frozen = await hungPids();
			if (stopped) return;
			const silent = silentSince !== null && Date.now() - silentSince >= graceMs;
			if (frozen.length === 0 && !silent) {
				// Several commands can be watching at once. The one that loses the race to kill still has to end.
				const killedElsewhere = hungSince !== null && running.length === 0;
				hungSince = null;
				if (killedElsewhere && !stopped) {
					stopped = true;
					clearInterval(timer);
					onHang(record("Studio stopped responding and another command killed it.", { free: false }));
				}
				return;
			}
			hungSince ??= Date.now();
			if (Date.now() - hungSince < hangMs) return;
			stopped = true;
			clearInterval(timer);
			const seconds = Math.round((Date.now() - hungSince) / 1000);
			const who = frozen.length > 0 ? `Studio (pid ${frozen.join(", ")})` : "Studio";
			const how = frozen.length > 0 ? "stopped responding" : "did not answer a ping";
			await Promise.resolve(kill()).catch(() => {});
			onHang(record(`${who} ${how} for ${seconds} s and was killed.`));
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
