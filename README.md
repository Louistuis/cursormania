<p align="center"><img src="site/public/img/icon.png" width="112" alt=""></p>
<h1 align="center">cursormania</h1>
<p align="center">every cursor on your mac, restyled.<br>478 looks, 93 cursor packs, all 38 cursor states, one click, or make your own. Mousecape capes work too. native swift, free and open source.</p>
<p align="center"><a href="https://csx.lou15.com"><b>csx.lou15.com</b></a></p>

<p align="center"><img src="site/public/img/app.png" width="860" alt="the cursormania window"></p>
<p align="center"><img src="site/public/img/create.png" width="860" alt="the create page"></p>
<p align="center"><img src="site/public/img/packs.png" width="860" alt="the packs tab"></p>

## install

macOS 26 (Tahoe) or newer, Apple silicon or Intel. Paste this into Terminal:

```bash
curl -fsSL https://csx.lou15.com/install.sh | bash
```

It downloads the latest release from this repo, copies it to `/Applications` (your password is asked once), clears the download quarantine flag and opens the app. The app is ad-hoc signed, not notarized, which is why it installs this way. [Read the script](install.sh) first if you like.

By hand: download `CursorMania.zip` from the [latest release](https://github.com/Louistuis/cursormania/releases/latest), drag the app to Applications, then press "Open Anyway" in System Settings > Privacy & Security.

Uninstall (puts the stock cursor back, removes the app and its settings):

```bash
curl -fsSL https://csx.lou15.com/install.sh | bash -s uninstall
```

## what it does

- **the real cursor, system-wide.** No overlay window chasing the mouse. cursormania registers its images with WindowServer under the same names macOS uses for its own cursors, so the pointer is as smooth as stock because it is drawn the same way.
- **every state.** Arrow, context menu, help, busy, the wait beachball, text and vertical text, link, open and closed hand, counting hands, copy, alias, move, not allowed, poof, crosshairs, cell, screenshot, zoom, and all eighteen resize edges.
- **478 looks** on 31 shelves, from essentials, modern and fun bodies to frosted, candy, luxury, textures, y2k, retro, gamer, cute, nature and space.
- **25 bodies:** classic, soft, chunky, sleek, needle, dart, triangle, pin, dot, ring, pixel, tahoe, swoosh, kite, blade, block, drop, heart, star, gem, bubble, quill, paper plane, rocket, ghost.
- **22 finishes:** flat, glossy, aqua, chrome, holo, stripes, polka, checker, carbon, glitter, outline, frosted, neon tube, jelly, pearl, brushed, foil, marble, wood, denim, halftone, aurora, plus glass.
- **form:** lean, width, length, corners, 3D depth, a second rim and pressed in. Motions: rainbow, pulse, shimmer, breathe, spin, twinkle, wobble, rainbow rim.
- **93 cursor packs** by open-source designers (Bibata, Catppuccin, Simp1e, Oreo, Breeze, phinger and more), converted for macOS and downloaded in one click. Each keeps its own licence; see [SOURCES.md](site/public/packs/SOURCES.md). Rebuild them with `python3 Tools/packs/build.py`.
- **Mousecape capes:** open a `.cape` (button, drag and drop or double-click in Finder) and it is worn on all 38 states, Tahoe's new cursor names included; capes in Mousecape's folder show up by themselves; any look saves as a `.cape`.
- **make your own** (shape and form, colour, finish, outline, glow and depth, motion, size) with a big live preview you can hover, "surprise me", and "try it live on my mac", which wears the draft system-wide while you click. Your looks live in "mine".
- **sticks around:** re-applied at login, after sleep, after a user switch and after display changes. Size from 0.75x to 2.5x.
- **menu bar switcher** with favorites, shuffle and restore.

## how it works

macOS keeps cursor images in WindowServer. cursormania uses the private SkyLight calls the system itself uses at login (`CGSRegisterCursorWithImages`, `CGSSetRegisteredCursor`, `CoreCursorUnregisterAll`), looked up at runtime so a future macOS that drops them makes the app refuse politely instead of crashing.

Things that matter on macOS 26:

- the arrow and I-beam have new `ArrowS` / `IBeamS` names next to the classic ones, and browsers ask for `com.apple.cursor.0` / `.1`, so each drawing is registered under all of them;
- `CGSRegisterCursorWithImages(cid, name, global, instant, size, hotspot, frames, frameDuration, images, seed)` takes 1x/2x/5x/10x images, animated frames stacked top to bottom, at most 24 frames;
- the pointer on screen only redraws when the app under it sets its cursor again, so after applying, cursormania posts a zero-distance mouse move (only if macOS allows it, otherwise the next real move shows it);
- before the first theme goes on, the stock cursors are saved to `~/Library/Application Support/CursorSpaceX`, because unregistering does not bring back the system's own arrow.

Every look is drawn in code (`Sources/CursorMania/Painter.swift`) from one `CursorStyle`, so a theme is a few numbers and colours, not a folder of images.

## build

Command Line Tools are enough, no Xcode needed.

```bash
./build.sh                  # build/CursorMania.app (universal) + build/CursorMania.zip
```

The binary doubles as a command-line tool:

```bash
CursorMania --list                      # every built-in look
CursorMania --apply neon.neon-pink      # wear one, add --size 1.4 for bigger
CursorMania --restore                   # stock cursor back
CursorMania --verify                    # what WindowServer holds right now
CursorMania --render-catalog out/       # every state of every look as PNG sheets
CursorMania --cape-info some.cape       # what a cape covers, state by state
CursorMania --export-cape <look> x.cape # any look as a Mousecape-compatible cape
CursorMania --check-library             # download and check every pack, wear nothing
```

`Tools/shot.sh` screenshots the real window without it appearing on screen, and `site/` is the website (`cd site && npx wrangler@4 deploy`).

## thanks

[Mousecape](https://github.com/alexzielenski/Mousecape) for years of documenting the WindowServer cursor calls, and [MaCursor](https://github.com/writronic/MaCursor) for the Tahoe cursor names.

## licence

MIT. See [LICENSE](LICENSE). The cursor packs are not part of the app: each keeps its creator's licence (GPL, LGPL, CC BY-SA or MIT-style), listed with sources in [SOURCES.md](site/public/packs/SOURCES.md).
