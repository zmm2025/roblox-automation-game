// Saves captures. Studio returns JPEG, which Windows' own .NET can turn into PNG.

import { spawnSync } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import path from "node:path";

function convert(data, file) {
	const script =
		"Add-Type -AssemblyName System.Drawing;" +
		"$bytes = [Convert]::FromBase64String([Console]::In.ReadToEnd());" +
		"$image = [Drawing.Image]::FromStream((New-Object IO.MemoryStream(,$bytes)));" +
		"$image.Save($env:STUDIO_PNG, [Drawing.Imaging.ImageFormat]::Png)";
	const result = spawnSync("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", script], {
		input: data.toString("base64"),
		env: { ...process.env, STUDIO_PNG: file },
		windowsHide: true,
	});
	return result.status === 0;
}

/** Writes an image, and returns the path used: the extension changes if the data could not be converted to match it. */
export function saveImage({ data, mimeType }, out) {
	const file = path.resolve(out);
	mkdirSync(path.dirname(file), { recursive: true });
	const type = mimeType.split("/")[1].replace("jpeg", "jpg");
	const wanted = path.extname(file).slice(1).toLowerCase().replace("jpeg", "jpg");
	if (wanted === "png" && type === "jpg" && convert(data, file)) return file;
	const target = wanted === type ? file : path.join(path.dirname(file), `${path.parse(file).name}.${type}`);
	writeFileSync(target, data);
	return target;
}
