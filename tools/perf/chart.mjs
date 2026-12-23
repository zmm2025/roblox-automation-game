// Draws before and after as bars, one panel per view: the systems a change touched, and the most costly of the rest. The
// after run is scaled to the before run's load, found from the systems the change did not touch.
//   node tools/perf/chart.mjs <before.json> <after.json> <out.html> <touched systems, such as build.Inspect,world.Spinners>
import { readFileSync, writeFileSync } from "node:fs";
const load = (file) => {
	const text = readFileSync(file, "utf8");
	const value = JSON.parse(text.slice(text.search(/[[{"]/)));
	return typeof value === "string" ? JSON.parse(value) : value;
};
const [bf, af, out, touchedList = ""] = process.argv.slice(2);
const before = load(bf), after = load(af);
const touched = touchedList.split(",").filter(Boolean);
const isTouched = (name) => touched.some((t) => name === t || name.startsWith(`${t}/`));
const MOST_REST = 5;
let panels = "";
for (const [i, b] of before.entries()) {
	const a = after[i];
	const cost = (view, name) => view.systems[name]?.perFrame ?? 0;
	const names = [...new Set([...Object.keys(b.systems), ...Object.keys(a.systems)])];
	names.sort((x, y) => cost(b, y) - cost(b, x));
	const whole = names.filter((n) => !n.includes("/"));
	const sum = (view) => whole.filter((n) => !isTouched(n)).reduce((all, n) => all + cost(view, n), 0);
	const k = sum(a) / sum(b);
	const show = [
		...names.filter((n) => isTouched(n) && Math.max(cost(b, n), cost(a, n)) >= 0.005),
		...whole.filter((n) => !isTouched(n)).slice(0, MOST_REST),
	];
	const max = Math.max(...show.map((n) => Math.max(cost(b, n), cost(a, n) / k)));
	const width = (v) => ((v / max) * 100).toFixed(1);
	const rows = show.map((n) => {
		const x = cost(b, n), y = cost(a, n) / k;
		return `<div class="row"><div class="name">${n}${isTouched(n) ? "" : " <i>(not changed)</i>"}</div><div class="bars"><div class="bar before" style="width:${width(x)}%"></div><span>${x.toFixed(3)}</span><div class="bar after" style="width:${width(y)}%"></div><span>${y.toFixed(3)}</span></div></div>`;
	});
	panels += `<section><h2>${b.view}</h2><p class="sub">the after run was &times;${k.toFixed(2)} as loaded, from the systems not changed; its bars are divided by that</p>${rows.join("")}</section>`;
}
writeFileSync(out, `<!DOCTYPE html><html><head><meta charset="utf-8"><style>
body{font-family:Segoe UI,Arial,sans-serif;background:#fff;color:#1d1d2b;margin:24px;width:1100px}
h1{font-size:22px;margin:0 0 4px}
h2{font-size:16px;margin:16px 0 2px} .sub{color:#666;font-size:12px;margin:0 0 8px}
.row{display:flex;align-items:center;margin:3px 0;font-size:13px} .name{width:360px} .name i{color:#666}
.bars{flex:1;display:grid;grid-template-columns:1fr 52px;row-gap:2px;align-items:center}
.bar{height:9px;border-radius:2px} .before{background:#9aa3b5} .after{background:#2a7de1}
span{font-variant-numeric:tabular-nums;font-size:12px;text-align:right}
.key{font-size:13px;margin-bottom:4px} .key b{display:inline-block;width:12px;height:9px;margin:0 4px 0 12px;border-radius:2px}
</style></head><body><h1>Client script time per frame, ms</h1>
<div class="key"><b class="before"></b>before<b class="after"></b>after, at the before run's load</div>${panels}</body></html>`);
