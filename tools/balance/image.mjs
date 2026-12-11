import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { pathToFileURL } from "node:url";

import { ScriptError } from "../../scripts/lib.mjs";

const BROWSERS = [
	"C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",
	"C:/Program Files/Google/Chrome/Application/chrome.exe",
	"/usr/bin/google-chrome",
	"/usr/bin/chromium",
];

/** Turns an SVG file into a PNG beside it, twice the size. Returns the PNG's path, or the SVG's without a browser. */
export async function rasterise(svg) {
	const browser = BROWSERS.find(existsSync);
	if (!browser) return svg;
	const png = svg.replace(/\.svg$/, ".png");
	const [, width, height] = readFileSync(svg, "utf8").match(/width="(\d+)" height="(\d+)"/);
	// Without a profile of its own, it hands the job to a browser that is already open.
	const profile = mkdtempSync(path.join(os.tmpdir(), "balance-"));
	const args = ["--headless", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=2"];
	args.push(`--user-data-dir=${profile}`, `--window-size=${width},${height}`, `--screenshot=${png}`, pathToFileURL(svg).href);
	rmSync(png, { force: true });
	try {
		spawnSync(browser, args, { stdio: "ignore", timeout: 60_000 });
		// Edge can return before the browser it started has finished.
		for (let waited = 0; waited < 20_000 && !existsSync(png); waited += 100) await sleep(100);
		await sleep(300);
	} finally {
		rmSync(profile, { recursive: true, force: true, maxRetries: 20, retryDelay: 100 });
	}
	if (!existsSync(png)) throw new ScriptError("The browser couldn't draw the picture.");
	return png;
}

/** Saves an SVG, and a PNG of it. */
export async function save(file, svg) {
	writeFileSync(file, svg);
	console.log(`Wrote ${await rasterise(file)}`);
}
