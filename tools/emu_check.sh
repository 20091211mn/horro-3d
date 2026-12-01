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
adb shell wm size 1080x2400
adb shell wm density 420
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
adb shell input tap 1200 492
sleep 25
photo play
# walk: hold the left thumb pushed forward and photograph meanwhile
adb shell input swipe 400 800 400 650 9000 &
sleep 5
photo walking
wait
# turn around
for i in 1 2 3; do adb shell input swipe 1500 400 1900 400 600; sleep 3; done
sleep 4
photo turned
echo "==== CRASH ===="
adb logcat -d -b crash | tail -60
adb logcat -d | grep -E 'Force finishing|has died|FATAL|ANR in' | head -30
echo "==== LOG ===="
adb logcat -d | grep -iE "godot|boot:|SCRIPT|ERROR.*(gd|canvas|shader)" | tail -300
