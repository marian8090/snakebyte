# Snake Byte (Apple II) - reconstructed source

6502 source for the 2018 ProDOS version of Snake Byte by Brutal Deluxe
(Antoine Vignau and Olivier Zardini), based on Chuck Sommerville's game,
published by Sirius Software in 1982.

This is a disassembly of the 2018 program. It is **not** the original source
code: all labels and comments were worked out from the machine code. The game
is copyrighted by its authors.

Disk image: https://brutaldeluxe.fr/projects/snakebyte/

## Files

| Path | Contents |
|---|---|
| `src/snakebyte.s` | The game |
| `src/loader.s` | `SNAKE.SYSTEM`, the ProDOS loader |
| `src/levels.s` | The 29 levels, as loaded from the `LEVELS` file |
| `src/levels_builtin.inc` | Copy of the levels inside the game file |
| `src/title.bin` | Hi-res title picture |
| `original/` | Files from the 2018 disk image (not in the repository) |

## Building

Needs `make` and the cc65 tools (`ca65`, `ld65`).

    make          # writes to build/
    make verify   # also compares with original/

`make verify` needs `SNAKEBYTE`, `LEVELS` and `SNAKE.SYSTEM`, extracted from the
disk image linked above, in `original/`. Plain `make` does not.

If the tools are not on your PATH: `make verify CA65=/path/ca65 LD65=/path/ld65`

## Running

Download the disk image linked above, save a copy as `snakebyte.po`, and open it
in an Apple II emulator such as AppleWin:

    sa2 -1 snakebyte.po

High scores are saved to the disk image.

## Memory map

| Address | Contents |
|---|---|
| `$0300-$0305` | Speed, plum count, demo flag, level, time, apple flag |
| `$4000-$5FFF` | Title picture; starts with a jump to `start` |
| `$6000-$78D5` | Code, tables and font |
| `$8800-$8FDE` | Table of random coordinates |
| `$9000-` | Level data |

## How it works

- The lo-res screen is the real playfield, and collisions are read from it with
  the ROM routine `SCRN`. The hi-res screen is a matching picture.
- There is no list of snake segments. Each body cell's lo-res color (1-4) is the
  direction the snake took there, and the tail reads it to follow the head.
- Lo-res white (15) means apple.
- Each apple grows the snake by 10. Running out of time adds 3 apples.
- Level 1 has no walls: it is the data before the first `*`. `MAKE.LVL.S` starts
  counting after that, so its numbers are one lower than the game's.
- Demo mode finds an apple on the screen and steers towards it.

## Oddities

- Ctrl-S toggles a mute flag, but both paths select the speaker, so it does
  nothing in this version.
- Levels 4, 23 and 24 have walls in color 15, the apple color. From the
  code, the snake should be able to eat them. Not tested in an emulator.
