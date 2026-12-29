# Needs ca65 and ld65 (the cc65 package).
CA65 ?= ca65
LD65 ?= ld65

all: build/SNAKEBYTE build/LEVELS build/SNAKE.SYSTEM

build/SNAKEBYTE: src/snakebyte.s src/levels_builtin.inc src/title.bin
build/LEVELS: src/levels.s
build/SNAKE.SYSTEM: src/loader.s

build/%:
	@mkdir -p build
	$(CA65) -l $@.lst -o $@.o $<
	$(LD65) -C src/flat.cfg -o $@ $@.o

# Native version in C. Needs a C compiler and SDL2.
native: build/snakebyte

build/snakebyte: c/snakebyte.c c/data.h
	@mkdir -p build
	$(CC) -std=c11 -O2 -Wall -Wextra -o $@ $< $$(pkg-config --cflags --libs sdl2) -lm

# Install the native version on Linux, by default for the current user only.
PREFIX ?= $(HOME)/.local
BINDIR = $(PREFIX)/bin
APPDIR = $(PREFIX)/share/applications

install: native
	install -d "$(DESTDIR)$(BINDIR)" "$(DESTDIR)$(APPDIR)"
	install -m755 build/snakebyte "$(DESTDIR)$(BINDIR)/snakebyte"
	sed 's|@BINDIR@|$(BINDIR)|' linux/snakebyte.desktop > "$(DESTDIR)$(APPDIR)/snakebyte.desktop"
	chmod 644 "$(DESTDIR)$(APPDIR)/snakebyte.desktop"

# Screensaver for the Omarchy desktop. Also needs wayland-scanner and wayland-protocols.
saver: build/saver/snakebyte-saver

SAVER_ID = io.github.marian8090.snakebyte
SAVER_DIR = $(or $(XDG_CONFIG_HOME),$(HOME)/.config)/omarchy/plugins/$(SAVER_ID)
WAYLAND_XML = $$(pkg-config --variable=pkgdatadir wayland-protocols)

build/saver/snakebyte-saver: linux/saver.c linux/wlr-layer-shell-unstable-v1.xml c/snakebyte.c c/data.h
	@mkdir -p build/saver
	wayland-scanner client-header linux/wlr-layer-shell-unstable-v1.xml build/saver/layer-shell.h
	wayland-scanner private-code linux/wlr-layer-shell-unstable-v1.xml build/saver/layer-shell.c
	wayland-scanner private-code $(WAYLAND_XML)/stable/xdg-shell/xdg-shell.xml build/saver/xdg-shell.c
	wayland-scanner client-header $(WAYLAND_XML)/stable/viewporter/viewporter.xml build/saver/viewporter.h
	wayland-scanner private-code $(WAYLAND_XML)/stable/viewporter/viewporter.xml build/saver/viewporter.c
	$(CC) -std=gnu11 -O3 -Wall -Wextra -Ibuild/saver -o $@ $< build/saver/*.c \
	    $$(pkg-config --cflags --libs sdl2 wayland-client xkbcommon) -lm

# Then: omarchy plugin enable io.github.marian8090.snakebyte
install-saver: saver
	install -d "$(SAVER_DIR)"
	install -m644 omarchy/*.* "$(SAVER_DIR)/"
	install -m755 build/saver/snakebyte-saver "$(SAVER_DIR)/snakebyte-saver"

uninstall:
	rm -f "$(DESTDIR)$(BINDIR)/snakebyte" "$(DESTDIR)$(APPDIR)/snakebyte.desktop"

# Mac app. Needs only Xcode or its command line tools.
MAC_APP = build/Snake Byte.app
MAC_CC = clang -std=gnu11 -fobjc-arc -Wall -Wextra -Wno-unused-parameter -mmacosx-version-min=14.0
MAC_LIBS = -framework Cocoa -framework Metal -framework QuartzCore -framework AudioToolbox

mac: build/mac/snakebyte build/mac/icon.icns mac/Info.plist
	rm -rf "$(MAC_APP)"
	@mkdir -p "$(MAC_APP)/Contents/MacOS" "$(MAC_APP)/Contents/Resources"
	cp mac/Info.plist "$(MAC_APP)/Contents/"
	cp build/mac/snakebyte "$(MAC_APP)/Contents/MacOS/"
	cp build/mac/icon.icns "$(MAC_APP)/Contents/Resources/"
	codesign --force --sign - "$(MAC_APP)"

build/mac/snakebyte: mac/main.m c/snakebyte.c c/data.h
	@mkdir -p build/mac
	$(MAC_CC) -Os -Wl,-dead_strip -o $@ $< $(MAC_LIBS)
	strip $@

build/mac/icon.icns: mac/icon.m mac/main.m c/snakebyte.c c/data.h
	@mkdir -p build/mac
	$(MAC_CC) -Wno-unused-function -o build/mac/icon $< $(MAC_LIBS)
	build/mac/icon build/mac/icon.iconset
	iconutil -c icns -o $@ build/mac/icon.iconset

# Windows app. Needs only GCC for Windows (MinGW-w64), such as w64devkit.
WIN_CC = gcc -std=gnu11 -Wall -Wextra
WIN_LIBS = -lole32 -lgdi32 -ldwmapi -limm32

windows: build/windows/snakebyte.exe
	cp $< "build/Snake Byte.exe"

build/windows/snakebyte.exe: windows/main.c c/snakebyte.c c/data.h build/windows/app.o
	$(WIN_CC) -O3 -s -mwindows -municode -ffunction-sections -Wl,--gc-sections -o $@ $< build/windows/app.o $(WIN_LIBS)

build/windows/app.o: windows/app.rc windows/app.manifest build/windows/icon.ico
	windres -I windows -I build/windows -o $@ $<

build/windows/icon.ico: windows/icon.c windows/main.c c/snakebyte.c c/data.h
	@mkdir -p build/windows
	$(WIN_CC) -O2 -Wno-unused-function -o build/windows/icon.exe $< $(WIN_LIBS) -lwindowscodecs -luuid
	build/windows/icon.exe $@

# Browser version. Needs Emscripten.
web: build/web/index.html build/web/snakebyte.js

build/web/index.html: web/index.html
	@mkdir -p build/web
	cp $< $@

build/web/snakebyte.js: c/snakebyte.c c/data.h
	@mkdir -p build/web
	emcc -std=gnu11 -O3 -msimd128 -Wall -Wextra -sUSE_SDL=2 -sASYNCIFY -sALLOW_MEMORY_GROWTH -sSINGLE_FILE -sENVIRONMENT=web \
	    -sMODULARIZE -sEXPORT_NAME=SnakeByte -o $@ $<

deploy: web
	cd web && npx wrangler deploy

# Compare the rebuilt files with the ones from the 2018 disk image.
verify: all
	cmp build/SNAKEBYTE original/SNAKEBYTE
	cmp build/LEVELS original/LEVELS
	cmp build/SNAKE.SYSTEM original/SNAKE.SYSTEM
	@echo "All three files match the originals."

clean:
	rm -rf build

.PHONY: all native install uninstall saver install-saver mac windows web deploy verify clean
