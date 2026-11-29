# m92x - the 32X program of the M92 cart (R-Type Leo MD-FX, Gun Force II CD-FX): Mega Man X CD32X's mmx32x Makefile
# (the BootCamp's hello/, MIT) with every SH2 file's code in SDRAM (mars_ram.ld).
#   make ROOTDIR=/opt/toolchains/sega M92_GAME=1|2 [M92_VER=V01] [M92_STATUS=1]   -> m92x.32x (the program: bank 0)
# tools/m92_cart.sh puts the core's ROMs beside it.
ROOTDIR ?= /opt/toolchains/sega
M92_GAME ?= 1
M92_VER ?= V01
M92_STATUS ?= 1
ifeq ($(M92_GAME),2)
M92_BOARD = 0x06
M92_TOP = 8
else
M92_BOARD = 0x00
M92_TOP = 16
endif

TARGET  = m92x
BUILD   = build

SHPREFIX = $(ROOTDIR)/sh-elf/bin/sh-elf-
SHCC     = $(SHPREFIX)gcc
SHAS     = $(SHPREFIX)as
SHOBJC   = $(SHPREFIX)objcopy
CC_VER  := $(shell $(SHCC) -dumpversion)

LIBPATH  = -L$(ROOTDIR)/sh-elf/lib -L$(ROOTDIR)/sh-elf/lib/gcc/sh-elf/$(CC_VER) -L$(ROOTDIR)/sh-elf/sh-elf/lib
INCPATH  = -Isrc -I$(ROOTDIR)/sh-elf/include -I$(ROOTDIR)/sh-elf/sh-elf/include
# (the code is in .data: no padding between its instructions - a 0x0000 there is an illegal instruction)
CCFLAGS  = -D__32X__ -m2 -mb -O2 -Wall -c -fomit-frame-pointer -std=gnu99 \
           -falign-loops=1 -falign-jumps=1 -falign-labels=1 -falign-functions=4 \
           -DM92_GAME=$(M92_GAME) -DM92_VER=\"$(M92_VER)\" -DM92_STATUS=$(M92_STATUS)
LDFLAGS  = -T mars_ram.ld -Wl,-Map=$(BUILD)/output.map -nostdlib
ASFLAGS  = --big --defsym M92_GAME=$(M92_GAME)
LIBS     = $(LIBPATH) -lc -lgcc -lgcc-Os-4-200 -lnosys

OBJS = $(BUILD)/crt0.o $(BUILD)/main.o $(BUILD)/copy.o $(BUILD)/sfx.o

all: $(TARGET).32x

$(TARGET).32x: $(TARGET).elf
	$(SHOBJC) -O binary $< $(BUILD)/temp.bin
	dd if=$(BUILD)/temp.bin of=$@ bs=128K conv=sync status=none

$(TARGET).elf: src-md/m68k.bin $(OBJS) mars_ram.ld
	$(SHCC) $(LDFLAGS) $(OBJS) $(LIBS) -o $@

# (always made again: the board byte and the picture's first line are the game's)
.PHONY: src-md/m68k.bin
src-md/m68k.bin:
	rm -f src-md/crt0.o src-md/m68k.bin
	$(MAKE) -C src-md ROOTDIR=$(ROOTDIR) MDASFLAGS="--defsym M92_BOARD=$(M92_BOARD) --defsym M92_TOP=$(M92_TOP)"

$(BUILD)/crt0.o: src/crt0.s src-md/m68k.bin | $(BUILD)
	$(SHAS) $(ASFLAGS) -I. -o $@ $<

$(BUILD)/copy.o: src/copy.s | $(BUILD)
	$(SHAS) $(ASFLAGS) -o $@ $<

$(BUILD)/%.o: src/%.c src/32x.h src/font8x8.h | $(BUILD)
	$(SHCC) $(CCFLAGS) $(INCPATH) -o $@ $<

$(BUILD):
	mkdir -p $@

clean:
	$(MAKE) -C src-md clean ROOTDIR=$(ROOTDIR)
	rm -rf $(BUILD) $(TARGET).elf $(TARGET).32x
