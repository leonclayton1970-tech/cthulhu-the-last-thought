# Cthulhu The Last Thought

A new game for the Neo Geo, written in 68000 and Z80 assembly in December 2026.

You cannot defeat the darkness. You can only live long enough to see it. It is 1928, the
stars are right, and the last investigator of a doomed occult society has twenty minutes
to survive five places that no human mind was built for: Innsmouth, Miskatonic,
Antarctica, the Dreamlands and R'lyeh.

![Title screen](docs/screens/title.png) ![Choose your investigator](docs/screens/select.png)

![Innsmouth](docs/screens/innsmouth.png) ![The darkness takes you](docs/screens/defeat.png)

The screens above are from this repository's build, running in FinalBurn Neo.

## How it was made

This is a game made by one person and two AIs, in the evenings, for an arcade cabinet at
home.

- **Design.** Leon Clayton wrote the pitch and the low-level design. Both are in
  `docs/design`.
- **Code.** Claude (Anthropic's Claude Code) wrote the game in assembly: the 68000 program,
  the Z80 sound driver, and the Python tools that turn pictures and recordings into Neo
  Geo graphics and samples. There is no C and no third-party library in the game.
- **Art.** Every sheet in `art/` was generated with ChatGPT from prompts written for the
  game, then cut into sprites and tiles by the tools here.
- **Music.** The theme and the chapter music were generated with ChatGPT and are played
  as samples.
- **Testing.** Leon played it on the cabinet and said what was wrong. The balance is tuned
  to his runs.

## Playing it

It is a top-down arcade survival shooter for one player: one credit, one attempt, twenty
minutes at most. Three meters decide the run. Vitality is your body, sanity is your mind,
and soul is what you trade between them. Low sanity makes the occult weapons stronger and
the world stranger.

Press C on the title screen for the controls and B for the bestiary.

## Building it

Built and tested on Ubuntu 24.04 with GNU binutils 2.42 for the 68000 and 2.38 for the
Z80, Python 3 with Pillow and NumPy.

    sudo apt install binutils-m68k-linux-gnu binutils-z80 python3-pil python3-numpy make
    make

The result is `build/lastthought/sys/fbneo/patched/b2b2.zip`. Every byte in it is built
from this repository.

## Running it

You need a Neo Geo BIOS (`neogeo.zip`). It belongs to SNK, it is not in this repository
and it must not be added to it. Use your own.

The game has been run in the FinalBurn Neo libretro core, on a PC and on an arcade
cabinet. FinalBurn Neo only loads sets it knows by name, so the game is packed under the
file names of a set the core already has a driver for (`b2b2`) and goes in the one folder
where the core matches by name instead of checksum:

    <RetroArch system folder>/fbneo/patched/b2b2.zip
    <RetroArch system folder>/fbneo/patched/neogeo.zip     (yours)

Then load that `b2b2.zip` as the content with the FinalBurn Neo core. `tools/ngrom.py`
explains the packing.

It has not been tried on MAME, on a MiSTer or on original hardware. If you try it there,
say how it went.

## What is here

    src/lastthought   the game: main.s, play.s, draw.s (68000), sound.s (Z80), ng.ld
    tools             asset converters and the ROM packer
    art/lastthought   the picture sheets as generated, and the sprites cut from them
    music/lastthought the theme and chapter recordings
    docs/design       the pitch and the low-level design
    docs/screens      screenshots

## Licence

The code is MIT (`LICENSE`): everything in `src/` and `tools/`, and the Makefile. The
art, music and design documents are CC BY-NC 4.0 (`LICENSE-ASSETS.md`): share and adapt
them, with credit, but not for sale.

## Thanks and notices

The names and places come from the stories of H. P. Lovecraft. The Neo Geo hardware notes
at wiki.neogeodev.org and the FinalBurn Neo source were the references for the hardware.

Neo Geo is a trademark of SNK. This is an unofficial, independent game. It is not made,
licensed or endorsed by SNK.
