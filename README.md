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
| `c/` | Native version in C (`data.h` holds the tables from `src/`) |
| `mac/` | Mac app: window, keys, picture and sound for the game in `c/` |
| `windows/` | Windows app: the same for Windows |
| `web/` | Page of the browser version |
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

## Native version

A C port for Linux, in green monochrome or color. Needs a C compiler and SDL2.

    make native
    ./build/snakebyte

`make install` puts it in `~/.local`, with an entry in the app launcher, and
`make uninstall` removes it. For another place, add for example `PREFIX=/usr/local` to both.

| Key | Action |
|---|---|
| 0-4 | Start with that many plums |
| Left, Right | Turn left or right, relative to the snake |
| WASD | Steer up, left, down, right |
| C (menu) | Switch the arrows to up/down/left/right and back |
| Ctrl-C (menu) | Cheat mode: no snakes are lost |
| V | Change the screen at any time: green, green CRT, color, color CRT; the choice is saved |
| M or Ctrl-S | Sound off/on, separately for the demo and the game; the choice is saved |
| Esc | Pause; then Q quits, any other key continues |
| D (menu) | Start the demo at once; it also starts after 8 seconds |
| N (demo) | Next level; press it repeatedly to reach a higher one |
| Q (menu) | Quit |
| Space, N, Q (after a crash) | Try again, next level, menu |
| Ctrl-R | Restart |
| F11 | Full screen (the default) or window |
| Ctrl-Q | Quit at any time |

The CRT screens add scanlines, soft dots and a glow. The picture has the shape it had
on an Apple II monitor (5:4). In a window it is as large as fits. In full screen it is
scaled by whole numbers only, so every pixel is exact.

Rules, graphics, speed and sound follow the 6502 code, down to the timing of the
speaker clicks. Differences: auto-repeat and useless key presses are ignored
instead of queued, any key skips the title picture, WASD steers
instead of IJKM, M mutes, the demo shows its keys, plays far better and
leaves the high score alone, and the lo-res display, joyport
and key configuration screen are left out. The high score and the V and M settings are kept in
`~/.local/share/snakebyte/`.

## Mac app

The same C code with a small native front end instead of SDL. Needs only Xcode or its
command line tools, and runs on Apple silicon with macOS 14 or later.

    make mac
    open "build/Snake Byte.app"

The keys are those of the native version. Also, Cmd-Q quits and Ctrl-Cmd-F switches
between full screen (the default) and a window; macOS may keep F11 for itself. The game
pauses when you switch to another app, and the demo stops while it cannot be seen.
Settings are kept in `~/Library/Application Support/snakebyte/`.

The app is signed for this Mac only. On another Mac, macOS will warn about it.

## Windows app

The same C code with a small native front end instead of SDL: one file of about 170 KB
that needs nothing but 64-bit Windows 10 (1809) or later. Building it needs GCC and make,
for example [w64devkit](https://github.com/skeeto/w64devkit) with its `bin` folder on the PATH.

    make windows
    "build/Snake Byte.exe"

The keys are those of the native version; Alt-Enter does the same as F11, and Alt-F4 quits.
The game pauses when you switch to another program, and the demo stops while the window is
minimized, on another virtual desktop, or the screen is off. Settings are kept in
`%APPDATA%\snakebyte\`.

The app is not signed, so Windows may warn about it on another computer.

## Omarchy screensaver

The demo as a screensaver for the Omarchy desktop, with a bar icon and settings. Needs a C
compiler, SDL2, wayland-scanner and wayland-protocols. See `omarchy/README.md`.

    make install-saver
    omarchy plugin enable io.github.marian8090.snakebyte --section right

## Browser version

The same C code, compiled to WebAssembly. Needs Emscripten.

    make web        # writes to build/web/

The page holds nothing but the game. It fills the window; full screen (F11) has exact
pixels. Serve `build/web/` with any
web server, or put it on Cloudflare Workers (settings in `web/wrangler.jsonc`):

    npx wrangler login
    make deploy

On a touch screen, tap the left or right half to turn. In the menu, tap from left
to right for 0-4 plums. Tap with a second finger to change the screen. The game
pauses when its tab is hidden. Settings stay in the browser.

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
- Demo mode finds an apple on the screen and steers towards it. (The C port plans ahead instead.)

## Oddities

- Ctrl-S toggles a mute flag, but both paths select the speaker, so it does
  nothing in this version.
- Levels 4, 23 and 24 have walls in color 15, the apple color, but the snake
  cannot eat them: every wall is stored on the lo-res screen as color 5. Only
  color 0 stays 0, which cuts a hole in a wall.
