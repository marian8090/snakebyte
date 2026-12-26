# Snake Byte

Three versions of one Apple II game. `README.md` covers players' keys and the
memory map; this file is for working on the code.

| Path | Contents |
|---|---|
| `src/` | Reconstructed 6502 source (ca65) of the 2018 ProDOS version |
| `c/snakebyte.c`, `c/data.h` | C port with SDL2, for desktop and browser |
| `web/index.html`, `web/wrangler.jsonc` | Page and Cloudflare settings of the browser version |
| `original/`, `*.po` | Files from the 2018 disk image. Not in git; never commit them |
| `build/` | Build output, not in git |

## Commands

    make native         # desktop: build/snakebyte (C compiler, SDL2)
    make web            # browser: build/web/ (emcc on the PATH)
    make deploy         # builds the browser version and puts it online, publicly
    make verify         # 6502 build compared with original/ (cc65)

    # the original in the emulator, in green (use a copy: it saves high scores)
    sa2 -r 'Configuration.Video Emulation=7' -1 snakebyte.po

Emscripten may be installed in `~/.cache/emsdk-snakebyte`; if so, first run
`. ~/.cache/emsdk-snakebyte/emsdk_env.sh`. `make deploy` needs one
`npx wrangler login`. The Cloudflare Worker is called `snakebyte` and serves
static files only.

## Rules for the C port

- The 6502 code decides how the game behaves. Read the routine in
  `src/snakebyte.s` before changing rules, drawing, timing or sound.
- `grid` (lo-res) is the real playfield; `screen` (hi-res bytes) is only a picture
  of it. Keep both in step.
- Every wall is stored as color 5, whatever its color in the level data. Color 0
  stays 0 and cuts a hole.
- Left and Right turn relative to the snake, as in the original. Up and Down do
  nothing unless C in the menu switches to four-way arrows.
- Key auto-repeat and presses that change nothing are dropped on purpose. The
  original queued them, which made it feel slow on modern keyboards.
- The picture is 5:4 (a line is 7/3 as high as a dot is wide). In full screen it is
  scaled by whole numbers only, as near to 5:4 as that allows. In a window it fills
  the space at exactly 5:4, smoothly scaled. `full_screen()` tells which applies.
- V goes through green, green CRT, color, color CRT. The two plain screens must
  stay exact pixels with no blending in full screen. Colors are those of AppleWin's "Composite
  Idealized" mode.
- Only lines that changed are drawn again. Whatever changes the look of a line other
  than its bytes in `screen` or `title` must set `redraw_all`.
- In the browser the canvas is only as large as the picture (`web_fit()`), so the
  browser has fewer pixels to handle.
- M mutes, separately for the demo and the game, so it cannot steer: WASD
  replaces the original's IJKM for four directions. The demo's key
  line in row 23 is not in the original, so leave that row out of comparisons.
- The web page shows the game and nothing else. Browser differences go behind
  `WEB` or `#if WEB`.

## Timing and sound

- `add_wait()` counts 6502 cycles at 1.020484 MHz and `flip()` clicks the speaker.
  The length of a sound is also the length of the move, so changing one changes
  the other.
- There is one speaker: sounds follow each other and never mix.
- The demo buzzes higher than a real game (about 840 cycles between clicks, not
  1050). The original does too.
- The browser does not use SDL for sound or waiting: `web_play()` hands each sound
  to the page whole, and `web_sleep()` waits. SDL's own versions made it sluggish.
- A real game runs slower than the demo, because `tick_delay` takes a longer branch.
  Do not take timings from the demo alone.
- `crash_delays` in `c/data.h` comes from Apple II ROM bytes.

## Testing

There is no test suite in the repository. Test programs can include
`c/snakebyte.c` after defining `SNAKEBYTE_NO_MAIN`, and use these hooks:
`TRACE_MOVE()`, `TRACE_SOUND()`, `NO_WAIT` and `MENU_MS`.

The port was checked by running the original binary in py65 next to it and
comparing the playfield, the picture and every speaker click, move by move.
To do that again:

- py65 counts `DEC` absolute (`$CE`) as 3 cycles; it takes 6. Correct its table first.
- Zero an `SDL_Event` with `memset`. `= {0}` can leave `key.repeat` set, and the
  game then ignores the key.
- SDL turns SIGTERM into a quit event, so use `timeout -s KILL`, or a hung test
  looks like a clean exit.
- Headless Chromium does not show how late a picture reaches the screen. Trace a real
  window (`Graphics.Pipeline.DrawAndSwap`), on an idle computer. On the
  development machine a window was updated only every 50 ms or a multiple of it,
  full screen every 17 ms. An animated wallpaper is the suspected cause.
- Headless Chromium slows hidden tabs to one timer a second. Start it with
  `--disable-background-timer-throttling --disable-renderer-backgrounding`.
