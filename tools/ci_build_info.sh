#!/bin/sh
# Stamps a build so the game can tell whether a newer one exists:
#   tools/ci_build_info.sh <build number> [signing key fingerprint]
# "base" names the installed app. Two builds with the same base differ only in game files, so
# the newer one can be downloaded and used from inside the older one. It changes when something
# a downloaded update cannot replace changes: the engine, the start-up script, project
# settings or export settings (permissions and the like).
set -eu
number="$1"
key="${2:-}"
engine="${GODOT_VERSION:-local}"
version=$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot)
hash() { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi; }
base=$({ echo "$engine"; cat scripts/boot.gd boot.tscn
	grep -v '^config/version=' project.godot
	grep -v -e '^version/code=' -e '^version/name=' -e '^application/version=' -e '^application/short_version=' -e '^include_filter=' export_presets.cfg
	} | tr -d '\r' | hash | cut -c1-16)
printf '{"version":"%s","build":%s,"key":"%s","base":"%s"}\n' "$version" "$number" "$key" "$base" > build_info.json
# phones refuse to install an "older" build over a newer one, so the codes only go up
sed -i.bak -e "s/^version\/code=.*/version\/code=$((100 + number))/" -e "s/^application\/version=.*/application\/version=\"$((100 + number))\"/" export_presets.cfg
rm export_presets.cfg.bak
cat build_info.json
