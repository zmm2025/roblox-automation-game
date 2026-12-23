#!/bin/bash
# Measures two commits back to back in one Studio turn, from the root of a clean checkout:
#   bash tools/perf/before-after.sh <owner> <before commit> <after commit>
# It waits its turn for Studio with the shared lock, builds and opens each commit's src with dev-open, places the
# factory from tools/perf/factory, measures the views in PERF_VIEWS (see tools/perf/measure.luau) and then the ones in
# PERF_PHONE_VIEWS with the HUD laid out for a 667 x 375 phone, captures a machine's hover card and the floors in
# PERF_SHOTS, then puts src back as it was and gives Studio up. Results go to build/perf/<before|after>.json, -phone.json,
# -card.png and -floor<N>.png; then:
#   node tools/perf/report.mjs build/perf/before.json build/perf/after.json
#   node tools/perf/chart.mjs build/perf/before.json build/perf/after.json build/perf/chart.html <systems the change touched>
# Every Studio step checks first that <owner> still holds the lock and that no Studio is on the owner's screen, and
# stops if not.
owner=$1
before=$2
after=$3
[ -n "$after" ] || { echo "usage: bash tools/perf/before-after.sh <owner> <before commit> <after commit>"; exit 2; }
views=${PERF_VIEWS:-hover2,walk2,floor5,floor6}
phoneViews=${PERF_PHONE_VIEWS-floor5,floor6}
shots=${PERF_SHOTS:-5 6}
LOCK="node C:/Users/zmm20/.deepbelt/studio-lock.mjs"
CLI="node tools/studio/cli.mjs"
start=$(git rev-parse HEAD)
toucher=
finish() {
	[ -n "$toucher" ] && kill "$toucher" 2>/dev/null
	git restore --source="$start" --staged --worktree src
	$LOCK release "$owner"
}
mine() {
	$LOCK status | head -1 | grep -q "held by $owner " || { echo "Lock lost before: $1"; exit 9; }
	if $CLI window status | grep -q "hidden=False"; then
		echo "A Studio is on the owner's screen before: $1"
		exit 9
	fi
}
# Runs a step, and ends the turn if it fails.
step() {
	local what=$1
	shift
	mine "$what"
	"$@" || { echo "failed: $what"; exit 1; }
}
measure() {
	local tag=$1
	step "settings" $CLI exec --code 'workspace:SetAttribute("FrameProbe", true) workspace:SetAttribute("FactoryQuality", 3) workspace:SetAttribute("DevPanelHidden", true) return true'
	local sound
	sound=$(pwsh -NoProfile -File tools/studio/audio.ps1 status)
	echo "$sound"
	echo "$sound" | grep -q "muted=True" || { echo "Studio is not muted"; exit 1; }
	step "play start" $CLI play start
	sleep 6
	step "place" $CLI exec --dm Server --file build/perf/place.luau --timeout 180000
	$LOCK touch "$owner"
	# The belts fill.
	sleep 40
	step "mouse" $CLI mouse move 760 330
	step "views" $CLI exec --dm Server --code "workspace:SetAttribute('PerfViews', '$views') return true"
	node tools/perf/cpu.mjs 3
	mine "measure"
	$CLI exec --dm Client --file tools/perf/measure.luau --timeout 240000 > build/perf/$tag.json || { cat build/perf/$tag.json; exit 1; }
	node tools/perf/cpu.mjs 3
	$LOCK touch "$owner"
	for floor in $shots; do
		step "go to floor $floor" $CLI exec --dm Client --code "local C = require(game.ReplicatedStorage.Shared.WorldConfig) local p = game.Players.LocalPlayer p.Character:PivotTo(C.cellToWorld(p:GetAttribute('PlotIndex'), $floor, 12, 12) + Vector3.new(0, 6, 0)) task.wait(2) return true"
		step "capture floor $floor" $CLI capture --out build/perf/$tag-floor$floor.png
	done
	mine "find a machine"
	local point
	point=$($CLI exec --dm Client --file tools/perf/hoverpoint.luau | tr -d '"') || { echo "no machine in view: $point"; exit 1; }
	step "hover" $CLI mouse move $point
	sleep 1
	step "capture card" $CLI capture --out build/perf/$tag-card.png
	if [ -n "$phoneViews" ]; then
		step "phone" $CLI exec --dm Server --code "workspace:SetAttribute('PerfViews', '$phoneViews') workspace:SetAttribute('PerfLabel', 'phone ') game.ServerStorage.SimDebug:Invoke('client', game.Players:GetPlayers()[1], 'pretend', 667, 375, true) return true"
		mine "measure phone"
		$CLI exec --dm Client --file tools/perf/measure.luau --timeout 240000 > build/perf/$tag-phone.json || { cat build/perf/$tag-phone.json; exit 1; }
		step "capture phone" $CLI capture --out build/perf/$tag-phone.png
	fi
	step "play stop" $CLI play stop
}
mkdir -p build/perf
[ -f build/perf/factory.json ] || lune run tools/perf/factory build/perf/factory.json
node tools/perf/args.mjs build/perf/factory.json build/perf/place.luau
$CLI window status | grep -q "hidden=False" && { echo "A Studio is on the owner's screen"; exit 9; }
$LOCK acquire "$owner" --wait-min 240 || exit 1
trap finish EXIT
( for i in $(seq 1 12); do sleep 150; $LOCK touch "$owner" >/dev/null 2>&1 || exit; done ) &
toucher=$!
for pair in "before:$before" "after:$after"; do
	tag=${pair%%:*}
	git restore --source="${pair#*:}" --staged --worktree src
	node tools/perf/cpu.mjs 5
	step "open $tag" node C:/Users/zmm20/.deepbelt/heavy.mjs node scripts/dev-open.mjs
	step "window" $CLI window park
	date +%T
	measure "$tag"
	date +%T
done
