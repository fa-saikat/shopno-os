BIOS files are not included
===========================

This system does not ship console BIOS or firmware files. They are copyrighted
by the console makers. Copy BIOS files you have legally obtained (for
example, dumped from a console you own) into this folder:

    ~/RetroPie/BIOS

File names are case sensitive. Use the names below exactly. Files marked
"optional" improve compatibility or show the console's boot screen; the
system runs without them.

The lists cover the default emulator of each system as installed here.
If you pick another emulator for a system, check that emulator's own docs.


Systems that need a BIOS
------------------------

PlayStation (psx) - Beetle PSX
    scph5500.bin    Japan
    scph5501.bin    USA
    scph5502.bin    Europe
    Beetle PSX also accepts scph5503.bin, scph5552.bin, scph7003.bin,
    ps1_rom.bin or psxonpsp660.bin. Without a BIOS, switch the system to the
    PCSX ReARMed emulator, which has a built-in replacement (see below).

Sega CD / Mega CD (segacd) - Genesis Plus GX
    bios_CD_U.bin   USA
    bios_CD_E.bin   Europe
    bios_CD_J.bin   Japan

Dreamcast (dreamcast) - Flycast
    dc/dc_boot.bin
    dc/dc_flash.bin
    Put them in a "dc" folder inside this folder. Flycast also has a
    built-in replacement BIOS (see below).

Famicom Disk System (fds) - Nestopia
    disksys.rom

PC Engine CD / TurboGrafx-CD (pcengine, CD games only) - Beetle PCE Fast
    syscard3.pce

Atari Lynx (atarilynx) - Handy
    lynxboot.img

Neo Geo (neogeo, fba) - FinalBurn Neo
    neogeo.zip      put it next to your Neo Geo games in
                    ~/RetroPie/roms/neogeo (or roms/fba)

PlayStation 2 (ps2) - PCSX2
    PCSX2 keeps its BIOS files in its own folder. Open PCSX2 from the
    desktop and choose the BIOS folder in its setup screens.


Optional files
--------------

Mega Drive / Genesis (megadrive)       bios_MD.bin
Master System (mastersystem)           bios_U.sms, bios_E.sms, bios_J.sms
Game Gear (gamegear)                   bios.gg
Atari 7800 (atari7800)                 7800 BIOS (U).rom, 7800 BIOS (E).rom
Game Boy / Game Boy Color (gb, gbc)    gb_bios.bin, gbc_bios.bin
Game Boy Advance (gba)                 gba_bios.bin
Atari 800 / 5200 (atari800, atari5200) ATARIXL.ROM, ATARIBAS.ROM,
                                       ATARIOSA.ROM, ATARIOSB.ROM, 5200.ROM


Systems that need no BIOS file
------------------------------

NES, SNES, Nintendo 64, GameCube, Wii, PSP, Neo Geo Pocket, Vectrex,
Atari 2600, Amstrad CPC, ZX Spectrum and SG-1000 run without anything in
this folder. Arcade games need no file here either, but some MAME and
FinalBurn Neo sets need their board's BIOS zip next to the game in the
roms folder.


Free replacements
-----------------

These emulators, as shipped, include their own free replacement BIOS and
use it when the real file is missing. Compatibility is lower than with the
real BIOS.

    PCSX ReARMed (psx)       built-in HLE BIOS; choose "lr-pcsx-rearmed"
                             as the PlayStation emulator
    Flycast (dreamcast)      built-in HLE BIOS
    Atari800 (atari800,      built-in Altirra OS and BASIC ROMs
              atari5200)

For the other systems listed above you need the real BIOS file. This
system never downloads BIOS files for you.
