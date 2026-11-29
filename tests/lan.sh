#!/bin/sh
# Runs the two-player test: tests/lan.sh path/to/godot
cd "$(dirname "$0")/.." || exit 1
timeout 400 "$1" --headless --path . -- --run=lan --role=host > lan_host.log 2>&1 &
host=$!
sleep 3
timeout 400 "$1" --headless --path . -- --run=lan --role=join > lan_join.log 2>&1
wait $host
grep -hE "PASS|FAIL|RESULT|SCRIPT ERROR|rror" lan_host.log lan_join.log
grep -q "RESULT: 0 failure(s) \[host\]" lan_host.log && grep -q "RESULT: 0 failure(s) \[join\]" lan_join.log
