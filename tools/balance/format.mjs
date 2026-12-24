/** Seconds as minutes and seconds. */
export function clock(seconds) {
	if (seconds === undefined || seconds === null) return "never";
	const whole = Math.floor(seconds);
	return `${Math.floor(whole / 60)}:${String(whole % 60).padStart(2, "0")}`;
}

/** Cash, shortened. */
export function cash(amount) {
	for (const [size, letter] of [[1e9, "B"], [1e6, "M"], [1e3, "K"]]) {
		if (amount >= size) return `$${(amount / size).toFixed(amount >= size * 100 ? 0 : amount >= size * 10 ? 1 : 2)}${letter}`;
	}
	return `$${Math.round(amount)}`;
}

/** Lines up a table for the terminal. The first column is left-aligned, and so is a last one of `words`. */
export function table(heads, rows, words = false) {
	const all = [heads, ...rows].map((row) => row.map(String));
	const widths = heads.map((_, i) => Math.max(...all.map((row) => row[i].length)));
	const line = (row) => row.map((cell, i) => (i === 0 || (words && i === row.length - 1) ? cell.padEnd(widths[i]) : cell.padStart(widths[i]))).join("  ").trimEnd();
	return [line(all[0]), widths.map((width) => "-".repeat(width)).join("  "), ...all.slice(1).map(line)].join("\n");
}
