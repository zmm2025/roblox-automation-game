// Prints what tools/perf/measure.luau measured as Markdown tables: frame times, the split by system (the most costly
// first), counts and memory. With two files, it sets them side by side as before and after.
//   node tools/perf/report.mjs <measure.json> [after.json]
import { readFileSync } from "node:fs";

const load = (file) => {
	const text = readFileSync(file, "utf8");
	const value = JSON.parse(text.slice(text.search(/[[{"]/)));
	return typeof value === "string" ? JSON.parse(value) : value;
};
const [beforeFile, afterFile] = process.argv.slice(2);
const before = load(beforeFile);
const after = afterFile ? load(afterFile) : null;
const ms = (value) => (value === undefined ? "–" : value.toFixed(3));

for (const [index, view] of before.entries()) {
	const later = after?.[index];
	console.log(`\n### ${view.view}\n`);
	const head = later ? "| | before | after |\n| --- | ---: | ---: |" : "| | value |\n| --- | ---: |";
	const row = (name, a, b) => console.log(later ? `| ${name} | ${a} | ${b} |` : `| ${name} | ${a} |`);
	console.log(head);
	for (const key of ["frameMean", "frameP95", "frameP99", "frameWorst"]) row(`${key} (ms)`, ms(view[key]), ms(later?.[key]));
	let total = 0;
	let totalAfter = 0;
	for (const [name, system] of Object.entries(view.systems)) if (!name.includes("/")) total += system.perFrame;
	for (const [name, system] of Object.entries(later?.systems ?? {})) if (!name.includes("/")) totalAfter += system.perFrame;
	row("script, all systems (ms a frame)", ms(total), later ? ms(totalAfter) : "");
	for (const [key, value] of Object.entries(view.engine ?? {})) row(`engine ${key}`, ms(value), ms(later?.engine?.[key]));
	console.log(`\n| system (ms a frame) | ${later ? "before | after | worst before | worst after" : "mean | worst"} |`);
	console.log(later ? "| --- | ---: | ---: | ---: | ---: |" : "| --- | ---: | ---: |");
	const names = [...new Set([...Object.keys(view.systems), ...Object.keys(later?.systems ?? {})])];
	names.sort((a, b) => (view.systems[b]?.perFrame ?? 0) - (view.systems[a]?.perFrame ?? 0));
	for (const name of names) {
		const a = view.systems[name];
		const b = later?.systems?.[name];
		if ((a?.perFrame ?? 0) < 0.001 && (b?.perFrame ?? 0) < 0.001) continue;
		const label = name.includes("/") ? `  ↳ ${name}` : name;
		console.log(
			later
				? `| ${label} | ${ms(a?.perFrame)} | ${ms(b?.perFrame)} | ${ms(a?.worst)} | ${ms(b?.worst)} |`
				: `| ${label} | ${ms(a?.perFrame)} | ${ms(a?.worst)} |`,
		);
	}
	console.log(`\n| count | ${later ? "before | after" : "value"} |\n| --- | ---: ${later ? "| ---: " : ""}|`);
	for (const [key, value] of Object.entries(view.counts)) row(key, value, later?.counts?.[key] ?? "");
	for (const [key, value] of Object.entries(view.churn)) {
		if (typeof value === "number") row(key, value.toFixed(1), later?.churn?.[key]?.toFixed(1) ?? "");
		else for (const [kind, rate] of Object.entries(value)) row(`added a second: ${kind}`, rate.toFixed(1), later?.churn?.most?.[kind]?.toFixed(1) ?? "");
	}
	if (view.card?.found) {
		row("hover card up (share of frames)", view.card.upShare.toFixed(2), later?.card?.upShare?.toFixed(2) ?? "");
		row("hover card: made a second", view.card.madePerSecond.toFixed(1), later?.card?.madePerSecond?.toFixed(1) ?? "");
		row("hover card: changes a second", view.card.changesPerSecond.toFixed(1), later?.card?.changesPerSecond?.toFixed(1) ?? "");
		row("hover card: about", [view.card.titles].flat().join(", "), [later?.card?.titles ?? []].flat().join(", "));
	}
	for (const [key, value] of Object.entries(view.factory ?? {}))
		if (typeof value === "number") row(`factory ${key}`, Number(value.toFixed(3)), later?.factory?.[key] !== undefined ? Number(later.factory[key].toFixed(3)) : "");
	row("memory total (MB)", view.memory.total.toFixed(0), later?.memory?.total?.toFixed(0) ?? "");
}
