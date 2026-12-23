#!/bin/bash
# Measures two commits back to back in one Studio turn, from the root of a clean checkout:
#   bash tools/perf/before-after.sh <owner> <before commit> <after commit>
# It waits its turn for Studio with the shared lock, builds and opens each commit's src with dev-open, places the
# factory from tools/perf/factory, measures the three views (tools/perf/measure.luau) and captures two of them, then
# puts src back as it was and gives Studio up. Results go to build/perf/<before|after>-1.json and -floor.png and -top.png;
# then: node tools/perf/report.mjs build/perf/before-1.json build/perf/after-1.json
#       node tools/perf/chart.mjs build/perf/before-1.json build/perf/after-1.json build/perf/chart.html
# Every Studio step checks first that <owner> still holds the lock, and stops if not.
owner=$1
before=$2
after=$3
[ -n "$after" ] || { echo "usage: bash tools/perf/before-after.sh <owner> <before commit> <after commit>"; exit 2; }
LOCK="node C:/Users/zmm20/.deepbelt/studio-lock.mjs"
CLI="node tools/studio/cli.mjs"
start=$(git rev-parse HEAD)
mkdir -p build/perf
[ -f build/perf/factory.json ] || lune run tools/perf/factory build/perf/factory.json
node tools/perf/args.mjs build/perf/factory.json build/perf/place.luau
mine() {
	$LOCK status | head -1 | grep -q "held by $owner " || {
		echo "Lock lost before: $1"
		git checkout "$start" -- src
		exit 9
	}
}
measure() {
	local tag=$1
	mine "settings"
	pwsh -NoProfile -File tools/studio/audio.ps1 status
	$CLI exec --code 'workspace:SetAttribute("FrameProbe", true) workspace:SetAttribute("FactoryQuality", 3) workspace:SetAttribute("PerfViews", "floor,top,minimal") workspace:SetAttribute("DevPanelHidden", true) return true'
	mine "play start"
	$CLI play start
	sleep 6
	mine "place"
	$CLI exec --dm Server --file build/perf/place.luau --timeout 180000
	$LOCK touch "$owner"
	# The belts fill.
	sleep 35
	mine "measure"
	node tools/perf/cpu.mjs 3
	$CLI exec --dm Client --file tools/perf/measure.luau --timeout 240000 > build/perf/$tag-1.json
	node tools/perf/cpu.mjs 3
	$LOCK touch "$owner"
	mine "capture"
	$CLI capture --out build/perf/$tag-floor.png
	$CLI capture --out build/perf/$tag-top.png --camera 0,90,40 --look 0,-250,0
	mine "play stop"
	$CLI play stop
}
$LOCK acquire "$owner" --wait-min 240 || exit 1
( for i in $(seq 1 12); do sleep 150; $LOCK touch "$owner" >/dev/null 2>&1 || exit; done ) &
toucher=$!
for pair in "before:$before" "after:$after"; do
	tag=${pair%%:*}
	git checkout "${pair#*:}" -- src
	node tools/perf/cpu.mjs 5
	mine "open $tag"
	node C:/Users/zmm20/.deepbelt/heavy.mjs node scripts/dev-open.mjs || { echo "dev-open $tag failed"; break; }
	$CLI window status
	measure "$tag"
done
git checkout "$start" -- src
kill $toucher 2>/dev/null
$LOCK release "$owner"
