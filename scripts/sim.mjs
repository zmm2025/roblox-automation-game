// Times and draws the factory simulation, outside Roblox.
//
//   node scripts/sim.mjs bench [scenario...]
//   node scripts/sim.mjs render <scenario> <out.svg|png|gif> [--floor 1] [--tick 600] [--frames 60] [--cell 40]
//   node scripts/sim.mjs random [--seeds 5000] [--from 1] [--ticks 2000] [--fresh]
//
// The scenarios are in tools/sim/scenarios.luau. A PNG or GIF needs Edge or Chrome, and a GIF also needs ffmpeg. A GIF
// plays one tick per frame, in real time. `random` runs random factories through the server's command path and checks
// the simulation's rules on every tick (see tests/factorykit.luau). It can be stopped and carries on where it got to.

import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { pathToFileURL } from "node:url";

import { BUILD, ScriptError, generateNet, installPackages, main, run } from "./lib.mjs";

const USAGE = `usage: node scripts/sim.mjs bench [scenario...]
       node scripts/sim.mjs render <scenario> <out.svg|png|gif> [--floor N] [--tick N] [--frames N] [--cell N]
       node scripts/sim.mjs random [--seeds N] [--from N] [--ticks N] [--fresh]`;

const BROWSERS = [
	"C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",
	"C:/Program Files/Google/Chrome/Application/chrome.exe",
	"/usr/bin/google-chrome",
	"/usr/bin/chromium",
];

/** Reads an SVG's size from its root element. */
function sizeOf(svg) {
	const [, width, height] = readFileSync(svg, "utf8").match(/width="(\d+)" height="(\d+)"/);
	return { width, height };
}

/** Turns an SVG into a PNG of the same size. */
async function rasterise(svg, png) {
	const browser = BROWSERS.find(existsSync);
	if (!browser) throw new ScriptError("Edge or Chrome isn't installed. Ask for an .svg instead.");
	const { width, height } = sizeOf(svg);
	// Without a profile of its own, it hands the job to a browser that is already open.
	const profile = mkdtempSync(path.join(os.tmpdir(), "sim-render-"));
	const args = ["--headless", "--disable-gpu", "--hide-scrollbars", `--user-data-dir=${profile}`];
	args.push(`--window-size=${width},${height}`, `--screenshot=${png}`, pathToFileURL(svg).href);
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
}

async function render([scenario, out, ...rest]) {
	const options = { floor: 1, tick: 600, frames: 60, cell: undefined };
	for (let i = 0; i < rest.length; i += 2) {
		const name = rest[i].replace(/^--/, "");
		if (!Object.hasOwn(options, name) || !/^\d+$/.test(rest[i + 1] ?? "")) throw new ScriptError(USAGE);
		options[name] = Number(rest[i + 1]);
	}
	const type = path.extname(out ?? "").slice(1).toLowerCase();
	if (!scenario || !["svg", "png", "gif"].includes(type)) throw new ScriptError(USAGE);

	mkdirSync(BUILD, { recursive: true });
	const target = path.resolve(out);
	const svg = type === "svg" ? target : path.join(BUILD, "sim.svg");
	const frames = type === "gif" ? options.frames : 1;
	const columns = Math.ceil(Math.sqrt(frames));
	const cell = options.cell ?? (type === "gif" ? 24 : 40);
	run("lune", ["run", "tools/sim/render", scenario, svg, ...[options.floor, options.tick, cell, frames, columns].map(String)]);
	if (type === "png") await rasterise(svg, target);
	if (type === "gif") {
		const sheet = path.join(BUILD, "sim.png");
		await rasterise(svg, sheet);
		const tiles = `untile=${columns}x${Math.ceil(frames / columns)},trim=end_frame=${frames},settb=1/10,setpts=N,fps=10`;
		const palette = "split[a][b];[a]palettegen=max_colors=64[p];[b][p]paletteuse=dither=none";
		run("ffmpeg", ["-y", "-loglevel", "error", "-i", sheet, "-vf", `${tiles},${palette}`, target]);
	}
	console.log(`Wrote ${target}`);
}

await main(async () => {
	const [command, ...args] = process.argv.slice(2);
	if (command === "bench") run("lune", ["run", "tools/sim/bench", ...args]);
	else if (command === "render") await render(args);
	else if (command === "random") {
		installPackages();
		generateNet();
		run("lune", ["run", "tools/sim/random", ...args]);
	}
	else throw new ScriptError(USAGE);
});
