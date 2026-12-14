# Cthulhu The Last Thought, for Neo Geo. 68000 and Z80 assembly built with GNU binutils;
# art and audio converted by the Python tools in tools/. No C, no libraries.
#
# Ubuntu 24.04 packages: binutils-m68k-linux-gnu binutils-z80 python3-pil python3-numpy
# (python3-scipy too, only for `make cuts`).
AS      ?= m68k-linux-gnu-as
LD      ?= m68k-linux-gnu-ld
OBJCOPY ?= m68k-linux-gnu-objcopy
Z80     ?= z80-unknown-coff-

LT    := build/lastthought
LTSYS := $(LT)/sys/fbneo/patched
LTSRC := $(wildcard src/lastthought/*.s)

# The set is packed under the file names of FinalBurn Neo's b2b2 driver so that the core
# will load it (see tools/ngrom.py). Every byte in it is built from this repository.
lastthought: $(LTSYS)/b2b2.zip

$(LT)/assets.s $(LT)/assets.inc $(LT)/s.bin $(LT)/c1.bin $(LT)/c2.bin &: tools/gen_lastthought.py tools/ngimg.py tools/airalib.py \
		$(wildcard art/lastthought/cut/*.png) $(wildcard art/lastthought/cut3/*.png) \
		art/lastthought/1.png art/lastthought/v3/plate-innsmouth.png
	python3 tools/gen_lastthought.py $(LT)

# The cut sprites in art/lastthought/cut3 are committed. Run this only after changing a
# sheet in art/lastthought/v3.
cuts:
	python3 tools/lt_cut3.py

$(LT)/v.bin $(LT)/audio.inc &: tools/gen_lt_audio.py tools/ngadpcm.py music/lastthought/Cthulhu_The_Last_Thought_Theme.wav $(wildcard music/lastthought/chapters/*.wav)
	python3 tools/gen_lt_audio.py $(LT)

$(LT)/p.bin: $(LTSRC) src/lastthought/ng.ld $(LT)/assets.s $(LT)/assets.inc
	$(AS) -m68000 --register-prefix-optional -I $(LT) -I src/lastthought -o $(LT)/main.o src/lastthought/main.s
	$(LD) -T src/lastthought/ng.ld -o $(LT)/main.elf $(LT)/main.o
	$(OBJCOPY) -O binary $(LT)/main.elf $@

$(LT)/m.bin: src/lastthought/sound.s $(LT)/audio.inc
	$(Z80)as -I $(LT) -o $(LT)/sound.o src/lastthought/sound.s
	$(Z80)ld -Ttext 0 -o $(LT)/sound.out $(LT)/sound.o
	$(Z80)objcopy -O binary $(LT)/sound.out $@

$(LTSYS)/b2b2.zip: $(LT)/p.bin $(LT)/m.bin $(LT)/v.bin $(LT)/s.bin $(LT)/c1.bin $(LT)/c2.bin tools/ngrom.py
	python3 tools/ngrom.py --host b2b2 --p $(LT)/p.bin --s $(LT)/s.bin --c1 $(LT)/c1.bin --c2 $(LT)/c2.bin --m $(LT)/m.bin --v $(LT)/v.bin -o $(LTSYS)

clean:
	rm -rf build
.PHONY: lastthought cuts clean
.DEFAULT_GOAL := lastthought
