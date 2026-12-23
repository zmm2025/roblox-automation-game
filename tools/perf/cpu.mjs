// Prints how busy the processors are over a few seconds, as a percentage, for noting beside a measurement.
//   node tools/perf/cpu.mjs [seconds]
import os from "node:os";

const sum = () => os.cpus().reduce((all, cpu) => {
	const t = cpu.times;
	all.idle += t.idle;
	all.total += t.user + t.nice + t.sys + t.irq + t.idle;
	return all;
}, { idle: 0, total: 0 });
const seconds = Number(process.argv[2] ?? 5);
const a = sum();
await new Promise((resolve) => setTimeout(resolve, seconds * 1000));
const b = sum();
console.log(`cpu busy ${(100 * (1 - (b.idle - a.idle) / (b.total - a.total))).toFixed(0)}% over ${seconds} s`);
