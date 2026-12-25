// Answers one question for every script here: is a running Studio a test's own, or on the owner's screen?
//
// Tests run Studio on a hidden desktop (see window.ps1). The owner opens Studio on the ordinary one, at any time, and
// no script may restart it, drive it or stop it. This file, desktop.ps1 and native.ps1 need nothing else from this folder,
// because the shared copy of lock.mjs keeps copies of them beside it.

import { execFile } from "node:child_process";
import { readFileSync } from "node:fs";

// Read once and carried along, because the hold process goes on asking after the worktree it came from is gone. It is
// handed to PowerShell in these environment variables.
const SCRIPT = readFileSync(new URL("./desktop.ps1", import.meta.url), "utf8");
const NATIVE = readFileSync(new URL("./native.ps1", import.meta.url), "utf8");
const RUN_SCRIPT =
	". ([scriptblock]::Create($env:STUDIO_NATIVE_SCRIPT)); & ([scriptblock]::Create($env:STUDIO_DESKTOP_SCRIPT))";
// The answer takes under a second, but a busy PC can take many times as long to start PowerShell.
const WAIT_MS = 60000;

export const OWNER_LINE = "Studio is on the owner's screen: left alone";
/** The exit code of a command that did nothing because Studio is the owner's. */
export const OWNER_EXIT_CODE = 4;

/** Thrown instead of touching a Studio that is the owner's, or that may be. */
export class LeftAloneError extends Error {
	exitCode = OWNER_EXIT_CODE;

	constructor(message = OWNER_LINE) {
		super(message);
	}
}

/**
 * Every Studio running: { hidden, owners }, two lists of { pid, answers }. A Studio that can't be placed is listed with
 * the owner's. `answers` is null unless it was asked for; then it is true or false for whether Studio's window answers
 * Windows, and null for a Studio without a window. Throws LeftAloneError if Windows could not be asked.
 */
export async function findStudios({ answers = false } = {}) {
	const args = ["-NoProfile", "-NonInteractive", "-Command", answers ? `${RUN_SCRIPT} -Answers` : RUN_SCRIPT];
	const env = { ...process.env, STUDIO_NATIVE_SCRIPT: NATIVE, STUDIO_DESKTOP_SCRIPT: SCRIPT };
	const text = await new Promise((resolve, reject) => {
		execFile("powershell.exe", args, { env, windowsHide: true, timeout: WAIT_MS }, (error, stdout, stderr) => {
			// PowerShell can print an error and still exit with 0.
			if (!error && !stderr) return resolve(stdout);
			const reason = (stderr || error.message).trim().split(/\r?\n/)[0];
			reject(new LeftAloneError(`Could not tell whose screen Studio is on, so it was left alone: ${reason}`));
		});
	});
	const found = { hidden: [], owners: [] };
	for (const [, pid, whose, state] of text.matchAll(/^(\d+) (\w+)(?: (\w+))?/gm)) {
		const answer = { answering: true, hung: false }[state] ?? null;
		found[whose === "hidden" ? "hidden" : "owners"].push({ pid: Number(pid), answers: answer });
	}
	return found;
}

/** Throws LeftAloneError if any Studio is on the owner's screen. Otherwise resolves to the Studios running. */
export async function leaveOwnersStudioAlone() {
	const found = await findStudios();
	if (found.owners.length > 0) throw new LeftAloneError();
	return found;
}
