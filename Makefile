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

.PHONY: all native web deploy verify clean
