# Snake Byte Screen Saver

A plugin for the Omarchy shell: the demo of Snake Byte plays itself above all windows until
you press a key, click, scroll or move the pointer. Two keys do not end it: V changes the video
mode (and remembers it), N goes to the next level.

    make install-saver
    omarchy plugin enable io.github.marian8090.snakebyte --section right

Omarchy's own screensaver starts after 150 seconds unless it is turned off, and then this one
never gets its turn. To turn it off, set `"screensaver": 0` under `"idle"` in
`~/.config/omarchy/shell.json`. No other screensaver is needed.

Click the snake in the bar to start it, right-click for the settings:

- Video mode: green, green CRT, color, color CRT
- Pixel-perfect scaling; without it the picture is larger, exactly 5:4 and smoothed
- Sound (off by default)
- Minutes until it starts (0 = never), and then until the screen goes off
- Black out other monitors

Or: `omarchy-shell snakebyte start | stop | settings | status`

It does not start by itself while "stay awake" is on, an app such as a video player keeps the
screen on, the screen is locked, Omarchy's screensaver toggle is off, or another screensaver is
showing. The settings window says so if another screensaver would start first.

Settings are kept in `~/.config/snakebyte-saver/config`. To remove it all:

    omarchy plugin remove io.github.marian8090.snakebyte
    rm -r ~/.config/snakebyte-saver
