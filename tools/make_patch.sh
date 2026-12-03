#!/bin/sh
# Writes the in-game update for one system: only the files that differ from the game as it was
# first installed, so it is a few hundred kilobytes rather than the whole game.
#   tools/make_patch.sh <godot> <export preset> <system> <output file>
# The first build with a given "base" (see ci_build_info.sh) saves its full game files as the
# "baseline" on a release called baseline-<base>; every later build with that base is compared
# with that baseline. tools/baselines.txt names the commit of a base that was installed before
# this existed ("<base> <commit>"). Needs GH_TOKEN and GH_REPO in the environment when it runs on main.
set -eu
godot="$1"; preset="$2"; system="$3"; out="$4"
base=$(sed -n 's/.*"base":"\([^"]*\)".*/\1/p' build_info.json)
tag="baseline-$base"
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
file="$dir/baseline-$system.pck"
online=false
fresh=false      # true when this very build is the baseline
[ -n "${GH_TOKEN:-}" ] && command -v gh >/dev/null 2>&1 && online=true
if $online && gh release download "$tag" -p "baseline-$system.pck" -D "$dir" 2>/dev/null && [ -s "$file" ]; then
	echo "using the saved baseline for $base ($system)"
else
	ref=$(sed -n "s/^$base  *\([0-9a-f]*\).*/\1/p" tools/baselines.txt 2>/dev/null | head -1)
	if [ -n "$ref" ]; then
		echo "no saved baseline for $base ($system): building it again from commit $ref"
		old="$dir/old"
		git worktree add -q --detach "$old" "$ref"
		(cd "$old" && "$godot" --headless --path . --import >/dev/null 2>&1 && "$godot" --headless --path . --export-pack "$preset" "$file")
		git worktree remove --force "$old"
	else
		echo "no saved baseline for $base ($system): this build becomes it"
		fresh=true
		"$godot" --headless --path . --export-pack "$preset" "$file"
	fi
	test -s "$file"
	if $online && [ "${GITHUB_REF:-}" = "refs/heads/main" ]; then
		gh release view "$tag" >/dev/null 2>&1 || gh release create "$tag" --title "أساس التحديثات $base" \
			--notes "ملفات اللعبة الأصلية لهذا الإصدار الأساسي. تُقارن بها ملفات التحديث ولا تُحمَّل يدوياً." --prerelease || true
		gh release upload "$tag" "$file" --clobber
	fi
fi
if $fresh; then
	# nothing differs from itself; whoever has this base installed is already up to date,
	# so the "update" for the base build is simply its own files
	cp "$file" "$out"
else
	"$godot" --headless --path . --export-patch "$preset" "$out" --patches "$file"
fi
test -s "$out"
ls -l "$out"
