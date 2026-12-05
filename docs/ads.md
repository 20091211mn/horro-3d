# Optional rewarded hint (ads)

The pause menu has a "Hint" button (single player only). Everything on the game side is done and tested:
`scripts/ads.gd` is the only file that talks to an ad network.

- No plugin present (PC, iPhone, current Android builds): the hint is free.
- Plugin present: the player first watches one short rewarded video of their own choice. If no ad can be shown
  (or 30 seconds pass) the game says so and gives no hint.

## What is still missing: the Android plugin

Not built, not tested. It needs the Start.io SDK that was emailed to the account owner.

1. Create a Godot Android plugin (Godot 4.x v2 plugin format) exposing the singleton `StartioRewarded` with
   - method `load_and_show()`
   - signal `finished(rewarded: bool)` (true only when the video was watched to the end)
2. Put the Start.io App ID (211405004, from the portal) in the plugin's manifest, not in the game scripts.
3. Turn on `gradle_build/use_gradle_build` for the Android preset and add the plugin; the CI build.yml has to build with Gradle.
   This changes the base APK, so players would need to install it once; the in-game updater cannot deliver it.
4. Add a privacy policy and a consent prompt (ad SDKs collect device data) and say so on the itch.io / Game Jolt pages.
5. Test on a real phone with Start.io test ads before publishing.
