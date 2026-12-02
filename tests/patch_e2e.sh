#!/bin/sh
# Builds the game twice from packs, as a phone has it, and checks that the second one, saved
# where a download goes, takes the first one's place:   tests/patch_e2e.sh path/to/godot
set -u
godot=$(command -v "$1" || echo "$1")
godot=$(cd "$(dirname "$godot")" && pwd)/$(basename "$godot")
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fails=0
mkdir -p "$work/src" "$work/run" "$work/data"
(cd "$root" && tar --exclude=./build --exclude=./.git -cf - .) | (cd "$work/src" && tar -xf -)

pack() { (cd "$work/src" && timeout 600 "$godot" --headless --path . --export-pack Linux "$1" > "$work/export.log" 2>&1); test -s "$1" || { cat "$work/export.log"; echo "FAIL  could not export $1"; exit 1; }; }
stamp() { printf '{"version":"%s","build":%s,"key":"%s","base":"abcd"}\n' "$1" "$2" "$3" > "$work/src/build_info.json"; }

stamp 1.9 1 aaaa
(cd "$work/src" && timeout 600 "$godot" --headless --path . --import > /dev/null 2>&1)
pack "$work/run/base.pck"

# the "new version": a changed script that uses a class the installed game has never heard of
printf 'class_name E2EMarker\nextends RefCounted\nstatic func text() -> String:\n\treturn "NEW CODE"\n' > "$work/src/scripts/e2e_marker.gd"
sed -i.bak 's/^\tbooted = true$/\tbooted = true\n\tprint("e2e: ", E2EMarker.text(), " | ", Updater.local_info())/' "$work/src/scripts/main.gd"
stamp 2.0 2 ""
(cd "$work/src" && timeout 600 "$godot" --headless --path . --import > /dev/null 2>&1)
patch() { (cd "$work/src" && timeout 600 "$godot" --headless --path . --export-patch Linux "$1" --patches "$work/run/base.pck" > "$work/export.log" 2>&1); test -s "$1" || { cat "$work/export.log"; echo "FAIL  could not export $1"; exit 1; }; }
patch "$work/run/new.pck"
# and a broken one
printf 'extends Node\nfunc _ready() -> void:\n\tthis_does_not_exist()\n' > "$work/src/scripts/main.gd"
patch "$work/run/broken.pck"

user=""
play() {      # one start of the installed game
	(cd "$work/run" && XDG_DATA_HOME="$work/data" timeout 300 "$godot" --headless --main-pack base.pck --quit-after 900 > "$work/play.log" 2>&1)
}
check() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; fails=$((fails + 1)); sed 's/^/      | /' "$work/play.log" | tail -25; fi; }
said() { grep -q -- "$1" "$work/play.log"; }
install_update() {   # pack, [base], [pending]
	mkdir -p "$user/patch"
	cp "$1" "$user/patch/game-2.pck"
	sum=$(sha256sum "$1" | cut -d' ' -f1)
	printf '{"file":"game-2.pck","build":2,"base":"%s","sha256":"%s","pending":%s}' "${2:-abcd}" "$sum" "${3:-0}" > "$user/patch/state.json"
}

play
check "the installed game starts on its own" 'said "boot: ok" && ! said "e2e:"'
user=$(dirname "$(find "$work/data" -name boot.txt | head -1)")
check "found the game's data folder" 'test -f "$user/boot.txt"'

check "the update holds only what changed" 'test "$(stat -c %s "$work/run/new.pck")" -lt "$(( $(stat -c %s "$work/run/base.pck") / 10 ))"'
install_update "$work/run/new.pck"
play
check "the downloaded update takes over" 'said "running downloaded update, build 2" && said "e2e: NEW CODE"'
check "it reports its own version and the installed app signature" 'said "\"version\": \"2.0\", \"build\": 2, \"key\": \"aaaa\", \"base\": \"abcd\""'
check "and confirms that it works" 'said "boot: ok" && grep -Eq "\"pending\": ?0(\.0)?[,}]" "$user/patch/state.json"'
play
check "it is still there the next time" 'said "e2e: NEW CODE"'

printf 'x' >> "$user/patch/game-2.pck"
play
check "a damaged file is not run" '! said "e2e:" && said "boot: ok" && ! test -e "$user/patch/game-2.pck"'

install_update "$work/run/new.pck" ffff
play
check "an update made for another app is removed" '! said "e2e:" && said "boot: ok" && ! test -e "$user/patch/game-2.pck"'

install_update "$work/run/new.pck" abcd 2
play
check "after two failed starts the game goes back by itself" '! said "e2e:" && said "boot: ok" && ! test -e "$user/patch/game-2.pck"'

install_update "$work/run/broken.pck"
play
check "an update that cannot load is thrown away at once" '! test -e "$user/patch/game-2.pck"'
play
check "and the next start is the installed game" 'said "boot: ok" && ! said "e2e:"'

echo "RESULT: $fails failure(s)"
exit $((fails > 0))
