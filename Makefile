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

# Compare the rebuilt files with the ones from the 2018 disk image.
verify: all
	cmp build/SNAKEBYTE original/SNAKEBYTE
	cmp build/LEVELS original/LEVELS
	cmp build/SNAKE.SYSTEM original/SNAKE.SYSTEM
	@echo "All three files match the originals."

clean:
	rm -rf build

.PHONY: all native verify clean
