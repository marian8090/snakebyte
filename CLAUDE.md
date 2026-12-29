# Snake Byte

Versions of one Apple II game. `README.md` covers players' keys and the
memory map; this file is for working on the code.

| Path | Contents |
|---|---|
| `src/` | Reconstructed 6502 source (ca65) of the 2018 ProDOS version |
| `c/snakebyte.c`, `c/data.h` | C port with SDL2, for desktop and browser |
| `mac/main.m`, `mac/icon.m` | Mac front end that replaces SDL, and the tool that draws the app icon |
| `windows/main.c`, `windows/icon.c` | Windows front end that replaces SDL, and the tool that draws its icon |
| `linux/saver.c`, `omarchy/` | Screensaver program for Wayland, and the Omarchy plugin that starts it |
| `linux/snakebyte.desktop` | Launcher entry that `make install` fills in |
| `web/index.html`, `web/wrangler.jsonc` | Page and Cloudflare settings of the browser version |
| `original/`, `*.po` | Files from the 2018 disk image. Not in git; never commit them |
| `build/` | Build output, not in git |

## Commands

    make native         # desktop: build/snakebyte (C compiler, SDL2)
    make install        # Linux: native version and launcher entry into ~/.local (or PREFIX)
    make install-saver  # Omarchy screensaver: program and plugin into ~/.config/omarchy/plugins
    make mac            # Mac: build/Snake Byte.app (Xcode or its command line tools)
    make windows        # Windows: build/Snake Byte.exe (GCC for Windows)
    make web            # browser: build/web/ (emcc on the PATH)
    make deploy         # builds the browser version and puts it online, publicly
    make verify         # 6502 build compared with original/ (cc65)

    # the original in the emulator, in green (use a copy: it saves high scores)
    sa2 -r 'Configuration.Video Emulation=7' -1 snakebyte.po

Emscripten may be installed in `~/.cache/emsdk-snakebyte`; if so, first run
`. ~/.cache/emsdk-snakebyte/emsdk_env.sh`. `make deploy` needs one
`npx wrangler login`. On Windows, GCC and make may be in
`~/.cache/w64devkit-snakebyte/w64devkit/bin`, and SDL2 for comparisons in
`~/.cache/sdl2-snakebyte`. The Cloudflare Worker is called `snakebyte` and serves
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
- The demo player (`demo_steer()`) is deliberately not the original's: it always has a
  loop it could follow forever (`make_plan()`) and eats only if there is one afterwards.
  Demo scores do not count as high scores. `apple_search()` remains only for the time the
  original's search takes, which real games need too.
- The web page shows the game and nothing else. Browser differences go behind
  `WEB` or `#if WEB`.
- `mac/main.m` and `windows/main.c` define `SNAKEBYTE_NO_SDL` and include `c/snakebyte.c`, which
  then leaves out everything that uses SDL (`#if !NO_SDL`). Both provide `front_key()`,
  `in_background()` and `settings_path()`. Rules, dots, glow and sound stay shared.
- On the Mac the graphics chip scales the dots and mixes the CRT look. The `crt` shader
  follows `draw_beam()` and `draw_crt()` with the same rounding: change them together.
- The Mac app must stay idle between moves: no display link, no polling. The speaker is
  switched off after silence. Waits end with a strict timer (`set_alarm()`), because
  AppKit's own timeouts are about 10% late.
- On Windows the processor draws the picture, on purpose: a move changes so little that a 3D
  device costs more. `draw_picture()` draws only the rows and columns that changed, and a
  partial picture must be the same, byte for byte, as a full one. `crt_row()` follows the
  same steps as `draw_crt()`, `plain_row()` those of the Mac's `plain` shader.
- The Windows app must also stay idle between moves. It hands each sound to Windows whole
  (`hand_over()`), so no thread feeds the sound card. Opening the sound card can take 0.4 s, so a
  short-lived thread does it; the game keeps off `speaker` while `opening` is set.

- `linux/saver.c` defines `SNAKEBYTE_SAVER` and includes `c/snakebyte.c`. It keeps SDL's drawing
  and sound but draws into memory (SDL's software renderer) and shows the picture on a
  layer-shell surface itself. There is no SDL window: `window` is NULL. Any input ends it
  except V and N, which are deliberately not shown on the screen. `Service.qml` must hear of them
  ("key" on stdout), or its idle monitor would end the screensaver. While the screen is off (no frame callbacks) the demo waits.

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

The Mac version was compared with the SDL one through the hooks below: the same moves,
picture bytes and clicks; plain screens in full screen are identical, CRT ones differ by at
most 3 of 255. `CFFIXED_USER_HOME` keeps a test away from the real settings.

The Windows version was compared with the SDL one the same way: plain screens in full screen
are identical, CRT ones differ by at most 1 of 255. In a window CRT rows that lie exactly on the
edge of two lines may show the other one. Setting `APPDATA` keeps a test away from the real
settings. A window without focus pauses the game, so tests that post keys must allow for that.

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
