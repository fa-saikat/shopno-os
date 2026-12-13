# Third-party software in the gaming edition

The gaming edition's overlay (`config/includes.chroot`) bundles RetroPie
4.8.11: emulators, libretro cores, a frontend, helper scripts and RetroArch's
menu assets and shaders, as built from source by RetroPie-Setup. This file
lists each of them with its licence and source.

Packages installed through the package lists (`retropie-rom-manager`,
`skyscraper`, `shopno-shell` and the rest) are not listed here: each one
carries its own licence in `/usr/share/doc/<package>/copyright` on the
installed system.

The "Checked from" column says where the licence was read:

- **core info**: the `license` field of the core's `.info` file in
  `opt/retropie/configs/all/retroarch/cores/`
- **licence file**: a `COPYING` or `LICENSE` file shipped in the overlay
- **file header**: a licence header in a shipped source or header file
- **upstream**: the upstream project's licence, not confirmed from a file in
  this repository; check it before relying on it

Paths below are relative to `config/includes.chroot/`.

## Not included

- **Console BIOS and firmware files.** Users copy their own into
  `~/RetroPie/BIOS`; `opt/RetroPie/BIOS/README.txt` lists the file names.
- **EmulationStation themes.** carbon-2021, ComicBook, ComicBook_4-3 and
  ComicBook_SE-Wheelart were removed because their licence (CC BY-NC-SA)
  forbids commercial distribution. EmulationStation is only the fallback
  frontend: the gaming mode of `shopno-shell` opens `retropie-rom-manager`.
- **Games (ROMs), game box art and other scraped game media.** Box art,
  screenshots and game lists are created on the user's machine when ROM
  Manager runs Skyscraper for the user's own games.

## Non-commercial licences

These bundled cores are under licences that do not allow commercial
distribution. They are listed here so the problem is visible; the gaming
roadmap replaces or drops them (work plan, Phase 4R).

| Core | Default for | Licence |
|---|---|---|
| lr-snes9x | snes | Snes9x licence, non-commercial |
| lr-genesis-plus-gx | megadrive, mastersystem, gamegear, segacd, sg-1000 | Genesis Plus GX licence, non-commercial |
| lr-fbneo | fba, neogeo | FBNeo licence, non-commercial |
| lr-mame2003 | arcade, mame-libretro | MAME licence (old), non-commercial |
| lr-picodrive | none (installed for sega32x) | MAME-style licence, non-commercial |

## Libretro cores

`opt/retropie/libretrocores/`. The source commit of each build is in the
core's `retropie.pkg`.

| Core | Licence | Checked from | Source | Commit |
|---|---|---|---|---|
| lr-atari800 | GPL-2.0 | core info, licence file | https://github.com/libretro/libretro-atari800 | 7f3456f161 |
| lr-beetle-ngp | GPL-2.0 | core info | https://github.com/libretro/beetle-ngp-libretro | 0c81ce8991 |
| lr-beetle-pce-fast | GPL-2.0 | core info, licence file | https://github.com/libretro/beetle-pce-fast-libretro | 9ba79648d6 |
| lr-beetle-psx | GPL-2.0 | core info | https://github.com/libretro/beetle-psx-libretro | 72e7555574 |
| lr-beetle-supergrafx | GPL-2.0 | core info, licence file | https://github.com/libretro/beetle-supergrafx-libretro | 3c6fcd3ded |
| lr-caprice32 | GPL-2.0 | core info | https://github.com/libretro/libretro-cap32 | 4abfb8be23 |
| lr-dolphin | GPL-2.0-or-later | core info | https://github.com/libretro/dolphin | 0cd3bb89c2 |
| lr-fbneo | Non-commercial | core info | https://github.com/libretro/FBNeo | f7574b86e0 |
| lr-fceumm | GPL-2.0 | core info, licence file | https://github.com/libretro/libretro-fceumm | a3467f6af9 |
| lr-flycast-dev | GPL-2.0 | core info, licence file | https://github.com/flyinghead/flycast | acb4966f54 |
| lr-fuse | GPL-3.0 | core info, licence file | https://github.com/libretro/fuse-libretro | bce196fb77 |
| lr-gambatte | GPL-2.0 | core info, licence file | https://github.com/libretro/gambatte-libretro | 2147d92579 |
| lr-genesis-plus-gx | Non-commercial | core info, licence file | https://github.com/libretro/Genesis-Plus-GX | 252694adb9 |
| lr-handy | Zlib | core info | https://github.com/libretro/libretro-handy | bc55d462f0 |
| lr-mame2003 | MAME (non-commercial) | core info | https://github.com/libretro/mame2003-libretro | c651c57365 |
| lr-mgba | MPL-2.0 | core info, licence file | https://github.com/libretro/mgba | 6dce57eef1 |
| lr-mupen64plus | GPL-2.0 | core info, licence file | https://github.com/RetroPie/mupen64plus-libretro | 3d195fc025 |
| lr-nestopia | GPL-2.0 | core info, licence file | https://github.com/libretro/nestopia | b0fd87dd07 |
| lr-parallel-n64 | GPL-2.0 | core info, licence file | https://github.com/RetroPie/parallel-n64 | 557093b4c5 |
| lr-pcsx-rearmed | GPL-2.0 | core info, licence file | https://github.com/libretro/pcsx_rearmed | a97efbb064 |
| lr-picodrive | MAME (non-commercial) | core info, licence file | https://github.com/libretro/picodrive | f0d4a0118a |
| lr-prosystem | GPL-2.0 | core info | https://github.com/libretro/prosystem-libretro | 3f465db9c8 |
| lr-snes9x | Non-commercial | core info | https://github.com/libretro/snes9x | 185488cd83 |
| lr-stella2014 | GPL-2.0 | core info, licence file | https://github.com/libretro/stella2014-libretro | eed47e154d |
| lr-vba-next | GPL-2.0 | core info | https://github.com/libretro/vba-next | 82119ba97e |
| lr-vecx | GPL-3.0 | core info | https://github.com/libretro/libretro-vecx | 8f671cc9d7 |

lr-vecx has the Vectrex system ROM compiled in. Its owner allowed free
non-commercial distribution of Vectrex ROMs; whether that covers a product
that is sold is not settled here.

## Emulators and frontends

| Component | Path | Licence | Checked from | Source |
|---|---|---|---|---|
| RetroArch 1.19.0 (RetroPie branch) | `opt/retropie/emulators/retroarch` | GPL-3.0 | licence file | https://github.com/retropie/RetroArch, commit 0832a8d18b |
| PPSSPP 1.20.3 | `opt/retropie/emulators/ppsspp` | GPL-2.0-or-later | upstream | https://github.com/hrydgard/ppsspp, commit d357e6a329 |
| Mupen64Plus (standalone) | `opt/retropie/emulators/mupen64plus` | GPL-2.0-or-later | file header | https://github.com/mupen64plus |
| DGen/SDL 1.33 | `opt/retropie/emulators/dgen` | DGen/SDL licence (BSD-style); bundles the CZ80 and Cyclone CPU cores | upstream, **to verify** | https://files.retropie.org.uk/archives/dgen-sdl-1.33.tar.gz |
| EmulationStation (RetroPie fork) | `opt/retropie/supplementary/emulationstation` | MIT | upstream | https://github.com/RetroPie/EmulationStation, commit c552292ff4 |
| kmsxx | `opt/retropie/supplementary/kmsxx` | MPL-2.0 | upstream | https://github.com/cmitu/kmsxx, commit 4ff33a88cb |

The `ps2` system is configured to start PCSX2 from `/usr/games/PCSX2`, but
PCSX2 is not part of the image.

## RetroPie scripts and menu

| Component | Path | Licence | Checked from | Source |
|---|---|---|---|---|
| runcommand, joy2key, retropiemenu, `lib/*.sh` | `opt/retropie/supplementary/runcommand`, `opt/retropie/admin/joy2key`, `opt/retropie/supplementary/retropiemenu`, `opt/retropie/lib` | GPL-3.0 (RetroPie-Setup) | file header points to RetroPie-Setup's LICENSE.md | https://github.com/RetroPie/RetroPie-Setup |
| RetroPie menu entries and icons | `opt/RetroPie/retropiemenu` | GPL-3.0 (RetroPie-Setup) | upstream | https://github.com/RetroPie/RetroPie-Setup |
| `emulationstation` launcher | `usr/bin/emulationstation` | GPL-3.0 (RetroPie-Setup) | upstream | https://github.com/RetroPie/RetroPie-Setup |

## RetroArch assets, shaders and core info

| Component | Path | Licence | Checked from | Source |
|---|---|---|---|---|
| Menu assets (icons, fonts, sounds) | `opt/retropie/configs/all/retroarch/assets` | CC BY 4.0 for the artwork; fonts under their own licences (for example the M+ fonts' free licence and Inter's OFL), noted in the READMEs inside | upstream; font notes in the READMEs | https://github.com/libretro/retroarch-assets |
| Shaders | `opt/retropie/configs/all/retroarch/shaders` | Per shader, in each file's header (mostly GPL, MIT or public domain) | file header | https://github.com/libretro/glsl-shaders |
| Core info files | `opt/retropie/configs/all/retroarch/cores` | MIT | licence file (`cores/COPYING`) | https://github.com/libretro/libretro-core-info |
| SDL game controller database | `opt/retropie/configs/all/sdl2_gamecontrollerdb.txt` | Zlib | upstream | https://github.com/mdqinc/SDL_GameControllerDB |
