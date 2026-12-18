# ImpactFrames

Anime-style impact frames for WoW Forever (Classic API, Interface 16001): speed-line tunnel converging on the mob you hit, with negative flicker. Needs enemy nameplates (V) to aim at the mob; falls back to screen center.

Fires on your critical hits and killing blows.

## Install
Copy the `ImpactFrames` folder to `World of Warcraft/_forever_/Interface/AddOns/`.

## Commands
`/impact` opens the options menu (and the minimap button does too). Also: `/impact test | on | off | mode tunnel/burst/slash/shockwave/flash/random | sound boom/katana/punch/taiko/thunder/random | pets | crit | kill | nameplates | minimap | intensity <0.2-1> | grain <0-1> | duration <0.5-2> | cd <sec> | debug`

CurseForge: https://www.curseforge.com/wow/addons/impact-frames (pending approval)

Flashes are fast. Lower `intensity` or `/impact off` if you are photosensitive.

## WowUp
Add-ons > Install from URL > `https://github.com/diegodiaz1256/ImpactFrames`.
Updates come from GitHub releases: push a tag `vX.Y.Z` and the workflow builds the zip.
