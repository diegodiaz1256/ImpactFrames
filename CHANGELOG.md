# Changelog

Each `## x.y.z` heading is used as the release notes of that version (GitHub release and CurseForge file).

## 0.7.1 - 2026-12-23
- New **Choose rotation...** button in the menu: tick exactly which shapes and which sounds `random` may pick.
- New command `/impact pool shapes tunnel,meme` and `/impact pool sounds onichan,yamete` to do the same from chat.
- Default rotation is unchanged (the classic shapes and sounds).

## 0.7.0 - 2026-12-23
- New **meme** shape: a few deep-fried meme images pop over the screen with a colour flash and shake (10 images, all drawn for this addon).
- New anime voice sounds: **onichan**, **yamete**, **nani**, **baka**, **senpai**, plus an **airhorn**. `anime` picks a random one.
- `/impact test <shape>` previews a shape without changing your setting.
- Memes and voices are opt-in; `random` keeps picking the classic set unless you change the rotation.

## 0.6.2 - 2026-12-19
- Now on CurseForge (project 1885350). Declares both WoW Forever interface versions (16001, 16002).
- Releases are uploaded to CurseForge automatically.

## 0.6.1 - 2026-12-18
- Performance: no garbage per combat event, pooled line tables, textures preloaded after login.
- New `/impact perf` to see the addon's CPU use.

## 0.6.0 - 2026-12-18
- Visual polish: sword-cut slash with an X, crisp shockwave ring, readable starburst, clearer tunnel center, kills last a bit longer.

## 0.5.x - 2026-12-18
- 0.5.2: reworked starburst with a hollow center.
- 0.5.1: cooldown up to 30 seconds.
- 0.5.0: more shapes (burst, slash, shockwave, random), 5 sound styles, option to count or ignore pet crits.

## 0.4.x - 2026-12-18
- 0.4.2: anime hit and kill sounds, nameplate option to aim the tunnel, icon fix.
- 0.4.1: minimap button.
- 0.4.0: manga grain and halftone, duration setting, options menu.

## 0.3.x - 2026-12-18
- 0.3.2: shorter tunnel (about 0.2 s).
- 0.3.1: crits and kills detected through `UNIT_COMBAT` (the combat log is forbidden to addons on this client); effect anchored to the enemy nameplate.
- 0.3.0: speed-line tunnel aimed at the mob, `/impact debug`.

## 0.1.0 - 0.2.0 - 2026-12-18
- First versions: impact frame on crits and kills, inverted-silhouette mode.
