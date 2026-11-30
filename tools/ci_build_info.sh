#!/bin/sh
# Stamps a build so the game can tell whether a newer one exists:
#   tools/ci_build_info.sh <build number> [signing key fingerprint]
set -eu
number="$1"
key="${2:-}"
version=$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot)
printf '{"version":"%s","build":%s,"key":"%s"}\n' "$version" "$number" "$key" > build_info.json
# phones refuse to install an "older" build over a newer one, so the codes only go up
sed -i.bak -e "s/^version\/code=.*/version\/code=$((100 + number))/" -e "s/^application\/version=.*/application\/version=\"$((100 + number))\"/" export_presets.cfg
rm export_presets.cfg.bak
cat build_info.json
