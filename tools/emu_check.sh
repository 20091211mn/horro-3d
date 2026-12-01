#!/usr/bin/env bash
# Installs the APK, starts a round by touching the screen and prints what the screen shows.
set -u
apk=$1
pkg=com.horro3d.nightshift
photo() {   # name
  adb exec-out screencap -p > "$1.png"
  convert "$1.png" -resize 1200x -quality 72 "$1.jpg"
  echo "SIZE $1 $(identify -format '%wx%h' "$1.png")"
  echo "PHOTO-BEGIN $1"; base64 -w 4000 "$1.jpg"; echo "PHOTO-END $1"
}
adb install -g "$apk" || exit 1
adb shell settings put secure immersive_mode_confirmations confirmed
adb logcat -c
adb shell monkey -p $pkg -c android.intent.category.LAUNCHER 1
for i in $(seq 1 90); do
  adb logcat -d | grep -q "boot: ok" && break
  sleep 5
done
sleep 12
photo menu
read -r W H < <(identify -format '%w %h' menu.png)
at() { echo $(( W * $1 / 1000 )) $(( H * $2 / 1000 )); }      # per-mille of the screen
adb shell input tap $(at 500 455)
sleep 25
photo play
# walk: hold the left thumb pushed forward and photograph meanwhile
adb shell input swipe $(at 170 750) $(at 170 560) 9000 &
sleep 5
photo walking
wait
# turn around
for i in 1 2 3; do adb shell input swipe $(at 600 400) $(at 850 400) 600; sleep 3; done
sleep 4
photo turned
echo "==== CRASH ===="
adb logcat -d -b crash | tail -60
adb logcat -d | grep -E 'Force finishing|has died|FATAL|ANR in' | head -30
echo "==== LOG ===="
adb logcat -d | grep -iE "godot|boot:|SCRIPT|ERROR.*(gd|canvas|shader)" | tail -300
