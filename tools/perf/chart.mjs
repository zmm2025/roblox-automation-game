// Draws the split before and after as bars, one panel per view. The after run is scaled to the before run's load,
// found from the systems no fix touched.
//   node tools/perf/chart.mjs before.json after.json out.html
import { readFileSync, writeFileSync } from "node:fs";
const load = (file) => {
	const text = readFileSync(file, "utf8");
	const value = JSON.parse(text.slice(text.search(/[[{"]/)));
	return typeof value === "string" ? JSON.parse(value) : value;
};
const [bf, af, out] = process.argv.slice(2);
const before = load(bf), after = load(af);
const TOUCHED = ["world.WorldEffects", "world.Spinners", "build.Inspect"];
const SHOW = ["world.WorldEffects", "world.Spinners", "build.Inspect/pick/items", "build.Inspect", "factory.FactoryView", "sim.SimClient", "camera.SeeThrough"];
const NAMES = {
	"world.WorldEffects": "World pulses (fix 1)",
	"world.Spinners": "Spinning and bobbing props (fix 3)",
	"build.Inspect/pick/items": "&#8627; items under the pointer (fix 2)",
	"build.Inspect": "Hover card and picking, all of it",
	"factory.FactoryView": "Factory view (not changed)",
	"sim.SimClient": "Local simulation and per-tick drawing (not changed)",
	"camera.SeeThrough": "See-through camera (not changed)",
};
const TITLES = { floor: "On the busiest floor", top: "Top Level, looking straight down the shaft", minimal: "Busiest floor, Visual FX Minimal" };
let panels = "";
for (const [i, b] of before.entries()) {
	const a = after[i];
	let ub = 0, ua = 0;
	for (const [n, sys] of Object.entries(b.systems))
		if (!n.includes("/") && !TOUCHED.includes(n)) { ub += sys.perFrame; ua += a.systems[n]?.perFrame ?? 0; }
	const k = ua / ub;
	const max = Math.max(...SHOW.map((n) => Math.max(b.systems[n]?.perFrame ?? 0, (a.systems[n]?.perFrame ?? 0) / k)));
	let rows = "";
	for (const n of SHOW) {
		const x = b.systems[n]?.perFrame ?? 0, y = (a.systems[n]?.perFrame ?? 0) / k;
		const w = (v) => ((v / max) * 100).toFixed(1);
		rows += `<div class="row"><div class="name">${NAMES[n]}</div><div class="bars"><div class="bar before" style="width:${w(x)}%"></div><span>${x.toFixed(2)}</span><div class="bar after" style="width:${w(y)}%"></div><span>${y.toFixed(2)}</span></div></div>`;
	}
	panels += `<section><h2>${TITLES[b.view] ?? b.view}</h2><p class="sub">the after run was &times;${k.toFixed(2)} as loaded, from the systems not changed; after bars are divided by that</p>${rows}</section>`;
}
writeFileSync(out, `<!DOCTYPE html><html><head><meta charset="utf-8"><style>
body{font-family:Segoe UI,Arial,sans-serif;background:#fff;color:#1d1d2b;margin:24px;width:1100px}
h1{font-size:22px;margin:0 0 4px} .lede{color:#555;margin:0 0 14px;font-size:14px}
h2{font-size:16px;margin:16px 0 2px} .sub{color:#666;font-size:12px;margin:0 0 8px}
.row{display:flex;align-items:center;margin:3px 0;font-size:13px} .name{width:360px}
.bars{flex:1;display:grid;grid-template-columns:1fr 52px;row-gap:2px;align-items:center}
.bar{height:9px;border-radius:2px} .before{background:#9aa3b5} .after{background:#2a7de1}
span{font-variant-numeric:tabular-nums;font-size:12px;text-align:right}
.key{font-size:13px;margin-bottom:4px} .key i{display:inline-block;width:12px;height:9px;margin:0 4px 0 12px;border-radius:2px}
</style></head><body><h1>Client script time per frame, ms (mean over 20 s)</h1>
<p class="lede">Same scene (542 buildings, about 520 items, 612 pulsing parts) in a Studio playtest; this branch without and with its three fixes, measured back to back in one turn, Studio on a hidden desktop, processors 20 to 31% busy just before each run.</p>
<div class="key"><i style="background:#9aa3b5"></i>before<i style="background:#2a7de1"></i>after, at the before run's load</div>${panels}</body></html>`);
