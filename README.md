# ImpactFrames

Anime-style impact frames for WoW Forever (Classic API, Interface 16001): speed-line tunnel converging on the mob you hit, with negative flicker. Needs enemy nameplates (V) to aim at the mob; falls back to screen center.

Fires on your critical hits and killing blows.

## Install
Copy the `ImpactFrames` folder to `World of Warcraft/_forever_/Interface/AddOns/`.

## Commands
`/impact` opens the options menu (and the minimap button does too). Also: `/impact test [shape] | on | off | mode tunnel/burst/slash/shockwave/flash/meme/random | sound boom/katana/punch/taiko/thunder/onichan/yamete/nani/baka/senpai/airhorn/anime/random | pets | crit | kill | nameplates | minimap | intensity <0.2-1> | grain <0-1> | duration <0.5-2> | cd <sec> | debug`

**Rotation:** with Shape or Sound set to `random`, the menu button **Choose rotation...** lets you tick exactly which shapes and sounds may come up (or `/impact pool shapes tunnel,meme`, `/impact pool sounds onichan,yamete`). Default rotation is the classic set.

**Meme mode (opt-in):** `/impact mode meme` pops a few deep-fried meme images over the screen with a colour flash and shake. `/impact sound anime` plays a random anime-meme voice line (onii-chan, yamete kudasai, nani, baka, senpai) or an airhorn. Both are off by default; add them to the rotation if you want them mixed in. Try one without changing your setting: `/impact test meme`. The images and voice lines are generated for this addon (the voices are a text-to-speech joke, pitched up and crushed).

CurseForge: https://www.curseforge.com/wow/addons/impact-frames

Flashes are fast. Lower `intensity` or `/impact off` if you are photosensitive.

## WowUp
Add-ons > Install from URL > `https://github.com/diegodiaz1256/ImpactFrames`.
Updates come from GitHub releases: push a tag `vX.Y.Z` and the workflow builds the zip.
